function out = sr2_validate(outdir)
%SR2_VALIDATE Validation of the SimRELAY 2 environment (stage 1) and the data files for the web app.
%   out = sr2_validate(outdir) runs every check below and writes outdir/validation.json and
%   outdir/network.json (read by the web app). Checks:
%     1. Line impedances: modified Carson from geometry against the published IEEE 34 matrices.
%     2. Load flow at peak load: Simscape phasor model against the independent nodal solution.
%     3. Fault levels: three-phase and line-to-ground currents at every bus (nodal), the
%        substation values against the hand calculation, and Simscape against nodal.
%     4. Sampled Values: the library DFT of the synthesised SV against the solver phasors.
%     5. GOOSE and breaker chain: timing, retransmission under message loss, supervision alarm.
%     6. DER: contribution of a synchronous generator and a grid-following inverter (YgD).
if nargin < 1, outdir = fullfile(sr2_setup(), 'sr2', 'out'); end
root = sr2_setup();
if ~exist(outdir, 'dir'), mkdir(outdir); end
wd = fullfile(tempdir, 'sr2_work'); if ~exist(wd, 'dir'), mkdir(wd); end
Simulink.fileGenControl('set', 'CacheFolder', wd, 'CodeGenFolder', wd, 'createDir', true);
T0 = tic;
src = sr2_ieee34_source();
net0 = sr2_network();
[net, taps] = sr2_tune_taps(net0);
out.meta = struct('generated', char(datetime('now', 'Format', 'yyyy-MM-dd HH:mm:ss')), 'matlab', version, ...
    'stage', 'SimRELAY 2 stage 1: simulation environment', 'commit', git_commit(root));

% ------------------------------------------------------------------ 1. Carson
c = {};
for id = {'300', '301', '302', '304'}
    Z = sr2_carson(src, id{1}, 60);
    P = src.published.(['c' id{1}]);
    if isscalar(P), Zc = Z(Z ~= 0); Zc = Zc(1); else, Zc = Z; end
    err = max(abs(Zc(:) - P(:)) ./ abs(P(:)));
    Z50 = sr2_carson(src, id{1}, 50, 'neutral', false, 'three_phase', true);
    [z1, z0] = seqz(Z50);
    c{end + 1} = struct('cfg', id{1}, 'published', cplx(P(1)), 'computed', cplx(Zc(1)), 'max_rel_err', err, ...
        'z1_50', cplx(z1), 'z0_50', cplx(z0)); %#ok<AGROW>
end
out.carson = [c{:}];

% ------------------------------------------------------------------ 2. load flow
sc = sr2_scenario('name', 'loadflow', 'T', 0.1);
R = sr2_run(sc, net);
[Vn, In] = sr2_nodal(R.cfg);
k = numel(R.t); N = R.cfg.N;
lf = struct('bus', {}, 'v_pu', {}, 'v_sim', {});
for bi = 1:numel(net.buses)
    nd = R.cfg.bus_nodes(bi, :); vb = net.buses(bi).vbase;
    lf(end + 1) = struct('bus', net.buses(bi).name, 'v_pu', round(abs(Vn(nd)).' / vb, 4), ...
        'v_sim', round(abs(R.V(k, nd)) / vb, 4)); %#ok<AGROW>
end
pq = @(V, I, j) sum(V(R.cfg.ieds{j}.vnodes) .* conj(I(R.cfg.ieds{j}.meas)));
Sa = pq(Vn, In, 1); Sb = pq(Vn, In, 5);
loadkw = sum(arrayfun(@(l) sum(l.P), net.loads(~startsWith({net.loads.bus}, 'B'))));
out.loadflow = struct('buses', lf, 'max_rel_dv', max(abs(R.V(k, :).' - Vn(1:N)) ./ abs(Vn(1:N))), ...
    'max_di', max(abs(R.I(k, :).' - In)), 'p_a1_kw', real(Sa) / 1e3, 'q_a1_kvar', imag(Sa) / 1e3, ...
    'p_b1_kw', real(Sb) / 1e3, 'load_a_kw', loadkw, 'loss_a_kw', real(Sa) / 1e3 - loadkw, 'taps', taps, ...
    'v_min', min([lf.v_pu]), 'v_max', max([lf.v_pu]), 'wall_s', R.wall);

% ------------------------------------------------------------------ 3. fault levels (nodal) and cross-check
fb = {'800','802','806','808','812','814','850','816','818','820','822','824','828','830','854','852', ...
      '832','858','834','844','848','860','836','840','838','888','890','B01','B03','B04','B05'};
fl = struct('bus', {}, 'i3_ka', {}, 'i1_a', {}, 'ill_a', {});
for q = 1:numel(fb)
    i3 = fault_current(net, fb{q}, 'LLL', 'abc'); i1 = fault_current(net, fb{q}, 'LG', 'a');
    i2 = fault_current(net, fb{q}, 'LL', 'bc');
    fl(end + 1) = struct('bus', fb{q}, 'i3_ka', i3 / 1e3, 'i1_a', i1, 'ill_a', i2); %#ok<AGROW>
end
s = net.substation;
out.faults = struct('table', fl, 'hand_i3_ka', s.isc3_ka, 'hand_i1_a', s.isc1_a, ...
    'note', 'Nodal values include the peak load and the busbar setpoint; the hand values use the nominal voltage and no load');

f840 = struct('bus', '840', 'type', 'LG', 'phases', 'a', 'rf', 0, 't_on', 0.1, 't_off', inf);
duts = struct('id', {'PROBE-A1', 'PROBE-A3'}, 'fcn', 'sr2_dut_probe', 'ied', {'A1', 'A3'}, ...
    'params', {struct('pickup', inf, 'delay', 0), struct('pickup', 60, 'delay', 0.02)});
sc1 = sr2_scenario('name', 'LG 840', 'T', 0.35, 'faults', f840, 'duts', duts, 'log_sv', {'MU-A3', 'MU-A1'});
R1 = sr2_run(sc1, net);
kf = find(R1.t >= 0.115, 1);                      % fault on, before the probe trips
[~, Ifn] = sr2_nodal(R1.cfg, struct('brk', brk_state(R1.cfg, true)));
mch = R1.cfg.faults{1}.mch;
out.faults.cross = struct('case', 'LG at 840, phase a, Rf 0', 'sim_a', abs(R1.I(kf, mch)), 'nodal_a', abs(Ifn(mch)), ...
    'rel_err', abs(abs(R1.I(kf, mch)) - abs(Ifn(mch))) / abs(Ifn(mch)));

% ------------------------------------------------------------------ 4. Sampled Values
sv = R1.sv.MU_A3; lsb = R1.cfg.mu.lsb_i;
dft = sr2_lib_dft_init(R1.cfg.mu.spc, 3);
mag = zeros(3, numel(sv.t)); ang = zeros(3, numel(sv.t));
for q = 1:numel(sv.t)
    [dft, re, im] = sr2_lib_dft(dft, double(sv.I(1:3, q)));
    X = (re + 1i * im) * dft.k * lsb; mag(:, q) = abs(X); ang(:, q) = angle(X);
end
j3 = cellfun(@(x) strcmp(x.id, 'A3'), R1.cfg.ieds);
ch = R1.cfg.ieds{j3}.meas;
ts = [0.05 0.095];                                % steady pre-fault window
e_m = []; e_a = [];
for q = find(sv.t >= ts(1) & sv.t <= ts(2))
    kk = find(R1.t >= sv.t(q) - 1e-9, 1);
    Iref = R1.I(kk, ch).';
    e_m(end + 1) = max(abs(mag(:, q) - abs(Iref)) ./ abs(Iref)); %#ok<AGROW>
    dref = angle(Iref(2:3) / Iref(1)); dsv = angle(exp(1i * (ang(2:3, q) - ang(1, q))));
    e_a(end + 1) = max(abs(angle(exp(1i * (dsv - dref))))) * 180 / pi; %#ok<AGROW>
end
w = sv.t >= 0.08 & sv.t <= 0.16;
out.sv = struct('mu', 'MU-A3', 'spc', R1.cfg.mu.spc, 'fs', R1.cfg.mu.spc * R1.cfg.f0, 'lsb_ma', lsb * 1e3, ...
    'max_mag_err', max(e_m), 'max_ang_err_deg', max(e_a), 'n_samples', numel(sv.t), ...
    'snippet', struct('t', round(sv.t(w), 6), 'ia', double(sv.I(1, w)) * lsb, 'ib', double(sv.I(2, w)) * lsb, ...
    'ic', double(sv.I(3, w)) * lsb, 'in', double(sv.I(4, w)) * lsb, 'smpCnt', sv.smpCnt(w)), ...
    'dft', struct('t', round(sv.t(w), 6), 'ia', mag(1, w), 'ib', mag(2, w), 'ic', mag(3, w)));
out.runs.lg840 = run_summary(R1);

% ------------------------------------------------------------------ 5. GOOSE and breaker chain
gd = struct('id', 'PROBE-A2', 'fcn', 'sr2_dut_probe', 'ied', 'A2', 'params', struct('pickup', inf, 'delay', 0, 't_trip', 0.1));
sc2 = sr2_scenario('name', 'GOOSE timing', 'T', 0.25, 'duts', gd);
R2 = sr2_run(sc2, net);
c2 = sr2_comm_defaults(); c2.goose.loss = 0.2; c2.seed = 11;
c2.outages = struct('link', 'GOOSE PROBE-A2 to CB-A2', 't0', {0.099, 0.15}, 't1', {0.105, 0.35});
sc3 = sr2_scenario('name', 'GOOSE loss', 'T', 0.25, 'duts', gd, 'comm', c2);
R3 = sr2_run(sc3, net);
out.goose = struct('nominal', chain(R2, 'A2'), 'lossy', chain(R3, 'A2'), ...
    'comm', sr2_comm_defaults(), 'lossy_comm', struct('loss', 0.2, 'outages', [0.099 0.105; 0.15 0.35]));
out.runs.goose = run_summary(R2); out.runs.goose_loss = run_summary(R3);

% ------------------------------------------------------------------ 6. DER contribution
ders = struct('id', {'SG1', 'PV1'}, 'bus', {'840', '848'}, 'type', {'SG', 'GFL'}, 'kva', {600, 600});
sc4 = sr2_scenario('name', 'LG 840 with DER', 'T', 0.35, 'faults', f840, 'ders', ders, 'duts', duts);
R4 = sr2_run(sc4, net);
kf4 = find(R4.t >= 0.115, 1);
a3 = R4.cfg.ieds{j3}.meas;
der_i = zeros(numel(R4.cfg.ders), 3);
for q = 1:numel(R4.cfg.ders), der_i(q, :) = abs(R4.I(kf4, R4.cfg.ders{q}.meas)); end
out.der = struct('case', 'LG at 840, SG 600 kVA at 840 and GFL 600 kVA at 848, YgD', ...
    'a3_without', abs(R1.I(kf, a3)), 'a3_with', abs(R4.I(kf4, a3)), ...
    'fault_without', abs(R1.I(kf, mch)), 'fault_with', abs(R4.I(kf4, R4.cfg.faults{1}.mch)), ...
    'der_ids', {{'SG1', 'PV1'}}, 'der_i', der_i);
out.runs.der = run_summary(R4);

out.log = struct('topic', net.log(:, 1), 'text', net.log(:, 2), 'basis', net.log(:, 3));
out.meta.wall_s = toc(T0);
write_json(fullfile(outdir, 'validation.json'), out);
write_json(fullfile(outdir, 'network.json'), sr2_export_network(net, R1.cfg));
end

% ======================================================================== helpers
function [z1, z0] = seqz(Z)
a = exp(2i * pi / 3); A = [1 1 1; 1 a^2 a; 1 a a^2];
S = A \ Z * A; z0 = S(1, 1); z1 = S(2, 2);
end
function v = cplx(z)
v = [real(z) imag(z)];
end
function b = brk_state(cfg, faults_on)
b = zeros(cfg.n_brk, 1);
for k = 1:numel(cfg.elements)
    e = cfg.elements{k}; if strcmp(e.type, 'brk'), b(e.ch) = e.init; end
end
if faults_on
    for f = 1:numel(cfg.faults), b(cfg.faults{f}.brk) = 1; end
end
end
function I = fault_current(net, bus, type, ph)
f = struct('bus', bus, 'type', type, 'phases', ph, 'rf', 0, 't_on', 0, 't_off', inf);
cfg = sr2_netlist(net, sr2_scenario('faults', f));
[~, Im] = sr2_nodal(cfg, struct('brk', brk_state(cfg, true)));
I = max(abs(Im(cfg.faults{1}.mch)));
end
function c = chain(R, ied)
ev = R.events;
pick = @(kind) ev(strcmp({ev.kind}, kind) & strcmp({ev.ied}, ied));
rx = pick('TRIP_RX'); op = pick('CB_OPEN'); lost = ev(strcmp({ev.kind}, 'GOOSE_LOST'));
d = R.dut{1};
c = struct('t_trip_set', d.t_trip, 't_rx', NaN, 't_open', NaN, 'n_msgs', numel(R.goose), ...
    'links', R.links, 'supervision_alarm', NaN, 'messages', R.goose, 'events', ev);
if ~isempty(rx), c.t_rx = rx(1).t; end
if ~isempty(op), c.t_open = op(1).t; end
if ~isempty(lost), c.supervision_alarm = lost(1).t; end
end
function s = run_summary(R)
s = struct('name', R.sc.name, 'wall_s', R.wall, 'build_s', R.t_build, 'events', R.events, 'links', R.links, ...
    'n_steps', numel(R.t), 'structure_key', R.cfg.structure_key);
end
function h = git_commit(root)
[st, h] = system(sprintf('git -C "%s" rev-parse --short HEAD', root));
if st ~= 0, h = 'unknown'; else, h = strtrim(h); end
end
function write_json(file, s)
fid = fopen(file, 'w', 'n', 'UTF-8');
fwrite(fid, jsonencode(s, 'PrettyPrint', true), 'char');
fclose(fid);
end
