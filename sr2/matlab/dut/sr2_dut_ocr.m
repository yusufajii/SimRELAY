function [ds, pub] = sr2_dut_ocr(ds, in, t, par)
%SR2_DUT_OCR Non-directional overcurrent relay 50P/51P and 50N/51N, IEC standard inverse.
%   Device under test of the PoC schemes (BASE, DS-1, LUT-1, LUT-2): the relay core is the same
%   for every scheme, only its settings differ. Written in the FPGA subset of the DUT blocks:
%   sliding one-cycle DFT of the library (sr2_lib_dft), squared magnitudes, fixed tables, no
%   toolbox calls in the step.
%
%   par fields (amperes RMS on the primary side, 0 disables an element):
%     p51, tms_p   51P pickup and time multiplier, per phase
%     n51, tms_n   51N pickup and time multiplier, on the residual current 3I0 (SV channel IN)
%     p50, n50     50P and 50N instantaneous pickups
%     tt           true: the trip is also published as transfer trip (pub.TT) to the DERs paired
%                  with this relay (Tier III link III-6)
%   DS-2 options (local adaptation, Tier III):
%     learn        > 0: until t = learn the relay measures its own load current; then it raises
%                  51P to 1.5 x the largest phase load current and 51N to 2 x the residual, never
%                  below the settings it was given
%     blk          true: the 50 elements are blocked while the downstream relay reports pickup, or
%                  a trip with its breaker still closed (dataset BLK, R-GOOSE III-5, status code
%                  1 breaker closed + 2 pickup + 4 trip)
%     d50          definite delay of the 50 elements (s), so that the blocking signal can arrive
%     relearn      > 0: after the first measurement the relay keeps measuring its load in windows of
%                  this length (s) and moves 51P and 51N to the new load (never below the settings
%                  it was given); a window with any 51 element picked up is discarded
%   Setting groups (adaptive schemes with a central unit, Tier III):
%     groups       struct array of settings (p51, tms_p, p50, n51, tms_n, n50, group); the relay starts
%                  in groups(1) and activates groups(g) when the setting group command SG (MMS
%                  Operate from the central unit P) carries g. The 51 progress is kept.
%   group, note    active setting group and the report of the scheme, printed at the start
%                  (Relay Output Window); ds.set_log keeps the settings over the run
%
%   51 timing: progress += dt / t_op(M), t_op = TMS x 0.14 / (M^0.02 - 1), reset to zero when the
%   current falls below the pickup (instantaneous reset, as the SimRELAY 1 baseline). The rate
%   (M^0.02 - 1) / 0.14 is read from a 64-entry table over M^2 (log-spaced breakpoints, linear
%   interpolation, binary search), so the step needs no power or root function.
if ischar(ds) && strcmp(ds, 'init')
    par = in; info = t;
    st.dft = sr2_lib_dft_init(info.spc, 4);
    st.dt_s = 1 / (info.spc * info.f0);
    g = (info.lsb_i * st.dft.k) ^ 2;                 % squared DFT units to A^2
    st.inv = [inv2(par.p51, g), inv2(par.n51, g)];   % 1 / pickup^2, in DFT units
    st.i50 = [sq(par.p50, g), sq(par.n50, g)];       % 50 thresholds as squared DFT magnitudes
    st.itms = [itms(par.tms_p), itms(par.tms_n)];
    % rate table: breakpoints of M^2 from 1 to 40^2 and the rate at each one
    NB = 64;
    st.bx = exp(linspace(0, log(1600), NB));
    st.by = (sqrt(st.bx) .^ 0.02 - 1) / 0.14;
    st.NB = NB;
    st.p4 = zeros(1, 4);            % 51P-A, 51P-B, 51P-C, 51N
    st.since = nan(1, 4);           % start of the present pickup of each 51 element
    st.trip = false; st.t_trip = NaN; st.elem = ''; st.t_pick_trip = NaN;
    st.pickup = false; st.started = false; st.out = {};
    st.first_pick = NaN;
    st.g = g; st.base = [par.p51, par.n51];
    st.d50 = opt(par, 'd50', 0); st.t50 = [NaN NaN];
    st.blk = logical(opt(par, 'blk', false)); st.blocked = false;
    st.learn = opt(par, 'learn', 0); st.lmax = [0 0]; st.learned = st.learn <= 0;
    st.group = char(opt(par, 'group', 'BASE'));
    st.relearn = opt(par, 'relearn', 0); st.wmax = [0 0]; st.wt0 = 0; st.cur = [par.p51, par.n51];
    st.groups = opt(par, 'groups', []); st.gi = 1;
    % settings over the run (setting group, local adaptation), for the relay characteristic of the app
    st.set_log = struct('t', 0, 'group', st.group, 'p51', par.p51, 'tms_p', par.tms_p, 'p50', par.p50, ...
        'n51', par.n51, 'tms_n', par.tms_n, 'n50', par.n50);
    st.prog = 0; ds = st; pub = [];
    return
end
if ~ds.started
    ds.started = true;
    ds.out{end + 1} = sprintf('Setting group %s active', ds.group);
    nt = opt(par, 'note', {}); if ischar(nt), nt = {nt}; end
    for q = 1:numel(nt), ds.out{end + 1} = nt{q}; end
    ds.out{end + 1} = sprintf('51P %s TMS %.2f, 51N %s TMS %.2f, 50P %s, 50N %s, IEC SI', ...
        amp(par.p51), par.tms_p, amp(par.n51), par.tms_n, amp(par.p50), amp(par.n50));
end
NAMES = {'51P-A', '51P-B', '51P-C', '51N'};
if ~isempty(ds.groups)                              % setting group command of the central unit (SG, MMS)
    for q = 1:numel(in.mms)
        m = in.mms{q};
        if ~strcmp(m.ds, 'SG'), continue; end
        g = round(m.v(1));
        if g >= 1 && g <= numel(ds.groups) && g ~= ds.gi
            ds = set_group(ds, ds.groups(g), g, t, m.src);
        end
    end
end
if ds.blk                                           % blocking signal of the downstream relay
    for q = 1:numel(in.rgoose)
        m = in.rgoose{q};
        if strcmp(m.ds, 'BLK')
            v = round(m.v(1));
            b = bitand(v, 2) > 0 || (bitand(v, 4) > 0 && bitand(v, 1) > 0);
            if b ~= ds.blocked
                ds.blocked = b;
                if b, ds.out{end + 1} = sprintf('50 blocked by %s', m.src); else, ds.out{end + 1} = sprintf('50 released by %s', m.src); end
            end
        end
    end
end
for f = 1:numel(in.sv)
    fr = in.sv{f};
    for k = 1:fr.n
        [ds.dft, re, im] = sr2_lib_dft(ds.dft, double(fr.I(1:4, k)));
        if ds.dft.n < ds.dft.N || ds.trip, continue; end
        m2 = re .^ 2 + im .^ 2;                       % phases a, b, c and the residual
        tk = fr.t(k);
        % local load measurement (DS-2), then the pickups follow the measured load
        if ~ds.learned
            if tk < ds.learn
                ds.lmax = max(ds.lmax, [max(m2(1:3)), m2(4)]);
            else
                ds.learned = true;
                pp = max(ds.base(1), round(1.5 * sqrt(ds.lmax(1) * ds.g) + 0.5));
                pn = ds.base(2); if pn > 0, pn = max(pn, round(2 * sqrt(ds.lmax(2) * ds.g) + 0.5)); end
                ds.inv = [inv2(pp, ds.g), inv2(pn, ds.g)];
                ds.out{end + 1} = sprintf('Local load measured: 51P %.0f A, 51N %.0f A', pp, pn);
                s = ds.set_log(end); s.t = tk; s.group = 'DS-2'; s.p51 = pp; s.n51 = pn;
                ds.set_log(end + 1) = s; ds.cur = [pp pn]; ds.wt0 = tk; ds.wmax = [0 0];
            end
        elseif ds.relearn > 0                         % continuous local measurement (DS-2)
            if any(ds.p4 > 0)
                ds.wt0 = tk; ds.wmax = [0 0];         % a window with a pickup is not load
            else
                ds.wmax = max(ds.wmax, [max(m2(1:3)), m2(4)]);
                if tk - ds.wt0 >= ds.relearn - 1e-12
                    pp = max(ds.base(1), round(1.5 * sqrt(ds.wmax(1) * ds.g) + 0.5));
                    pn = ds.base(2); if pn > 0, pn = max(pn, round(2 * sqrt(ds.wmax(2) * ds.g) + 0.5)); end
                    if abs(pp - ds.cur(1)) > 0.05 * ds.cur(1) || abs(pn - ds.cur(2)) > 0.05 * max(ds.cur(2), 1)
                        ds.inv = [inv2(pp, ds.g), inv2(pn, ds.g)];
                        ds.out{end + 1} = sprintf('Local load measured again: 51P %.0f A, 51N %.0f A', pp, pn);
                        s = ds.set_log(end); s.t = tk; s.group = 'DS-2'; s.p51 = pp; s.n51 = pn;
                        ds.set_log(end + 1) = s; ds.cur = [pp pn];
                    end
                    ds.wt0 = tk; ds.wmax = [0 0];
                end
            end
        end
        % instantaneous elements, optionally delayed and blocked
        hit = [ds.i50(1) > 0 && max(m2(1:3)) > ds.i50(1), ds.i50(2) > 0 && m2(4) > ds.i50(2)];
        NM = {'50P', '50N'}; done = false;
        for e = 1:2
            if ~hit(e) || ds.blocked, ds.t50(e) = NaN; continue; end     % the delay restarts after a release
            if isnan(ds.t50(e)), ds.t50(e) = tk; end
            if tk - ds.t50(e) >= ds.d50 - 1e-12
                ds = do_trip(ds, tk, NM{e}, ds.t50(e)); done = true; break
            end
        end
        if done, break; end
        % inverse-time elements
        for q = 1:4
            e = 1 + (q == 4);                         % 1: phase element, 2: ground element
            if ds.inv(e) <= 0, continue; end
            M2 = m2(q) * ds.inv(e);
            if M2 > 1
                if isnan(ds.since(q)), ds.since(q) = tk; end
                if isnan(ds.first_pick), ds.first_pick = tk; end
                ds.p4(q) = ds.p4(q) + ds.dt_s * rate(ds, M2) * ds.itms(e);
                if ds.p4(q) >= 1
                    ds = do_trip(ds, tk, NAMES{q}, ds.since(q)); break
                end
            else
                ds.p4(q) = 0; ds.since(q) = NaN;
            end
        end
        if ds.trip, break; end
    end
end
pk = any(ds.p4 > 0) && ~ds.trip;
if pk && ~ds.pickup
    [~, q] = max(ds.p4); ds.out{end + 1} = sprintf('Pickup %s', NAMES{q});
elseif ~pk && ds.pickup && ~ds.trip
    ds.out{end + 1} = 'Dropout';
end
ds.pickup = pk;
ds.prog = max(ds.p4);
pub = struct('trip', ds.trip);
if isfield(par, 'tt') && par.tt, pub.TT = double(ds.trip); end
end

function ds = set_group(ds, G, g, t, src)
% activate setting group G (index g): pickups, multipliers and instantaneous thresholds
ds.inv = [inv2(G.p51, ds.g), inv2(G.n51, ds.g)];
ds.i50 = [sq(G.p50, ds.g), sq(G.n50, ds.g)];
ds.itms = [itms(G.tms_p), itms(G.tms_n)];
ds.base = [G.p51, G.n51]; ds.cur = ds.base; ds.gi = g; ds.group = G.group;
ds.out{end + 1} = sprintf('Setting group %s active (SG from %s)', G.group, src);
ds.out{end + 1} = sprintf('51P %s TMS %.2f, 51N %s TMS %.2f, 50P %s, 50N %s, IEC SI', ...
    amp(G.p51), G.tms_p, amp(G.n51), G.tms_n, amp(G.p50), amp(G.n50));
ds.set_log(end + 1) = struct('t', t, 'group', G.group, 'p51', G.p51, 'tms_p', G.tms_p, 'p50', G.p50, ...
    'n51', G.n51, 'tms_n', G.tms_n, 'n50', G.n50);
end

function ds = do_trip(ds, tk, elem, since)
ds.trip = true; ds.t_trip = tk; ds.elem = elem; ds.t_pick_trip = since;
ds.out{end + 1} = sprintf('Trip %s at %.4f s', elem, tk);
end

function r = rate(ds, M2)
% (M^0.02 - 1) / 0.14 from the table: binary search over the breakpoints, linear interpolation
if M2 >= ds.bx(end), r = ds.by(end); return; end
lo = 1; hi = ds.NB;
while hi - lo > 1
    mid = floor((lo + hi) / 2);
    if ds.bx(mid) <= M2, lo = mid; else, hi = mid; end
end
r = ds.by(lo) + (ds.by(hi) - ds.by(lo)) * (M2 - ds.bx(lo)) / (ds.bx(hi) - ds.bx(lo));
end

function v = opt(par, f, d)
if isfield(par, f) && ~isempty(par.(f)), v = par.(f); else, v = d; end
end
function v = inv2(pu, g)
if isempty(pu) || pu <= 0, v = 0; else, v = g / pu ^ 2; end
end
function v = sq(pu, g)
if isempty(pu) || pu <= 0, v = 0; else, v = pu ^ 2 / g; end
end
function v = itms(x)
if isempty(x) || x <= 0, v = 0; else, v = 1 / x; end
end
function s = amp(x)
if isempty(x) || x <= 0, s = 'off'; else, s = sprintf('%.0f A', x); end
end
