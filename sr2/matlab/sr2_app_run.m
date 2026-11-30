function info = sr2_app_run(scfile, outdir, runid, mode)
%SR2_APP_RUN Run one scenario of the web app and write its result in the app's format.
%   sr2_app_run(scfile, outdir, runid) reads the scenario written by the app (JSON, the scenario
%   format of SimRELAY 1: der.units, load, grid, faults, relays, events, sim), translates it into
%   a SimRELAY 2 scenario (sr2_scenario), simulates it on the Simscape phasor model and writes
%     outdir/result.json   the run as the app shows it (same fields as SimRELAY 1)
%     outdir/wave.mat      phasor series for the oscilloscope and the phasor view
%     outdir/wave.json     indices of the phasor series
%   The device under test of every protection point comes from relays.default and
%   relays.classes: 'PROBE' (environment test probe, sr2_dut_probe) or 'NONE'.
%   The ground truth (fault path, primary and backup) is the radial path from bus 800 to the
%   fault; the Fault Hunter comparison itself comes with the oracle of the next stage.
%   sr2_app_run(scfile, [], [], 'open') builds the Simscape model of the scenario and opens it in
%   the Simulink Editor without simulating (Simulink button of the app).
persistent NET
global SR2 %#ok<GVMIS>
if isempty(NET), NET = sr2_tune_taps(sr2_network()); end
net = NET;
A = jsondecode(fileread(scfile));
[sc, notes] = translate(A, net);
if nargin >= 4 && strcmp(mode, 'open')
    cfg = sr2_netlist(net, sc); SR2 = cfg; sr2_step([], 'reset');
    mdl = 'sr2_model';
    if bdIsLoaded(mdl), close_system(mdl, 0); end
    sr2_build(cfg, mdl); set_param(mdl, 'Tag', cfg.structure_key);
    open_system(mdl);
    info = struct('model', mdl, 'notes', {notes});
    return
end
R = sr2_run(sc, net);
if ~exist(outdir, 'dir'), mkdir(outdir); end
P = pack(R, A, runid, notes);
fid = fopen(fullfile(outdir, 'result.json'), 'w', 'n', 'UTF-8');
fwrite(fid, jsonencode(P), 'char'); fclose(fid);
write_waves(R, outdir);
info = struct('wall', R.wall, 'build', R.t_build);
end

% ======================================================================== scenario
function [sc, notes] = translate(A, net)
notes = {};
g = getf(A, 'sim', struct());
sc = sr2_scenario('name', char(getf(A, 'name', 'scenario')), 'T', getf(g, 'duration', 1.0), ...
    't_cb', getf(g, 't_cb', 0.06));
cm = getf(A, 'comm', struct());
sc.comm.tier = upper(char(getf(cm, 'tier', 'ORACLE')));     % communication tier: links and protocol handlers (sr2_comm_model)
ld = getf(A, 'load', struct());
lvl = getf(ld, 'level', 'puncak_malam');
sc.load_level = lvl;
if isfield(ld, 'clpu') && getf(ld.clpu, 'enable', false)
    notes{end + 1} = 'Cold load pickup is not modelled in SimRELAY 2 yet; it was ignored.';
end
gr = getf(A, 'grid', struct());
if strcmp(getf(gr, 'mode', 'grid'), 'island'), sc.t_island = getf(gr, 't_island', 0); if isempty(sc.t_island), sc.t_island = 0; end, end
cp = getf(gr, 'caps', struct());
f = fieldnames(cp);
for k = 1:numel(f), if ~cp.(f{k}), sc.caps_off{end + 1} = f{k}; end, end
cbi = getf(gr, 'cb_init', struct());
f = fieldnames(cbi);
for k = 1:numel(f), sc.cb_init.(f{k}) = double(logical(cbi.(f{k}))); end
% DER
TYPE = containers.Map({'SG', 'IBR-GFL', 'IBR-GFM', 'GFL', 'GFM'}, {'SG', 'GFL', 'GFM', 'GFL', 'GFM'});
RT = struct('I', [0.70 2.0; 0.45 0.16], 'II', [0.70 10.0; 0.45 0.16], 'III', [0.88 21.0; 0.50 2.0]);
units = aslist(getf(getf(A, 'der', struct()), 'units', []));
ders = struct('id', {}, 'bus', {}, 'type', {}, 'kva', {});
for k = 1:numel(units)
    u = units{k};
    d = struct('id', char(getf(u, 'id', sprintf('DER%d', k))), 'bus', char(u.bus), 'type', TYPE(char(u.type)), 'kva', getf(u, 'kva', 0));
    d.xfmr = char(getf(u, 'xfmr', 'YgD'));
    d.p_pu = getf(u, 'p_pu', 1.0); d.q_pu = getf(u, 'q_pu', 0.0);
    d.frt_q = ~strcmp(getf(u, 'frt', 'Q'), 'P');
    d.neg_seq = logical(getf(u, 'neg_seq', false)); d.mc = logical(getf(u, 'momentary_cessation', false));
    d.trip_at = getf(u, 'trip_at', -1); if isempty(d.trip_at), d.trip_at = -1; end
    d.connect_at = getf(u, 'connect_at', -1); if isempty(d.connect_at), d.connect_at = -1; end
    if isfield(u, 'imax') && ~isempty(u.imax), d.imax = u.imax; end
    if isfield(u, 'irradiance') && ~isempty(u.irradiance), d.irr = reshape(u.irradiance, [], 2); end
    r = RT.(char(getf(u, 'rt_cat', 'III'))); d.uv1 = r(1, :); d.uv2 = r(2, :);
    d.t_anti_island = getf(u, 't_anti_island', 2.0);
    fn = fieldnames(d);
    for q = 1:numel(fn), ders(k).(fn{q}) = d.(fn{q}); end
end
rel0 = getf(A, 'relays', struct()); dyn = getf(rel0, 'dynamic', struct());
if isfield(dyn, 'event') && ~isempty(ders)          % condition change of the adaptability test
    for k = 1:numel(ders)
        if strcmp(dyn.event, 'DER_IN'), ders(k).connect_at = dyn.t; else, ders(k).trip_at = dyn.t; end
    end
end
sc.ders = ders;
% faults (DP-2 names; the SimRELAY 1 names are translated)
FT = containers.Map({'SLG', 'LG', 'LL', 'DLG', 'LLG', '3PH', 'LLLG', 'LLL'}, {'LG', 'LG', 'LL', 'LLG', 'LLG', 'LLLG', 'LLLG', 'LLL'});
fl = aslist(getf(A, 'faults', []));
faults = struct('bus', {}, 'type', {}, 'phases', {}, 'rf', {}, 't_on', {}, 't_off', {});
for k = 1:numel(fl)
    x = fl{k};
    if ~isfield(x, 'bus') || isempty(x.bus)
        notes{end + 1} = 'Faults along a line are not available in SimRELAY 2 yet; that fault was left out.'; %#ok<AGROW>
        continue
    end
    ty = FT(char(x.type)); ph = lower(char(getf(x, 'phases', 'a')));
    if any(strcmp(ty, {'LLLG', 'LLL'})), ph = 'abc'; end
    if strcmp(ty, 'LL') && numel(ph) < 2, ph = 'ab'; end
    if strcmp(ty, 'LLG') && numel(ph) < 2, ph = 'ab'; end
    toff = getf(x, 't_off', inf); if isempty(toff), toff = inf; end
    faults(end + 1) = struct('bus', char(x.bus), 'type', ty, 'phases', ph, 'rf', getf(x, 'rf', 0), ...
        't_on', getf(x, 't_on', 0.1), 't_off', toff); %#ok<AGROW>
end
sc.faults = faults;
% scheduled breaker operations
ev = aslist(getf(A, 'events', []));
events = struct('t', {}, 'type', {}, 'ied', {});
for k = 1:numel(ev)
    if any(strcmp(ev{k}.type, {'CB_OPEN', 'CB_CLOSE'}))
        events(end + 1) = struct('t', ev{k}.t, 'type', ev{k}.type, 'ied', ev{k}.id); %#ok<AGROW>
    end
end
sc.events = events;
% devices under test: environment test probe, pickup twice the pre-fault load current
rel = getf(A, 'relays', struct());
def = char(getf(rel, 'default', 'PROBE')); cls = getf(rel, 'classes', struct());
base = sr2_scenario('load_level', lvl, 'ders', struct('id', {}, 'bus', {}, 'type', {}, 'kva', {}));
cfg0 = sr2_netlist(net, base);
[~, Im0] = sr2_nodal(cfg0);
DELAY = struct('A1', 0.5, 'B1', 0.5, 'A2', 0.3, 'A3', 0.1, 'L1', 0.1);
duts = struct('id', {}, 'fcn', {}, 'ied', {}, 'params', {});
S = []; pc = [];
for j = 1:numel(net.ieds)
    id = net.ieds(j).id;
    c = def; if isfield(cls, id), c = char(cls.(id)); end
    switch c
        case 'PROBE'
            ch = cfg0.ieds{j}.meas;
            pick = max(2 * max(abs(Im0(ch(ch > 0)))), 10);
            duts(end + 1) = struct('id', ['PROBE-' id], 'fcn', 'sr2_dut_probe', 'ied', id, ...
                'params', struct('pickup', round(pick, 1), 'delay', DELAY.(id))); %#ok<AGROW>
        case 'OCR'                                  % overcurrent relay with the settings of the scheme
            if isempty(S), [S, pc, notes, sc] = ocr_settings(rel, sc, net, notes); end
            k = find(strcmp({S.id}, id), 1);
            duts(end + 1) = struct('id', ['OCR-' id], 'fcn', 'sr2_dut_ocr', 'ied', id, 'params', rmfield(S(k), 'id')); %#ok<AGROW>
    end
end
sc.duts = duts;
sc.poc_case = pc;
end

function [S, c, notes, sc] = ocr_settings(rel, sc, net, notes)
% Settings of the OCR relays for the scheme of the scenario (poc_scheme, the same code as poc_run).
% A PoC case (relays.case) is taken from poc/cases.json; otherwise the case is read from the scenario.
% relays.dynamic (event DER_IN or DER_OUT at t) makes it an adaptability test: the scheme gets the
% settings of the state before and after the change as setting groups 1 and 2. DS-1, LUT-1 and LUT-2
% switch through the central unit P (sc.adapt) after the computation time of the scheme for the
% new state, measured here with the same code; DS-2 keeps measuring its load (relearn); BASE stays
% frozen. On Tier III every adaptive scheme also sends transfer trip to its DERs.
persistent SB CS
root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
if isempty(SB), L = load(fullfile(root, 'poc', 'sr2', 'settings_base.mat')); SB = L.S; end
if isempty(CS), J = jsondecode(fileread(fullfile(root, 'poc', 'cases.json'))); CS = J.cases; if iscell(CS), CS = [CS{:}]; end, end
scheme = char(getf(rel, 'scheme', 'BASE'));
cid = char(getf(rel, 'case', ''));
c = [];
if ~isempty(cid), c = CS(strcmp({CS.poc_id}, cid)); end
own = isempty(c);
if own                                          % case of a custom scenario: first fault, DER fleet
    c = struct('poc_id', 'custom', 'fleet', 'none', 'pen', 0, 'load', 'puncak_malam', 'rf', 0, 'bus', '834', 'ftype', 'SLG');
    if ischar(sc.load_level), c.load = sc.load_level; end
    if ~isempty(sc.faults)
        c.bus = sc.faults(1).bus; c.rf = sc.faults(1).rf;
        if any(strcmp(sc.faults(1).type, {'LLL', 'LLLG'})), c.ftype = '3PH'; end
    end
    D = sc.ders;
    if numel(D) == 1
        t = 'SG'; if strcmp(D(1).type, 'GFL'), t = 'IBR-GFL'; end
        c.fleet = [t '@' D(1).bus]; c.pen = round(100 * D(1).kva / 1769);
    elseif numel(D) == 2 && isfield(sc, 't_island') && ~isempty(sc.t_island) && sc.t_island == 0
        c.fleet = ['ISL@' D(2).bus]; c.pen = round(100 * (D(1).kva + D(2).kva) / 1769);
    end
end
dyn = getf(rel, 'dynamic', struct());
try
    if isfield(dyn, 'event') && any(strcmp(scheme, {'DS-1', 'LUT-1', 'LUT-2'}))
        cb = c; ca = c; z = c; z.pen = 0; z.fleet = 'none';
        if strcmp(dyn.event, 'DER_IN'), cb = z; else, ca = z; end
        poc_scheme(scheme, ca, net, SB);                           % warm start of the tables
        S1 = poc_scheme(scheme, cb, net, SB);
        t0 = tic; S2 = poc_scheme(scheme, ca, net, SB); tc = toc(t0);
        tc = max(tc, 0.01);                                         % one application cycle of P at least
        G1 = gset(S1, 'SG1'); G2 = gset(S2, 'SG2');
        S = S1;
        for j = 1:numel(S)
            S(j).group = 'SG1';
            S(j).groups = [G1(j), G2(j)];
            S(j).note = [S1(j).note(:).', {sprintf('Setting group SG2 (%s) held for the state after the change', S2(j).group)}];
        end
        on = double(~strcmp(dyn.event, 'DER_IN'));
        ids = arrayfun(@(d) [d.id '.ST'], sc.ders, 'UniformOutput', false);
        sc.adapt = struct('scheme', scheme, 'sigs', {ids}, 'states', [on * ones(1, numel(ids)); (1 - on) * ones(1, numel(ids))], ...
            't_comp', [tc tc], 'g0', 1, 'label', {{'SG1', 'SG2'}});
        notes{end + 1} = sprintf('%s computes the settings of the new state in %.3f s (measured on this computer).', scheme, tc);
    elseif own && strcmp(scheme, 'DS-1')
        [S, ~, ~] = poc_scheme(scheme, c, net, SB, sc);
    else
        [S, ~, ~] = poc_scheme(scheme, c, net, SB);
    end
    if strcmp(scheme, 'DS-2') && isfield(dyn, 'event')
        for j = 1:numel(S), S(j).relearn = 1.0; S(j).note = {'Local adaptation: load measured until 0.1 s and again every 1 s, 50 elements blocked by the downstream relay'}; end
    end
    if strcmp(upper(char(sc.comm.tier)), 'III') && ~strcmp(scheme, 'BASE')
        for j = 1:numel(S), S(j).tt = true; end                   % transfer trip on Tier III for every adaptive scheme
    end
catch ME
    notes{end + 1} = sprintf('Scheme %s is not available for this scenario (%s); BASE settings were used.', scheme, ME.message);
    [S, ~, ~] = poc_scheme('BASE', c, net, SB);
end
end

function G = gset(S, name)
% one setting group per relay: the settings the relay core reads when the group is activated
G = struct('p51', {}, 'tms_p', {}, 'p50', {}, 'n51', {}, 'tms_n', {}, 'n50', {}, 'group', {});
for j = 1:numel(S)
    G(j) = struct('p51', S(j).p51, 'tms_p', S(j).tms_p, 'p50', S(j).p50, 'n51', S(j).n51, 'tms_n', S(j).tms_n, ...
        'n50', S(j).n50, 'group', name);
end
end

% ======================================================================== result in the app format
function P = pack(R, A, runid, notes)
cfg = R.cfg; net = R.net; dt = cfg.dt;
k0 = find(R.t >= -1e-9, 1);
ks = k0:round(0.01 / dt):numel(R.t);
t = R.t(ks); nk = numel(ks);
nb = numel(net.buses); nbr = numel(net.branches);
vb = [net.buses.vbase];
Vb = zeros(nk, nb, 3);
for i = 1:nb
    for p = 1:3
        n = cfg.bus_nodes(i, p);
        if n > 0, Vb(:, i, p) = R.V(ks, n); else, Vb(:, i, p) = NaN; end
    end
end
Vpu = abs(Vb) ./ reshape(vb, 1, nb, 1);
Vang = angle(Vb) * 180 / pi;
Ib = zeros(nk, nbr, 3); Pbr = zeros(nk, nbr, 2);
for bi = 1:nbr
    for p = 1:3
        ch = cfg.br_meas(bi, p);
        if ch > 0, Ib(:, bi, p) = R.I(ks, ch); end
    end
    fi = find(strcmp(cfg.bus_ids, net.branches(bi).from));
    S = sum(squeeze(Vb(:, fi, :)) .* conj(squeeze(Ib(:, bi, :))), 2, 'omitnan');
    Pbr(:, bi, 1) = real(S) / 1e3; Pbr(:, bi, 2) = imag(S) / 1e3;
end
energized = max(Vpu, [], 3) > 0.05;
cls = repmat({'NONE'}, 1, numel(cfg.ieds));
for u = 1:numel(cfg.duts)
    j = find(cellfun(@(d) strcmp(d.id, cfg.duts(u).ied), cfg.ieds), 1);
    if strcmp(cfg.duts(u).fcn, 'sr2_dut_ocr'), cls{j} = 'OCR'; else, cls{j} = 'PROBE'; end
end
ied = struct('id', {}, 'cls', {}, 'fallback', {}, 'I', {}, 'I0x3', {}, 'Vpu', {}, 'cb', {}, 'prog', {}, 'dut', {}, 'settings', {});
for j = 1:numel(cfg.ieds)
    d = cfg.ieds{j};
    I = zeros(nk, 3); V = zeros(nk, 3);
    for p = 1:3, if d.meas(p) > 0, I(:, p) = R.I(ks, d.meas(p)); end, V(:, p) = R.V(ks, d.vnodes(p)); end
    u = find(arrayfun(@(x) strcmp(x.ied, d.id), cfg.duts), 1);
    prog = nan(nk, 2); dut = NaN; sets = {};
    if ~isempty(u)
        prog = [R.prog(ks, u), nan(nk, 1)];
        dut = struct('id', cfg.duts(u).id, 'fcn', cfg.duts(u).fcn, 'params', cfg.duts(u).params);
        sets = settings_timeline(R.dut{u});
    end
    ied(j) = struct('id', d.id, 'cls', cls{j}, 'fallback', NaN, 'I', round(abs(I), 1), 'I0x3', round(abs(sum(I, 2)), 1), ...
        'Vpu', round(abs(V) / d.vbase, 4), 'cb', logical(R.cb(ks, j)), 'prog', round(prog, 3), 'dut', dut, 'settings', {sets});
end
TN = struct('SG', 'SG', 'GFL', 'IBR-GFL', 'GFM', 'IBR-GFM');
der = struct('id', {}, 'bus', {}, 'type', {}, 'kva', {}, 'xfmr', {}, 'cfg', {}, 'P', {}, 'Q', {}, 'I', {}, 'on', {}, 'irr', {});
for j = 1:numel(cfg.ders)
    d = cfg.ders{j};
    Iout = -R.I(ks, d.meas); Vd = R.V(ks, d.vnodes);
    S = sum(Vd .* conj(Iout), 2);
    irr = NaN;
    if d.code ~= 1
        ir = reshape(d.irr, [], 2);
        if size(ir, 1) == 1, irr = repmat(ir(1, 2), nk, 1); else, irr = interp1(ir(:, 1), ir(:, 2), t, 'linear', ir(end, 2)); end
    end
    der(j) = struct('id', d.id, 'bus', d.bus, 'type', TN.(d.type), 'kva', round(d.S / 1e3, 1), 'xfmr', d.xfmr, ...
        'cfg', struct('kva', d.kva, 'xfmr', d.xfmr), 'P', round(real(S) / 1e3, 1), 'Q', round(imag(S) / 1e3, 1), ...
        'I', round(abs(Iout), 1), 'on', logical(R.der_on(ks, j)), 'irr', round(irr, 0));
end
faults = struct('id', {}, 'node', {}, 'type', {}, 'phases', {}, 'rf', {}, 't_on', {}, 't_off', {}, 'bus', {}, 'line', {}, 'frac', {}, 'I', {});
V1N = containers.Map({'LG', 'LL', 'LLG', 'LLLG', 'LLL'}, {'SLG', 'LL', 'DLG', '3PH', '3PH'});
for f = 1:numel(cfg.faults)
    x = cfg.faults{f}; If = zeros(nk, 3);
    for q = 1:numel(x.mch), If(:, x.mph(q)) = R.I(ks, x.mch(q)); end
    toff = x.t_off; if isinf(toff), toff = NaN; end
    faults(f) = struct('id', x.id, 'node', x.bus, 'type', V1N(x.type), 'phases', x.phases, 'rf', x.rf, 't_on', x.t_on, ...
        't_off', toff, 'bus', x.bus, 'line', NaN, 'frac', NaN, 'I', round(abs(If), 1));
end
% events
es = struct('t', {}, 'src', {}, 'type', {}, 'id', {}, 'text', {});
er = R.rev;
for e = R.events
    switch e.kind
        case 'FAULT_ON', es(end + 1) = sev(e.t, 'FAULT_ON', fault_id(e.text), e.text); %#ok<AGROW>
        case 'FAULT_OUT', es(end + 1) = sev(e.t, 'FAULT_CLEARED', fault_id(e.text), e.text); %#ok<AGROW>
        case 'CB_OPEN'
            es(end + 1) = sev(e.t, 'CB_OPEN', e.ied, sprintf('%s contacts separated, current interrupted', e.ied)); %#ok<AGROW>
            er(end + 1) = rev(e.t, e.ied, '52B', 'cb', sprintf('%s 52b: CB OPEN', e.ied)); %#ok<AGROW>
        case 'CB_CLOSE', es(end + 1) = sev(e.t, 'CB_CLOSE', e.ied, sprintf('Manual operation: %s CLOSE', e.ied)); %#ok<AGROW>
        case 'ISLAND', es(end + 1) = sev(e.t, 'ISLAND', 'SUB', e.text); %#ok<AGROW>
        case 'DER_TRIP', es(end + 1) = sev(e.t, 'DER_TRIP', e.ied, e.text); %#ok<AGROW>
        case 'DER_CONNECT', es(end + 1) = sev(e.t, 'DER_CONNECT', e.ied, e.text); %#ok<AGROW>
        case {'ADAPT_DETECT', 'ADAPT_SEND'}, es(end + 1) = sev(e.t, e.kind, 'P', e.text); %#ok<AGROW>
        case 'TRIP_RX', er(end + 1) = rev(e.t, e.ied, 'GOOSE', 'info', sprintf('%s CB interface: %s', e.ied, e.text)); %#ok<AGROW>
        case 'GOOSE_LOST', er(end + 1) = rev(e.t, e.ied, 'ALARM', 'info', sprintf('%s %s', e.ied, e.text)); %#ok<AGROW>
        case 'GOOSE_OK', er(end + 1) = rev(e.t, e.ied, 'ALARM', 'info', sprintf('%s %s', e.ied, e.text)); %#ok<AGROW>
    end
end
for k = 1:numel(es), es(k).t = round(es(k).t, 4); end
for k = 1:numel(er), er(k).t = round(er(k).t, 4); end
[~, o] = sort([es.t]); es = es(o);
[~, o] = sort([er.t]); er = er(o);
rout = R.rout;
for k = 1:numel(rout), rout(k).t = round(rout(k).t, 4); end
P = struct();
P.id = runid; P.scenario = A; P.dt = dt; P.T = round(t(end), 4); P.f0 = cfg.f0; P.wall = round(R.wall, 2);
P.engine = 'matlab'; P.engine_label = 'MATLAB Simulink, Simscape Electrical phasor model, SimRELAY 2 environment';
P.t = round(t, 4); P.buses = cfg.bus_ids; P.branches = {net.branches.id};
P.Vpu = round(Vpu, 4); P.Vang = round(Vang, 1); P.Ibr = round(abs(Ib), 1); P.Pbr = round(Pbr, 1);
P.energized = energized; P.freq = repmat(cfg.f0, nk, 1); P.sub = logical(R.sub(ks));
P.ied = num2cell(ied); P.der = num2cell(der); P.faults = num2cell(faults);
P.events_sim = num2cell(es); P.events_relay = num2cell(er); P.events_scada = {};
P.relay_out = num2cell(rout); P.notes = notes;
P.adapt = [];
if isfield(R, 'adapt') && ~isempty(R.adapt)          % adaptation unit P: detection and command times
    P.adapt = struct('scheme', cfg.adapt.scheme, 't_comp', cfg.adapt.t_comp(2), 'log', {num2cell(R.adapt.log)});
end
P.goose = num2cell(R.goose); P.links = num2cell(R.links);
P.comm = comm_export(R);
P.hunter = ground_truth(net, cfg);
if any(strcmp({cfg.duts.fcn}, 'sr2_dut_ocr'))       % Fault Hunter of the PoC (poc_hunter), anchor: BASE run without DER
    anchor = [];
    if isfield(R.sc, 'poc_case') && ~isempty(R.sc.poc_case), anchor = poc_run('anchor', R.sc.poc_case); end
    H = poc_hunter(R, anchor);
    P.hunter.codes = H.codes; P.hunter.sub = H.sub; P.hunter.info = H.info; P.hunter.findings = H.findings; P.hunter.confusion = H.confusion;
    P.hunter.dependability = H.dependability; P.hunter.security = H.security;
    P.hunter.note = 'Fault Hunter of the PoC (poc_hunter): F-1A, F-1B, F-1C, F-2, F-3, F-6, NT; F-2D information only';
end
P.topology = sr2_topology(net, R.sc);
end

% Communication network of the run for the app: the model (links, datasets, signals) and what the
% protocol handlers did (per link: messages sent, lost, delivered; per dataset: every delivery at
% its destination with the source time of each signal). The app draws the network, the device
% black boxes and the SCADA viewpoints from this field.
function C = comm_export(R)
K = R.comm; CM = R.cfg.cm; c = R.cfg.comm;
L = CM.links;
for k = 1:numel(L), L(k).sent = 0; L(k).lost = 0; L(k).delivered = 0; end
F = struct('ds', {}, 'src', {}, 'dst', {}, 'nodes', {}, 'hops', {}, 'sigs', {}, 'lat', {}, 'cont', {}, 'rx_t', {}, 'rx_ts', {}, 'rx_q', {});
done = false(1, numel(CM.flows));
for q = 1:numel(K.flows)
    G = K.flows(q); fl = CM.flows(G.f); done(G.f) = true;
    for h = 1:numel(G.hop)
        k = fl.hops(h); H = G.hop{h}.L;
        L(k).sent = L(k).sent + H.sent; L(k).lost = L(k).lost + H.lost; L(k).delivered = L(k).delivered + H.delivered;
    end
    F(end + 1) = struct('ds', fl.ds, 'src', fl.src, 'dst', fl.dst, 'nodes', {fl.nodes}, 'hops', fl.hops - 1, 'sigs', {fl.sigs}, ...
        'lat', round(G.lat, 6), 'cont', G.cont, 'rx_t', {num2cell(round(G.rx_t, 6))}, 'rx_ts', {num2cell(round(G.rx_ts, 6), 1)}, ...
        'rx_q', {num2cell(G.rx_q)}); %#ok<AGROW>
end
for f = find(~done)                     % Sampled Values: process bus of sr2_step (stage 1)
    fl = CM.flows(f);
    F(end + 1) = struct('ds', fl.ds, 'src', fl.src, 'dst', fl.dst, 'nodes', {fl.nodes}, 'hops', fl.hops - 1, 'sigs', {fl.sigs}, ...
        'lat', sum([CM.links(fl.hops).lat]), 'cont', false, 'rx_t', {{}}, 'rx_ts', {{}}, 'rx_q', {{}}); %#ok<AGROW>
end
S = rmfield(CM.sigs, {'kind', 'ref'});
rx = struct('ied', {}, 'goose', {}, 'rgoose', {}, 'mms', {}, 'iec104', {}, 'oracle', {});
for u = 1:numel(R.cfg.duts)
    n = R.dut_rx(u, :);
    rx(end + 1) = struct('ied', R.cfg.duts(u).ied, 'goose', n(1), 'rgoose', n(2), 'mms', n(3), 'iec104', n(4), 'oracle', n(5)); %#ok<AGROW>
end
C = struct('tier', CM.tier, 'links', {num2cell(L)}, 'flows', {num2cell(F)}, 'sigs', {num2cell(S)}, 'dut_rx', {num2cell(rx)}, ...
    'par', struct('mms_intg', c.mms_intg, 'iec104_tcyc', c.iec104_tcyc, 'dlms_push', c.dlms_push, 'hub_app', c.hub_app, ...
    'goose_tmin', c.goose_tmin, 'goose_tmax', c.goose_tmax, 'jitter_frac', c.jitter_frac, 'loss', c.loss));
end

function e = sev(t, type, id, text)
e = struct('t', t, 'src', 'SIM', 'type', type, 'id', id, 'text', text);
end
function e = rev(t, id, type, kind, text)
e = struct('t', t, 'src', 'IED', 'id', id, 'type', type, 'kind', kind, 'text', text);
end
function id = fault_id(text)
m = regexp(text, 'F\d+', 'match', 'once'); if isempty(m), m = 'F1'; end
id = m;
end

function H = ground_truth(net, cfg)
% Radial ground truth: the protection points on the path from bus 800 to the fault, nearest first.
par = containers.Map();
for b = net.branches, par(b.to) = b.from; end
H = struct('faults', {{}}, 'findings', {{}}, 'counts', struct(), 'confusion', struct(), 'per_ied', struct(), ...
    'dependability', [], 'security', [], 'codes', struct(), 'note', 'Ground truth only; the oracle (Fault Hunter) follows in the next stage');
for f = 1:numel(cfg.faults)
    x = cfg.faults{f}; b = x.bus; up = {};
    while isKey(par, b)
        p = par(b);
        j = find(strcmp({net.ieds.from}, p) & strcmp({net.ieds.to}, b), 1);
        if ~isempty(j), up{end + 1} = net.ieds(j).id; end %#ok<AGROW>
        b = p;
    end
    pri = ''; bak = '';
    if numel(up) >= 1, pri = up{1}; end
    if numel(up) >= 2, bak = up{2}; end
    H.faults{end + 1} = struct('fault', sprintf('%s %s', x.id, x.type), 'node', x.bus, 'primary', pri, 'backup', bak, 'upstream', {up});
end
end

function write_waves(R, outdir)
cfg = R.cfg; net = R.net;
k0 = find(R.t >= -1e-9, 1); ks = k0:numel(R.t);
w.t = R.t(ks); w.V = R.V(ks, :); w.dt = cfg.dt; w.f0 = cfg.f0;
nbr = numel(net.branches);
w.Ib = zeros(numel(ks), 3 * nbr);
for bi = 1:nbr
    for p = 1:3
        ch = cfg.br_meas(bi, p); if ch > 0, w.Ib(:, 3 * (bi - 1) + p) = R.I(ks, ch); end
    end
end
nD = numel(cfg.ders); nF = numel(cfg.faults); nI = numel(cfg.ieds);
w.Ider = zeros(numel(ks), max(nD, 1), 3); w.Ifault = zeros(numel(ks), max(nF, 1), 3); w.relay_Vmeas = zeros(numel(ks), nI, 3);
for j = 1:nD, w.Ider(:, j, :) = reshape(-R.I(ks, cfg.ders{j}.meas), [], 1, 3); end
for f = 1:nF
    x = cfg.faults{f};
    for q = 1:numel(x.mch), w.Ifault(:, f, x.mph(q)) = R.I(ks, x.mch(q)); end
end
for j = 1:nI, w.relay_Vmeas(:, j, :) = reshape(R.V(ks, cfg.ieds{j}.vnodes), [], 1, 3); end
w.freq_t = repmat(cfg.f0, numel(ks), 1);
w.bus_sel = cfg.bus_nodes - 1; w.bus_sel(cfg.bus_nodes == 0) = -1;
save(fullfile(outdir, 'wave.mat'), '-struct', 'w', '-v7');
m.dt = cfg.dt; m.f0 = cfg.f0; m.tau_dc = [0.01];
m.bus_ids = cfg.bus_ids; m.br_ids = {net.branches.id};
m.ied_ids = cellfun(@(d) d.id, cfg.ieds, 'UniformOutput', false);
m.ied_br = cellfun(@(d) d.branch - 1, cfg.ieds);
m.der_ids = cellfun(@(d) d.id, cfg.ders, 'UniformOutput', false);
fid = fopen(fullfile(outdir, 'wave.json'), 'w'); fwrite(fid, jsonencode(m), 'char'); fclose(fid);
end

function L = settings_timeline(ds)
% settings of a device under test over the run (its set_log), with the keys of the app's
% relay characteristic: 51P_pu, 51P_tms, 50P_pu, 51N_pu, 51N_tms, 50N_pu, curve, group
L = {};
if ~isstruct(ds) || ~isfield(ds, 'set_log'), return; end
for q = 1:numel(ds.set_log)
    s = ds.set_log(q);
    m = containers.Map();
    m('t') = round(max(s.t, 0), 4); m('group') = s.group; m('curve') = 'IEC_SI';
    m('51P_pu') = s.p51; m('51P_tms') = s.tms_p; m('50P_pu') = s.p50;
    m('51N_pu') = s.n51; m('51N_tms') = s.tms_n; m('50N_pu') = s.n50;
    L{end + 1} = m; %#ok<AGROW>
end
end

% ======================================================================== helpers
function v = getf(s, f, d)
if isstruct(s) && isfield(s, f) && ~isempty(s.(f)), v = s.(f); else, v = d; end
end
function c = aslist(x)
if isempty(x), c = {}; elseif iscell(x), c = x; elseif isstruct(x), c = num2cell(x); else, c = {x}; end
end
