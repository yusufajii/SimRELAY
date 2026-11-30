function y = sr2_step(u, stage, idx)
%SR2_STEP SimRELAY 2 environment: one stage per block of the Simulink model (sr2_build).
%   Every block of the protection layer is an Interpreted MATLAB Function that calls
%       y = sr2_step(u, stage, idx)
%   once per solver step, with u = [tau; inputs of the block] and inputs that come from the
%   signal lines of the diagram (sizes and order in sr2_io_layout):
%     'der', j      DER controller j         V and I at its terminals, transfer trip received
%                                            y = [online; Re; Im of the source command] (peak)
%     'mu', j       merging unit j           CT currents and VT voltages of protection point j
%                                            y = Sampled Values of the step
%     'oracle'      Oracle data bus          all V and I       y = true values for each device
%     'dut', k      device under test k      its SV, the datasets delivered by the tier (and the
%                                            Oracle values)    y = published dataset (Pub)
%     'cb', j       breaker interface j      Pub of the devices that drive breaker j: GOOSE
%                                            publication, GOOSE link, sr2_cb_if
%                                            y = time at which the contacts part (Inf: none)
%     'comm'        communication network    all V and I, Pub of every device: offers the datasets
%                                            of this step and delivers what arrives by the next one
%                                            y = [Inbox; transfer trip received at each DER gateway]
%     'plant'       breakers and faults      contact times of the interfaces, measured currents:
%                                            scheduled operations, contacts, faults, islanding
%                                            y = [CB; SUB; fault switches; Re; Im of the source]
%   Order inside one step (data dependencies and block priorities of the model): DER, merging
%   units, Oracle bus, devices under test, breaker interfaces, communication network, plant.
%   This is the order of the single-block environment of stage 1, so the results are the same.
%   The inbox and the transfer trip reach the devices and DERs through a Unit Delay: the network
%   delivers at the end of step k what arrives by t(k+1), the time the devices read it.
%   The devices under test see the plant only through SV, GOOSE and the tier datasets.
%   sr2_step([], 'reset') clears the state; st = sr2_step([], 'state') returns it.
global SR2 %#ok<GVMIS>
persistent st LY
switch stage
    case 'reset', st = []; LY = []; y = []; return
    case 'state', y = st; return
end
cfg = SR2;
if isempty(st)
    st = sr2_state0(cfg); st.k = 1; LY = sr2_io_layout(cfg);
    st.der_tt_src = zeros(1, numel(cfg.ders));    % comm node that sent the transfer trip to each DER gateway
end
pk = sqrt(2); dt = cfg.dt;
t = u(1) - cfg.t_init;
init = t < -1e-9;
v = u(2:end);
nI = numel(cfg.ieds); nD = numel(cfg.ders); nU = numel(cfg.duts);
if st.topo_key < 0, [st.grid, st.comp] = islands(cfg, st); st.topo_key = topo_key(st, nI); end
switch stage
    % ================================================================== DER controller
    case 'der'
        j = idx; d = cfg.ders{j}; s = st.der(j);
        Vd = cplx(v(1:6)) / pk; Vd(d.vnodes == 0) = 0;
        Iout = -cplx(v(7:12)) / pk; Iout(d.meas == 0) = 0;
        src = round(v(13));
        if init
            s = der_init(d, s, Vd, st, cfg);
        else
            if src > 0 && isinf(st.der_tt_at(j))      % transfer trip received by the DER gateway (III-6)
                st.der_tt_at(j) = t + cfg.t_cb;
                st.ev(end + 1) = evt('TT_RX', t, d.id, sprintf('%s transfer trip received from %s', d.id, st.comm.nodes{src}));
            end
            if ~s.online && ~s.joined && d.connect_at >= 0 && t >= d.connect_at - 1e-9
                s = der_connect(d, s, Vd, t, st);         % interface breaker closes (condition change)
                st.ev(end + 1) = evt('DER_CONNECT', t, d.id, sprintf('%s at bus %s connected, %.0f kVA', d.id, d.bus, d.S / 1e3));
            end
            s = der_update(d, s, Vd, Iout, t, dt, any(st.fault_on), st);
            if s.online && t >= st.der_tt_at(j) - 1e-9    % interface breaker open
                s.online = false; s.reason = 5;
                st.ev(end + 1) = evt('DER_TRIP', t, d.id, sprintf('%s at bus %s: transfer trip (R-GOOSE III-6)', d.id, d.bus));
            end
            if s.online
                v1 = st.Ainv * Vd;
                unintentional = ~ismember(cfg.der_bus(j), st.grid);
                [s, txt] = der_protection(d, s, abs(v1(2)) / d.vbase, unintentional, t, dt);
                if ~isempty(txt), st.ev(end + 1) = evt('DER_TRIP', t, d.id, sprintf('%s at bus %s: %s', d.id, d.bus, txt)); end
            end
        end
        s = der_command(d, s, Vd, t, st);
        st.der(j) = s;
        if d.code == 2, x = s.Iinj; else, x = s.Eeff; end
        y = [double(s.online); real(pk * x); imag(pk * x)];

    % ================================================================== merging unit
    case 'mu'
        y = zeros(LY.sv_len, 1);
        if init, return; end
        j = idx; ied = cfg.ieds{j};
        I = cplx(v(1:6)) / pk; I(ied.meas == 0) = 0;
        V = cplx(v(7:12)) / pk; V(ied.vnodes == 0) = 0;
        [fr, st.mu(j)] = sr2_mu(st.mu(j), cfg.mu, I, V, t, dt, cfg.f0);
        nm = matlab.lang.makeValidName(st.mu(j).svID);
        if isfield(st.sv, nm)
            L = st.sv.(nm);
            L.t = [L.t fr.t]; L.smpCnt = [L.smpCnt fr.smpCnt]; L.I = [L.I fr.I]; L.V = [L.V fr.V];
            st.sv.(nm) = L;
        end
        y = reshape([fr.t; fr.smpCnt; double(fr.I); double(fr.V); double(fr.q)], [], 1);

    % ================================================================== Oracle data bus
    case 'oracle'
        y = zeros(max(LY.oracle_len, 1), 1);
        if init, return; end
        [V, Im] = all_vi(v, cfg);
        cur = sr2_comm_sample(cfg, st, V, Im);
        for k = 1:nU
            d = LY.dut(k); o = d.ooff;
            for e = 1:numel(d.ofl)
                F = st.comm.flows([st.comm.flows.f] == d.ofl(e));
                y(o + (1:d.ons(e))) = enc(cur(F.si)); o = o + d.ons(e);
            end
        end

    % ================================================================== device under test
    case 'dut'
        k = idx; D = cfg.duts(k); d = LY.dut(k);
        y = zeros(LY.pub_len, 1);
        if init, return; end
        off = 0;
        in.sv = {};
        mus = st.dut_mu{k};
        for q = 1:numel(mus)                        % Sampled Values through the process bus link
            fr = reshape(v(off + (1:LY.sv_len)), 11, LY.nsmp); off = off + LY.sv_len;
            svID = st.mu(mus(q)).svID;
            for s = 1:LY.nsmp                        % one SV frame per sample, each leaves at its own time
                one = struct('svID', svID, 'smpCnt', fr(2, s), 't', fr(1, s), 'I', int32(fr(3:6, s)), ...
                    'V', int32(fr(7:10, s)), 'q', uint32(fr(11, s)), 'smpSynch', cfg.mu.smp_synch, 'n', 1);
                st.svl{k}{q} = sr2_link(st.svl{k}{q}, 'send', one, fr(1, s));
            end
            [st.svl{k}{q}, got] = sr2_link(st.svl{k}{q}, 'deliver', t);
            in.sv = [in.sv got];
        end
        % datasets of the tier delivered to this IED, one cell array per protocol handler
        in.goose = {}; in.rgoose = {}; in.mms = {}; in.iec104 = {}; in.oracle = {}; in.dlms = {};
        seg = dec(v(off + d.ioff + (1:d.ilen))); o = 0;
        for e = 1:numel(d.fl)
            ns = d.ns(e); n = seg(o + 1); o = o + 1;
            for s = 1:LY.S
                w = seg(o + (1:3 * ns + 1)); o = o + 3 * ns + 1;
                if s > n, continue; end
                in.(d.proto{e}){end + 1} = struct('ds', d.ds{e}, 'src', d.src{e}, 'sigs', {d.sigs{e}}, 'v', w(1:ns), ...
                    'ts', w(ns + (1:ns)), 'mask', logical(w(2 * ns + (1:ns))), 'q', w(end), 'info', struct());
            end
        end
        off = off + LY.inbox_pad;
        if d.olen > 0                               % Oracle data bus: true values of this step
            seg = dec(v(off + d.ooff + (1:d.olen))); o = 0;
            for e = 1:numel(d.ofl)
                ns = d.ons(e);
                in.oracle{end + 1} = struct('ds', d.ods{e}, 'src', d.osrc{e}, 'sigs', {d.osigs{e}}, 'v', seg(o + (1:ns)), ...
                    'ts', repmat(t, ns, 1), 'mask', true(ns, 1), 'q', 0, 'info', struct());
                o = o + ns;
            end
        end
        in = rmfield(in, 'dlms');
        st.dut_rx(k, :) = st.dut_rx(k, :) + [numel(in.goose) numel(in.rgoose) numel(in.mms) numel(in.iec104) numel(in.oracle)];
        fcn = str2func(D.fcn);
        [st.dut{k}, pub] = fcn(st.dut{k}, in, t, D.params);
        ds = st.dut{k}; host = cfg.ieds{mus(1)}.id;
        tt = 0; has_tt = isfield(pub, 'TT');
        if has_tt                                   % transfer trip to the DERs paired with this IED (III-6)
            tt = double(pub.TT);
            for kk = find(strcmp({cfg.cm.sigs.kind}, 'cmd_tt') & strcmp({cfg.cm.sigs.owner}, host)), st.dut_tt(cfg.cm.sigs(kk).ref) = tt; end
        end
        if isfield(ds, 'out') && ~isempty(ds.out)  % text for the Relay Output Window
            for q = 1:numel(ds.out)
                st.rout(end + 1) = struct('t', t, 'id', host, 'dut', D.id, 'text', ds.out{q});
            end
            st.dut{k}.out = {};
        end
        pkup = isfield(ds, 'pickup') && ds.pickup;
        if pkup ~= st.dut_pick(k)
            st.dut_pick(k) = pkup;
            st.rev(end + 1) = revt(t, host, ternary(pkup, 'PICKUP', 'DROPOUT'), ternary(pkup, 'pickup', 'dropout'), ...
                sprintf('%s %s %s', host, D.id, ternary(pkup, 'PICKUP', 'dropout')));
        end
        tr = isfield(pub, 'trip') && pub.trip;
        if tr && ~st.dut_trip(k)
            st.dut_trip(k) = true;
            ttr = t; if isfield(ds, 't_trip') && isfinite(ds.t_trip), ttr = ds.t_trip; end
            st.rev(end + 1) = revt(ttr, host, 'TRIP', 'trip', sprintf('%s TRIP %s (GOOSE %s/LLN0$GO$Trip)', host, D.id, D.id));
        end
        prog = 0;
        if isfield(ds, 'prog'), st.log.prog(st.k, k) = ds.prog; if isfinite(ds.prog), prog = ds.prog; end, end
        st.log.trip(st.k, k) = tr;
        y = [double(tr); double(has_tt); tt; double(pkup); prog];

    % ================================================================== breaker interface
    case 'cb'
        j = idx;
        if ~init
            q0 = 0;
            for k = LY.cb(j).duts                   % GOOSE publication of the devices that drive this breaker
                w = v(q0 + (1:LY.pub_len)); q0 = q0 + LY.pub_len;
                pub = struct('trip', w(1) > 0.5);
                if w(2) > 0.5, pub.TT = w(3); end
                [st.pub{k}, msgs] = sr2_goose_pub(st.pub{k}, 'step', pub, t);
                for q = 1:numel(st.dut_tg{k})
                    for mm = 1:numel(msgs)
                        st.gl{k}{q} = sr2_link(st.gl{k}{q}, 'send', msgs{mm}, msgs{mm}.t_pub);
                    end
                end
            end
            for k = 1:nU                            % GOOSE link to this breaker interface
                tg = st.dut_tg{k};
                for q = find(tg == j)
                    [st.gl{k}{q}, got] = sr2_link(st.gl{k}{q}, 'deliver', t);
                    for mm = 1:numel(got)
                        m = got{mm};
                        st.goose(end + 1) = struct('gocbRef', m.gocbRef, 'stNum', m.stNum, 'sqNum', m.sqNum, ...
                            'trip', m.data.trip, 't_send', m.t_send, 't_arr', m.t_arr, 'to', cfg.ieds{j}.id);
                        [st.cbif(j), e] = sr2_cb_if(st.cbif(j), 'receive', m, st.cb(j) == 1);
                        st.ev = [st.ev e];
                    end
                end
            end
            [st.cbif(j), e] = sr2_cb_if(st.cbif(j), 'supervise', t);
            st.ev = [st.ev e];
        end
        y = st.cbif(j).open_at;
        if ~isfinite(y), y = -1; end                % the block carries finite values: -1 means no trip

    % ================================================================== communication network
    case 'comm'
        y = zeros(LY.comm_len, 1);
        if init, return; end
        [V, Im] = all_vi(v, cfg);
        w = reshape(v(2 * cfg.N + 2 * cfg.n_meas + (1:LY.pub_len * nU)), LY.pub_len, nU);
        if ~isempty(cfg.adapt), st = adapt_unit(cfg, st, t); end   % central unit P: setting group command
        sc = st;                                    % published datasets of this step, from the Pub lines
        for k = 1:nU
            sc.dut_pick(k) = w(4, k) > 0.5; sc.dut_trip(k) = st.dut_trip(k) || w(1, k) > 0.5;
            if w(2, k) > 0.5
                host = cfg.ieds{st.dut_mu{k}(1)}.id;
                for kk = find(strcmp({cfg.cm.sigs.kind}, 'cmd_tt') & strcmp({cfg.cm.sigs.owner}, host)), sc.dut_tt(cfg.cm.sigs(kk).ref) = w(3, k); end
            end
        end
        st.comm = sr2_comm_step(st.comm, 'offer', t, sr2_comm_sample(cfg, sc, V, Im));
        tn = t + dt;
        if tn <= cfg.T + 1e-9
            [st.comm, inbox] = sr2_comm_step(st.comm, 'deliver', tn);
            for nd = 1:numel(inbox)                 % inbox vector of every device under test
                if isempty(inbox{nd}), continue; end
                for p = {'goose', 'rgoose', 'mms', 'iec104'}
                    ms = inbox{nd}.(p{1});
                    for q = 1:numel(ms)
                        m = ms{q}; a = LY.fmap(m.f, :);
                        if a(1) == 0, continue; end
                        ns = LY.dut(a(1)).ns(a(2)); o = a(3);
                        n = y(o + 1);
                        if n >= LY.S, continue; end
                        y(o + 1) = n + 1;
                        b = o + 1 + n * (3 * ns + 1);
                        y(b + (1:3 * ns + 1)) = enc([m.v(:); m.ts(:); double(m.mask(:)); m.q]);
                    end
                end
            end
            for j = 1:nD                            % transfer trip datasets that reached a DER gateway
                nd = st.der_node(j);
                if nd == 0 || isempty(inbox{nd}) || st.der_tt_src(j) > 0, continue; end
                ms = [inbox{nd}.rgoose, inbox{nd}.goose, inbox{nd}.mms];
                for q = 1:numel(ms)
                    m = ms{q};
                    if strcmp(m.ds, 'TT') && any(m.v(logical(m.mask)) > 0.5)
                        st.der_tt_src(j) = find(strcmp(st.comm.nodes, m.src), 1);
                    end
                end
            end
        end
        y(LY.inbox_pad + (1:nD)) = st.der_tt_src;

    % ================================================================== breakers and faults
    case 'plant'
        open_at = v(1:nI);
        Im = (v(nI + (1:cfg.n_meas)) + 1i * v(nI + cfg.n_meas + (1:cfg.n_meas))) / pk;
        tn = t + dt;
        if cfg.sub.t_island >= 0 && tn >= cfg.sub.t_island - 1e-9 && st.sub
            st.sub = 0;
            st.ev(end + 1) = evt('ISLAND', cfg.sub.t_island, 'SUB', 'Substation breaker opened; islanded operation');
        end
        while st.ev_i <= numel(cfg.events) && cfg.events{st.ev_i}.t <= tn + 1e-9
            ev = cfg.events{st.ev_i};
            st.cb(ev.ied) = ev.type; st.ev_i = st.ev_i + 1;
            st.ev(end + 1) = evt(ternary(ev.type == 1, 'CB_CLOSE', 'CB_OPEN'), ev.t, cfg.ieds{ev.ied}.id, 'Scheduled breaker operation');
        end
        for j = 1:nI                                % contacts part at the time the interface set
            if st.cb(j) && open_at(j) >= 0 && tn >= open_at(j) - 1e-9
                st.cb(j) = 0;
                st.ev(end + 1) = evt('CB_OPEN', open_at(j), cfg.ieds{j}.id, ...
                    sprintf('Breaker %s open (trip from %s); applied at the solver step %.4f s', cfg.ieds{j}.id, st.cbif(j).trip_by, tn));
                st.cbif(j).open_at = inf;
            end
        end
        for f = 1:numel(cfg.faults)
            fl = cfg.faults{f};
            on = fl.t_on <= tn + 1e-9 && tn < fl.t_off && isinf(st.fault_clear(f));
            if st.fault_on(f) && ~ismember(cfg.fault_bus(f), st.grid)
                fed = false;
                for j = 1:nD
                    if st.der(j).online && st.comp(cfg.der_bus(j)) == st.comp(cfg.fault_bus(f)), fed = true; end
                end
                If = max(abs(Im(fl.mch(fl.mch > 0))));
                if ~fed && (isempty(If) || If < 1.0)
                    st.fault_clear(f) = t; on = false;
                    st.ev(end + 1) = evt('FAULT_OUT', t, '', sprintf('Fault %s at %s extinguished: isolated without a source', fl.id, fl.bus));
                end
            end
            if on && ~st.fault_on(f)
                st.ev(end + 1) = evt('FAULT_ON', fl.t_on, '', sprintf('%s fault %s at bus %s, phases %s, Rf %.3g ohm', fl.type, fl.id, fl.bus, fl.phases, fl.rf));
            end
            st.fault_on(f) = on;
        end
        n = st.log.n + 1; st.log.n = n;             % log of the step
        st.log.t(n) = t; st.log.cb(n, :) = st.cb; st.log.sub(n) = st.sub;
        for j = 1:nD, st.log.der_on(n, j) = st.der(j).online; end
        for f = 1:numel(cfg.faults), st.log.fault(n, f) = st.fault_on(f); end
        key = topo_key(st, nI);                     % islands for the next step
        if key ~= st.topo_key, [st.grid, st.comp] = islands(cfg, st); st.topo_key = key; end
        st.k = st.k + 1;
        y = plant_out(cfg, st);
end
end

% =================================================================== adaptation unit
function st = adapt_unit(cfg, st, t)
% Central unit P of an adaptive scheme (cfg.adapt). P holds the state it has received over the tier
% (MMS reports of the DER gateways, flow RPT); when that state matches another operating state of
% the scheme it computes the settings of that state (the computation time of the scheme, measured
% when the run was prepared) and then sends the new setting group to every relay (dataset SG, MMS
% Operate). The relays switch when the command arrives (sr2_dut_ocr).
%   cfg.adapt: sigs (signal names P watches), states (one row per setting group), t_comp (per
%   group, s), g0 (initial group), label (group names), scheme.
A = cfg.adapt;
if ~isfield(st, 'ad')
    p = find(strcmp(st.comm.nodes, 'P'), 1);
    si = cellfun(@(n) find(strcmp({cfg.cm.sigs.n}, n), 1), A.sigs);
    st.ad = struct('p', p, 'si', si, 'g', A.g0, 'pend', 0, 't_ready', inf, 'log', struct('t', {}, 'kind', {}, 'g', {}));
end
if isempty(st.ad.p), return; end
known = st.comm.val(st.ad.p, st.ad.si);
gnew = find(all(abs(A.states - known(:).') < 0.5, 2), 1);
if ~isempty(gnew) && gnew ~= st.ad.g && gnew ~= st.ad.pend
    st.ad.pend = gnew; st.ad.t_ready = t + A.t_comp(gnew);
    st.ad.log(end + 1) = struct('t', t, 'kind', 'detect', 'g', gnew);
    st.ev(end + 1) = evt('ADAPT_DETECT', t, 'P', sprintf('P: new operating state reported (%s); %s computes group %s, %.3f s', ...
        strjoin(A.sigs, ', '), A.scheme, A.label{gnew}, A.t_comp(gnew)));
elseif ~isempty(gnew) && gnew == st.ad.g && st.ad.pend > 0     % state went back before the computation ended
    st.ad.pend = 0; st.ad.t_ready = inf;
end
if st.ad.pend > 0 && t >= st.ad.t_ready - 1e-9
    st.ad.g = st.ad.pend; st.ad.pend = 0; st.ad.t_ready = inf;
    st.ad.log(end + 1) = struct('t', t, 'kind', 'send', 'g', st.ad.g);
    st.ev(end + 1) = evt('ADAPT_SEND', t, 'P', sprintf('P: setting group %s sent to the relays (SG, MMS Operate)', A.label{st.ad.g}));
end
end

% =================================================================== helpers
function x = enc(x)
% signal lines carry finite values only: NaN and Inf of a dataset travel as reserved values
x(isnan(x)) = -7.77e307; x(x == inf) = 8.88e307; x(x == -inf) = -8.88e307;
end
function x = dec(x)
x(x == -7.77e307) = NaN; x(x == 8.88e307) = inf; x(x == -8.88e307) = -inf;
end
function y = plant_out(cfg, st)
pk = sqrt(2); E = pk * cfg.sub.E * st.POS;
y = [st.cb(:); st.sub; double(st.fault_on(:)); real(E); imag(E)];
end
function z = cplx(x)
z = x(1:3) + 1i * x(4:6);
end
function [V, Im] = all_vi(v, cfg)
N = cfg.N; M = cfg.n_meas; pk = sqrt(2);
V = (v(1:N) + 1i * v(N + (1:N))) / pk;
Im = (v(2 * N + (1:M)) + 1i * v(2 * N + M + (1:M))) / pk;
end
function k = topo_key(st, nI)
k = sum(st.cb .* 2 .^ (0:nI - 1)) + 2 ^ nI * st.sub;
end
function e = evt(kind, t, ied, text)
e = struct('kind', kind, 't', t, 'ied', ied, 'text', text);
end
function e = revt(t, id, type, kind, text)
e = struct('t', t, 'src', 'IED', 'id', id, 'type', type, 'kind', kind, 'text', text);
end
function v = ternary(c, a, b)
if c, v = a; else, v = b; end
end
function [grid, comp] = islands(cfg, st)
nb = cfg.n_bus; adj = cell(nb, 1);
for e = 1:numel(cfg.topo)
    tp = cfg.topo(e);
    if tp.ied > 0 && ~st.cb(tp.ied), continue; end
    adj{tp.f}(end + 1) = tp.t; adj{tp.t}(end + 1) = tp.f;
end
comp = zeros(1, nb); lab = 0;
for s = 1:nb
    if comp(s), continue; end
    lab = lab + 1; stack = s; comp(s) = lab;
    while ~isempty(stack)
        x = stack(end); stack(end) = [];
        for y = adj{x}
            if ~comp(y), comp(y) = lab; stack(end + 1) = y; end %#ok<AGROW>
        end
    end
end
if st.sub, grid = find(comp == comp(cfg.sub.bus)); else, grid = []; end
end

% ------------------------------------------------------------------ DER (SimRELAY 1 models)
function g = irradiance(d, t)
irr = reshape(d.irr, [], 2);
if size(irr, 1) == 1, g = irr(1, 2); return; end
irr = sortrows(irr, 1);
g = interp1(irr(:, 1), irr(:, 2), t, 'linear', 'extrap');
g = min(max(g, min(irr(:, 2))), max(irr(:, 2)));
end
function p = p_avail(d, t)
if d.pv, p = d.p_set * irradiance(d, t) / 1000; else, p = d.p_set; end
end
function s = der_init(d, s, Vd, st, cfg)
v = st.Ainv * Vd; V1 = v(2);
if ~s.online, return; end
if cfg.sub.closed0 == 0 && d.code ~= 2, s.E1 = 1.03 * d.vbase; return; end   % islanded at t = 0: grid-forming source is the swing
S = complex(p_avail(d, 0), d.q_set) * d.S;
if abs(V1) > 1, I1 = conj(S / (3 * V1)); else, I1 = 0; end
if d.code == 2, s.I1 = I1; s.I2 = 0; else, s.E1 = V1 + d.z1 * I1; end
end
function s = der_connect(d, s, Vd, t, st)
% interface breaker closes: the source starts at the operating point of its set-points
s.online = true; s.joined = true; s.reason = 0; s.isl = 0; s.uv1 = 0; s.uv2 = 0;
v = st.Ainv * Vd; V1 = v(2);
S = complex(p_avail(d, t), d.q_set) * d.S;
if abs(V1) > 1, I1 = conj(S / (3 * V1)); else, I1 = 0; end
if d.code == 2, s.I1 = 0; s.I2 = 0; else, s.E1 = V1 + d.z1 * I1; s.tf0 = NaN; end
end
function z = sg_z1(d, s, t)
if isnan(s.tf0), x = d.xdpp;
else
    tt = max(t - s.tf0, 0);
    x = d.xd + (d.xdp - d.xd) * exp(-tt / d.tdp) + (d.xdpp - d.xdp) * exp(-tt / d.tdpp);
end
z = complex(d.ra, x) * d.Zbase + d.ztx;
end
function s = der_update(d, s, Vd, Iout, t, dt, any_fault, st)
if ~s.online, s.I1 = 0; s.I2 = 0; return; end
switch d.code
    case 1
        if any_fault && isnan(s.tf0), s.tf0 = t; end
        if ~any_fault, s.tf0 = NaN; end
    case 2
        [I1t, I2t, s] = gfl_target(d, s, Vd, t);
        kf = 1 - exp(-dt / d.tau);
        s.I1 = s.I1 + (I1t - s.I1) * kf; s.I2 = s.I2 + (I2t - s.I2) * kf;
        Iabc = st.A * [0; s.I1; s.I2];
        m = max(abs(Iabc)) / (d.imax * d.Ibase);
        if m > 1, s.I1 = s.I1 / m; s.I2 = s.I2 / m; end
    case 3
        if s.limited && ~any_fault, s.limited = false; end
        if ~s.limited
            m = max(abs(Iout)) / (d.imax * d.Ibase);
            if m > 1, s.limited = true; s.Ilim = Iout / m; end
        end
end
end
function [I1, I2, s] = gfl_target(d, s, Vd, t)
a = exp(2i*pi/3);
v = (1 / 3) * [1 1 1; 1 a a^2; 1 a^2 a] * Vd;
V1 = v(2); V2 = v(3);
v1pu = abs(V1) / d.vbase;
if abs(V1) > 1e-3 * d.vbase, ang = angle(V1); else, ang = 0; end
if d.mc
    if v1pu < d.mc_v, s.ceased = true; elseif v1pu > d.mc_v + 0.05, s.ceased = false; end
end
if s.ceased, I1 = 0; I2 = 0; return; end
P = p_avail(d, t);
if v1pu >= 0.9
    ip = P / max(v1pu, 0.5); iq = -d.q_set / max(v1pu, 0.5);
elseif ~d.frt_q
    ip = min(P / max(v1pu, 0.05), d.imax); iq = 0;
else
    iqm = min(d.imax, d.kq * (0.9 - v1pu) + max(d.q_set, 0));
    ip = min(P / max(v1pu, 0.05), sqrt(max(d.imax ^ 2 - iqm ^ 2, 0)));
    iq = -iqm;
end
mag = hypot(ip, iq);
if mag > d.imax, ip = ip * d.imax / mag; iq = iq * d.imax / mag; end
I1 = complex(ip, iq) * d.Ibase * exp(1i * ang);
I2 = 0;
if d.neg_seq && v1pu < 0.9
    v2pu = abs(V2) / d.vbase;
    i2 = min(d.k2 * v2pu, max(d.imax - abs(complex(ip, iq)), 0));
    I2 = 1i * i2 * d.Ibase * exp(1i * angle(V2));
end
end
function s = der_command(d, s, Vd, t, st)
if ~s.online, s.Iinj = zeros(3, 1); s.Eeff = Vd; return; end
switch d.code
    case 1
        zt = sg_z1(d, s, max(t, 0));
        s.Eeff = Vd + (s.E1 * st.POS - Vd) * (d.z1 / zt);
    case 2
        s.Iinj = st.A * [0; s.I1; s.I2];
    case 3
        if s.limited, s.Eeff = Vd + d.z1 * s.Ilim; else, s.Eeff = s.E1 * st.POS; end
end
end
function [s, txt] = der_protection(d, s, v1pu, unintentional, t, dt)
txt = '';
if d.trip_at >= 0 && t >= d.trip_at
    s.online = false; s.reason = 1; txt = 'manual trip (scenario)'; return
end
lv = {d.uv2, d.uv1}; nm = {'uv2', 'uv1'};
for q = 1:2
    if v1pu < lv{q}(1)
        s.(nm{q}) = s.(nm{q}) + dt;
        if s.(nm{q}) >= lv{q}(2)
            s.online = false; s.reason = 1 + q; s.vtrip = v1pu;
            txt = sprintf('undervoltage %s (V1 %.2f pu)', upper(nm{q}), v1pu); return
        end
    else
        s.(nm{q}) = 0;
    end
end
if unintentional
    s.isl = s.isl + dt;
    if s.isl >= d.t_anti_island, s.online = false; s.reason = 4; txt = 'anti-islanding'; end
else
    s.isl = 0;
end
end
