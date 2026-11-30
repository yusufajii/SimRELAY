function R = sr2_run(sc, net, mdl)
%SR2_RUN Simulate one SimRELAY 2 scenario on the Simscape phasor model.
%   R = sr2_run(sc) builds the network (sr2_network with retuned taps), the netlist of the
%   scenario SC (sr2_scenario), builds or reuses the Simulink model and simulates it. R holds
%   the configuration, the measured phasors, the step log, the event list, the GOOSE messages,
%   the logged SV streams, the link counters and the final state of every device under test.
%   R = sr2_run(sc, net) reuses an already built network.
if nargin < 2 || isempty(net), net = sr2_tune_taps(sr2_network()); end
if nargin < 3, mdl = 'sr2_model'; end
global SR2 %#ok<GVMIS>
cfg = sr2_netlist(net, sc);
SR2 = cfg; sr2_step([], 'reset');
t0 = tic;
if ~bdIsLoaded(mdl) || ~strcmp(get_param(mdl, 'Tag'), cfg.structure_key)
    sr2_build(cfg, mdl);
    set_param(mdl, 'Tag', cfg.structure_key);
else
    sr2_update(cfg, mdl);
end
tb = toc(t0);
so = sim(mdl, 'ReturnWorkspaceOutputs', 'on');
st = sr2_step([], 'state');
n = st.log.n;
R.cfg = cfg; R.net = net; R.sc = sc;
R.t = st.log.t(1:n);
R.V = (so.simV(1:n, :)) / sqrt(2);          % RMS phasors, one row per step
R.I = (so.simI(1:n, :)) / sqrt(2);
R.cb = st.log.cb(1:n, :); R.fault = st.log.fault(1:n, :); R.der_on = st.log.der_on(1:n, :);
R.dut_trip = st.log.trip(1:n, :);
R.events = st.ev; R.goose = st.goose; R.sv = st.sv; R.dut = st.dut;
R.sub = st.log.sub(1:n); R.prog = st.log.prog(1:n, :); R.rout = st.rout; R.rev = st.rev;
R.adapt = [];
if isfield(st, 'ad'), R.adapt = st.ad; end   % adaptation unit P: detections and setting group commands
R.comm = st.comm;                           % communication network of the tier: handlers, deliveries, counters
R.dut_rx = st.dut_rx;                       % tier messages delivered to each device under test, per protocol
R.links = struct('id', {}, 'kind', {}, 'sent', {}, 'lost', {}, 'delivered', {});
for u = 1:numel(st.svl)
    for q = 1:numel(st.svl{u}), L = st.svl{u}{q}; R.links(end + 1) = struct('id', L.id, 'kind', L.kind, 'sent', L.sent, 'lost', L.lost, 'delivered', L.delivered); end
    for q = 1:numel(st.gl{u}), L = st.gl{u}{q}; R.links(end + 1) = struct('id', L.id, 'kind', L.kind, 'sent', L.sent, 'lost', L.lost, 'delivered', L.delivered); end
end
R.wall = toc(t0); R.t_build = tb;
end
