function H = poc_hunter(R, anchor)
%POC_HUNTER Fault Hunter of the PoC: judges one SimRELAY 2 run of overcurrent relays.
%   H = poc_hunter(R, anchor) takes the run R (sr2_run) and the anchor of the case (trip time of
%   each relay after fault inception in the same case without DER with the baseline settings,
%   struct with one field per relay; [] for islanded cases) and applies the rules of the
%   SimRELAY 1 Fault Hunter (engine/hunter.py) that concern overcurrent relays:
%     NT   a relay off the fault path tripped on an element already picked up before the fault
%     F-1  F-1A the primary did not pick up (blinded); F-1B it picked up but no relay cleared the
%          fault within the run; F-1C it tripped later than max(2 t_anchor, t_anchor + 0.2 s).
%          The finding keeps code F-1 and carries the subcode in field sub; H.sub lists them.
%     F-2  a relay off the fault path tripped during the fault and its zone stays supplied after the
%          primary clears the fault (sympathetic trip of a healthy section). A relay downstream of the
%          primary (its zone is de-energized by the primary anyway) gets F-2D: information only, not in
%          H.codes and not a false trip in the confusion counts; H.info lists it.
%     F-3  an upstream relay tripped before the primary, or less than 0.2 s after it, or the
%          backup was less than 0.2 s from tripping when the primary tripped
%     F-6  the fault still drew more than 1 A from a DER 0.1 s after a breaker on its path opened
%   and the confusion counts of dependability and security (should trip: the primary, or the
%   backup when the primary failed).
CTI_MIN = 0.20; BACKFEED_MIN = 0.10; I_LIVE = 1.0;
cfg = R.cfg; net = R.net;
ids = cellfun(@(d) d.id, cfg.ieds, 'UniformOutput', false); nI = numel(ids);
T = R.t(end);
f = cfg.faults{1}; t_on = f.t_on;
% trips of every relay (device under test of its protection point)
trip = nan(1, nI); elem = repmat({''}, 1, nI); since = nan(1, nI);
for u = 1:numel(cfg.duts)
    j = find(strcmp(ids, cfg.duts(u).ied)); ds = R.dut{u};
    if isfield(ds, 'trip') && ds.trip
        trip(j) = ds.t_trip; elem{j} = ds.elem;
        if isfield(ds, 't_pick_trip'), since(j) = ds.t_pick_trip; end
    end
end
cbo = inf(1, nI);
for e = R.events
    if strcmp(e.kind, 'CB_OPEN'), j = find(strcmp(ids, e.ied)); if ~isempty(j) && e.t > t_on, cbo(j) = min(cbo(j), e.t); end, end
end
% fault path, nearest relay first
par = containers.Map();
for b = net.branches, par(b.to) = b.from; end
up = chain(f.bus, par, net, ids);
P = 0; B = 0;
if numel(up) >= 1, P = up(1); end
if numel(up) >= 2, B = up(2); end
on = false(1, nI); on(up) = true;
F = struct('code', {}, 'ied', {}, 't', {}, 'text', {}, 'sub', {});
% NT: element picked up before the fault and still picked up at the trip
nt = false(1, nI);
for j = find(~isnan(trip) & ~on)
    if ~startsWith(elem{j}, '50') && since(j) < t_on - 1e-9
        nt(j) = true;
        F(end + 1) = fnd('NT', ids{j}, trip(j), sprintf('%s %s picked up at %.3f s, before the fault', ids{j}, elem{j}, since(j))); %#ok<AGROW>
    end
end
win = ~isnan(trip) & trip >= t_on - 1e-9 & trip <= T + 0.05 & ~nt;
t_first_open = min([cbo(cbo > t_on), T]);
pk = picked(R, ids, t_on, t_first_open);
% F-1
if P > 0
    dB = NaN;
    if ~isempty(anchor) && isfield(anchor, ids{P}), dB = anchor.(ids{P}); end
    if ~pk(P)
        F(end + 1) = fnd('F-1', ids{P}, t_on, sprintf('%s did not pick up for the fault at %s', ids{P}, f.bus), 'F-1A');
    elseif ~win(P) && ~any(win)
        F(end + 1) = fnd('F-1', ids{P}, t_on, sprintf('%s picked up but no relay cleared the fault at %s', ids{P}, f.bus), 'F-1B');
    elseif win(P) && ~isnan(dB)
        dP = trip(P) - t_on;
        if dP > max(2 * dB, dB + CTI_MIN)
            F(end + 1) = fnd('F-1', ids{P}, trip(P), sprintf('%s tripped %.3f s after inception, %.3f s without DER', ids{P}, dP, dB), 'F-1C');
        end
    end
end
% F-6
po = cbo(up); po = po(isfinite(po));
if ~isempty(po)
    t_cut = min(po);
    k0 = find(R.t >= t_cut + BACKFEED_MIN - 1e-9, 1);
    if ~isempty(k0)
        If = max(abs(R.I(k0:end, f.mch)), [], 2);
        if If(1) > I_LIVE
            stop = find(If <= I_LIVE, 1);
            if isempty(stop), tl = NaN; dur = T - t_cut; else, tl = R.t(k0 + stop - 1); dur = tl - t_cut; end
            F(end + 1) = fnd('F-6', '', t_cut, sprintf('fault at %s fed by DER for %.2f s after the grid side opened', f.bus, dur));
        end
    end
end
% F-2: relays downstream of the primary (dn) only lose a zone the primary de-energizes anyway (F-2D)
dn = false(1, nI);
if P > 0
    for j = 1:nI
        jj = find(strcmp({net.ieds.id}, ids{j}), 1);
        if isempty(jj) || j == P, continue; end
        dn(j) = any(chain(net.ieds(jj).to, par, net, ids) == P);
    end
end
for j = find(win & ~on)
    if dn(j)
        F(end + 1) = fnd('F-2D', ids{j}, trip(j), sprintf('%s tripped (%s) downstream of the primary %s, in the zone %s de-energizes', ids{j}, elem{j}, ids{P}, ids{P})); %#ok<AGROW>
    else
        F(end + 1) = fnd('F-2', ids{j}, trip(j), sprintf('%s tripped (%s) for a fault outside its path; its zone stays supplied after %s clears', ids{j}, elem{j}, pname(ids, P))); %#ok<AGROW>
    end
end
% F-3
if P > 0 && B > 0
    tP = trip(P); if ~win(P), tP = NaN; end
    for U = up(2:end)
        if ~win(U)
            if U == B && ~isnan(tP)
                rem = remaining(R, cfg, ids{U}, tP);
                if rem < CTI_MIN
                    F(end + 1) = fnd('F-3', ids{U}, tP, sprintf('backup %s was %.0f ms from tripping when %s tripped', ids{U}, 1000 * rem, ids{P})); %#ok<AGROW>
                end
            end
            continue
        end
        if ~pk(P) && isnan(tP) && U == B, continue; end
        tU = trip(U);
        if isnan(tP) || tU < tP || tU - tP < CTI_MIN
            F(end + 1) = fnd('F-3', ids{U}, tU, sprintf('%s tripped at %.3f s, primary %s at %.3f s', ids{U}, tU, ids{P}, tP)); %#ok<AGROW>
        end
    end
end
% confusion counts
cf = struct('TP', 0, 'TN', 0, 'FP', 0, 'FN', 0);
Pfail = P > 0 && ~win(P);
for j = 1:nI
    should = (j == P) || (Pfail && j == B);
    did = win(j) && ~(dn(j) && ~should);      % F-2D is not a false trip
    if should && did, cf.TP = cf.TP + 1; elseif should, cf.FN = cf.FN + 1; elseif did, cf.FP = cf.FP + 1; else, cf.TN = cf.TN + 1; end
end
codes = unique({F.code}); info = intersect(codes, {'F-2D'}); codes = setdiff(codes, {'F-2D'});
sub = {F.sub}; sub = unique(sub(~cellfun(@isempty, sub)));
H = struct('codes', {codes}, 'sub', {sub}, 'info', {info}, 'findings', F, 'confusion', cf, 'primary', '', 'backup', '', ...
    'trip', struct(), 'dependability', cf.TP / max(cf.TP + cf.FN, 1), 'security', cf.TN / max(cf.TN + cf.FP, 1));
if P > 0, H.primary = ids{P}; end
if B > 0, H.backup = ids{B}; end
for j = 1:nI
    H.trip.(ids{j}) = struct('t', trip(j) - t_on, 'elem', elem{j}, 'cb_open', cbo(j) - t_on);
end
end

function up = chain(b, par, net, ids)
% relays on the path from bus b to the source, nearest first
up = [];
while isKey(par, b)
    p = par(b);
    jj = find(strcmp({net.ieds.from}, p) & strcmp({net.ieds.to}, b), 1);
    if ~isempty(jj), up(end + 1) = find(strcmp(ids, net.ieds(jj).id)); end %#ok<AGROW>
    b = p;
end
end

function s = pname(ids, P)
if P > 0, s = ids{P}; else, s = 'the primary'; end
end

function x = fnd(code, ied, t, text, sub)
if nargin < 5, sub = ''; end
x = struct('code', code, 'ied', ied, 't', t, 'text', text, 'sub', sub);
end

function pk = picked(R, ids, t0, t1)
pk = false(1, numel(ids));
for e = R.rev
    if strcmp(e.type, 'PICKUP') && e.t >= t0 - 1e-9 && e.t <= t1 + 1e-6
        j = find(strcmp(ids, e.id)); pk(j) = true;
    end
    if strcmp(e.type, 'TRIP') && e.t >= t0 - 1e-9 && e.t <= t1 + 1e-6
        j = find(strcmp(ids, e.id)); pk(j) = true;
    end
end
end

function rem = remaining(R, cfg, ied, tP)
% time the backup still needed when the primary tripped, from the slope of its 51 progress
rem = inf;
u = find(strcmp({cfg.duts.ied}, ied), 1);
if isempty(u), return; end
k = find(R.t >= tP - 1e-9, 1);
if isempty(k) || k < 12, return; end
p = R.prog(k, u); p0 = R.prog(k - 10, u);
if isnan(p) || p <= 0 || isnan(p0) || p <= p0, return; end
rate = (p - p0) / (R.t(k) - R.t(k - 10));
rem = (1 - p) / rate;
end
