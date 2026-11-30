function st = sr2_state0(cfg)
%SR2_STATE0 Initial state of the SimRELAY 2 step function (plant, merging units, links, DUT, log).
a = exp(2i*pi/3);
st.A = [1 1 1; 1 a^2 a; 1 a a^2]; st.Ainv = inv(st.A); st.POS = [1; a^2; a];
st.k = 0;
nsteps = round((cfg.T + cfg.t_init) / cfg.dt) + 3;
nI = numel(cfg.ieds); nD = numel(cfg.ders); nF = numel(cfg.faults);

% ---------------------------------------------------------------- plant
st.cb = zeros(1, nI); for j = 1:nI, st.cb(j) = cfg.ieds{j}.cb_init; end
st.sub = cfg.sub.closed0; st.ev_i = 1;
st.fault_on = false(1, nF); st.fault_clear = inf(1, nF);
st.topo_key = -1; st.grid = []; st.comp = [];
st.der = struct([]);
for j = 1:nD
    d = cfg.ders{j};
    s = struct('online', logical(d.online), 'E1', d.vbase, 'I1', 0, 'I2', 0, 'limited', false, 'Ilim', zeros(3, 1), ...
        'joined', false, 'tf0', NaN, 'uv1', 0, 'uv2', 0, 'isl', 0, 'ceased', false, 'reason', 0, 'vtrip', NaN, ...
        'Eeff', d.vbase * st.POS, 'Iinj', zeros(3, 1), 'Vprev', d.vbase * st.POS);
    if isempty(st.der), st.der = s; else, st.der(j) = s; end
end
st.freq = cfg.f0; st.Pm = NaN;

% ---------------------------------------------------------------- merging units (one per IED point)
rs = RandStream('mt19937ar', 'Seed', cfg.mu.seed);
for j = 1:nI
    st.mu(j) = struct('svID', ['MU-' cfg.ieds{j}.id], 'smpCnt', 0, 'Iprev', [], 'Vprev', [], 'rs', rs); %#ok<AGROW>
end

% ---------------------------------------------------------------- devices under test, links, breaker interfaces
nU = numel(cfg.duts);
ied_ids = cellfun(@(x) x.id, cfg.ieds, 'UniformOutput', false);
st.dut = cell(1, nU); st.pub = cell(1, nU); st.svl = cell(1, nU); st.gl = cell(1, nU);
st.dut_mu = cell(1, nU); st.dut_tg = cell(1, nU);
info = struct('f0', cfg.f0, 'spc', cfg.mu.spc, 'lsb_i', cfg.mu.lsb_i, 'lsb_v', cfg.mu.lsb_v);
seed = cfg.comm.seed;
refs = cell(1, nI);
for u = 1:nU
    D = cfg.duts(u);
    fcn = str2func(D.fcn);
    st.dut{u} = fcn('init', D.params, info);
    st.dut_mu{u} = find(ismember(ied_ids, cellstr(D.ied)));
    tg = D.ied; if isfield(D.params, 'targets'), tg = D.params.targets; end
    st.dut_tg{u} = find(ismember(ied_ids, cellstr(tg)));
    ref = sprintf('%s/LLN0$GO$Trip', D.id);
    st.pub{u} = sr2_goose_pub([], 'new', ref, struct('trip', false), cfg.comm.goose_tmin, cfg.comm.goose_tmax);
    for m = st.dut_mu{u}
        seed = seed + 1;
        st.svl{u}{end + 1} = sr2_link([], 'new', sprintf('SV %s to %s', st.mu(m).svID, D.id), 'sv', cfg.comm.sv, seed);
    end
    for q = st.dut_tg{u}
        seed = seed + 1;
        st.gl{u}{end + 1} = sr2_link([], 'new', sprintf('GOOSE %s to CB-%s', D.id, ied_ids{q}), 'goose', cfg.comm.goose, seed);
        refs{q}{end + 1} = ref;
    end
end
for j = 1:nI
    st.cbif(j) = sr2_cb_if([], 'new', ied_ids{j}, refs{j}, cfg.t_cb); %#ok<AGROW>
end
for o = 1:numel(cfg.comm.outages)
    ou = cfg.comm.outages(o);
    for u = 1:nU
        for q = 1:numel(st.svl{u}), if strcmp(st.svl{u}{q}.id, ou.link), st.svl{u}{q}.outages(end + 1, :) = [ou.t0 ou.t1]; end, end
        for q = 1:numel(st.gl{u}), if strcmp(st.gl{u}{q}.id, ou.link), st.gl{u}{q}.outages(end + 1, :) = [ou.t0 ou.t1]; end, end
    end
end

% ---------------------------------------------------------------- communication network of the tier
st.comm = sr2_comm_step([], 'new', cfg);
st.dut_tt = zeros(1, nD);                  % transfer trip commands published by the devices under test
st.dut_node = zeros(1, nU);                % node of each device under test in the communication model
st.dut_rx = zeros(nU, 5);                  % messages delivered to each device: goose, rgoose, mms, iec104, oracle
for u = 1:nU
    k = find(strcmp(st.comm.nodes, ied_ids{st.dut_mu{u}(1)}), 1);
    if ~isempty(k), st.dut_node(u) = k; end
end
% transfer trip received by the DER gateways (III-6): the DER interface breaker opens t_cb later
st.der_node = zeros(1, nD); st.der_tt_at = inf(1, nD);
for j = 1:nD
    k = find(strcmp(st.comm.nodes, ['D-' cfg.ders{j}.id]), 1);
    if ~isempty(k), st.der_node(j) = k; end
end

% ---------------------------------------------------------------- log
st.log.n = 0;
st.log.t = zeros(nsteps, 1); st.log.cb = zeros(nsteps, nI); st.log.sub = zeros(nsteps, 1);
st.log.der_on = zeros(nsteps, max(nD, 1)); st.log.fault = zeros(nsteps, max(nF, 1));
st.log.trip = zeros(nsteps, max(nU, 1));
st.log.prog = nan(nsteps, max(nU, 1));
st.dut_pick = false(1, nU); st.dut_trip = false(1, nU);
st.rout = struct('t', {}, 'id', {}, 'dut', {}, 'text', {});
st.rev = struct('t', {}, 'src', {}, 'id', {}, 'type', {}, 'kind', {}, 'text', {});
st.ev = struct('kind', {}, 't', {}, 'ied', {}, 'text', {});
st.goose = struct('gocbRef', {}, 'stNum', {}, 'sqNum', {}, 'trip', {}, 't_send', {}, 't_arr', {}, 'to', {});
st.sv = struct();
for m = 1:numel(cfg.log_sv)
    st.sv.(matlab.lang.makeValidName(cfg.log_sv{m})) = struct('t', zeros(1, 0), 'smpCnt', zeros(1, 0), ...
        'I', zeros(4, 0, 'int32'), 'V', zeros(4, 0, 'int32'));
end
end
