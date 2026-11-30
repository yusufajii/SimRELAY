function cfg = sr2_netlist(net, sc)
%SR2_NETLIST Netlist and run configuration of one SimRELAY 2 scenario.
%   cfg = sr2_netlist(net, sc) turns the network NET (sr2_network) and the scenario SC
%   (sr2_scenario) into the generic netlist that sr2_build converts into a Simscape Electrical
%   phasor model, plus the configuration of the plant, the merging units, the communication
%   links and the devices under test used by sr2_step.
%
%   Node convention: 0 = ground, 1..N = bus node-phases (bus order of NET, phases a, b, c),
%   above N = internal nodes. Element types: rl, cap, mutual, xf, brk, imeas, vsrc, isrc
%   (same as SimRELAY 1, plus the optional return nodes a2 and b2 of xf).
PH = 'abc';
w = 2 * pi * net.f0;
R_MIN = 1e-4;
cfg.name = sc.name; cfg.f0 = net.f0; cfg.dt = sc.dt; cfg.T = sc.T; cfg.t_init = sc.t_init;
cfg.t_cb = sc.t_cb;

% ------------------------------------------------------------------ node numbering
nb = numel(net.buses);
bus_ids = {net.buses.name};
bidx = containers.Map(bus_ids, num2cell(1:nb));
bus_nodes = zeros(nb, 3); N = 0;
nodes = struct('bus', {}, 'ph', {}, 'vbase', {});
for i = 1:nb
    for k = 1:3
        if any(net.buses(i).phases == PH(k))
            N = N + 1; bus_nodes(i, k) = N;
            nodes(N) = struct('bus', bus_ids{i}, 'ph', PH(k), 'vbase', net.buses(i).vbase);
        end
    end
end
nid = @(bus, k) bus_nodes(bidx(bus), k);
xy = @(bus) [net.buses(bidx(bus)).x, net.buses(bidx(bus)).y];

nl = struct('n', N, 'el', {{}}, 'nb', 0, 'nv', 0, 'ni', 0, 'nm', 0, 'groups', {{}}, 'g', 0);
nshunt = zeros(1, nb);

% ------------------------------------------------------------------ IED points
ied_ids = {net.ieds.id};
ied_branch = containers.Map();
for j = 1:numel(net.ieds)
    ied_branch([net.ieds(j).from '>' net.ieds(j).to]) = j;
end
cb_ch = cell(1, numel(net.ieds));
cb_init = ones(1, numel(net.ieds));
if isfield(sc, 'cb_init')
    for j = 1:numel(net.ieds)
        if isfield(sc.cb_init, ied_ids{j}), cb_init(j) = sc.cb_init.(ied_ids{j}); end
    end
end

% ------------------------------------------------------------------ branches
KIND = struct('line', 'Line', 'reg', 'Regulator', 'xfmr', 'Transformer');
br_meas = zeros(numel(net.branches), 3);
lvl = sc.load_level; if ischar(lvl) || isstring(lvl), lvl = net.load_levels.(char(lvl)); end
for bi = 1:numel(net.branches)
    b = net.branches(bi);
    kk = find(ismember(PH, b.phases));
    fi = arrayfun(@(k) nid(b.from, k), kk); ti = arrayfun(@(k) nid(b.to, k), kk);
    key = [b.from '>' b.to];
    isied = isKey(ied_branch, key);
    gname = sprintf('%s %s-%s', KIND.(b.kind), b.from, b.to);
    info = {sprintf('From bus %s to bus %s, phases %s', b.from, b.to, b.phases), b.note};
    if isied
        j = ied_branch(key);
        gname = sprintf('%s (CB %s)', gname, ied_ids{j});
        info{end + 1} = sprintf('Protection point %s: circuit breaker, current and voltage transformers feeding merging unit MU-%s', ied_ids{j}, ied_ids{j}); %#ok<AGROW>
    end
    p1 = xy(b.from); p2 = xy(b.to);
    nl = group(nl, gname, b.from, b.to, (p1 + p2) / 2, [b.kind ternary(isied, '_cb', '')], info);
    start = zeros(1, numel(kk));
    for q = 1:numel(kk)
        a = fi(q);
        if isied
            [nl, nn] = node(nl);
            [nl, ch] = breaker(nl, a, nn, R_MIN, cb_init(j));
            cb_ch{j}(end + 1) = ch; a = nn;
        end
        [nl, a, ch] = imeas(nl, a);
        br_meas(bi, kk(q)) = ch; start(q) = a;
    end
    switch b.kind
        case 'line'
            Z = b.Z(kk, kk);
            if numel(kk) == 1
                nl = rl(nl, start(1), ti(1), Z(1, 1));
            else
                nl = add(nl, struct('type', 'mutual', 'a', start, 'b', ti, 'R', real(Z), 'L', imag(Z) / w));
            end
        case 'reg'
            for q = 1:numel(kk)
                [nl, mid] = node(nl);
                ratio = 1 + b.step * b.taps(kk(q));
                nl = add(nl, struct('type', 'xf', 'a', start(q), 'b', mid, 'a2', 0, 'b2', 0, ...
                    'v1', net.buses(bidx(b.from)).vbase, 'v2', net.buses(bidx(b.from)).vbase * ratio));
                nl = rl(nl, mid, ti(q), 0.01 + 0.05i);
            end
        case 'xfmr'
            zb = b.kv2 ^ 2 / (b.kva / 1e3);
            zs = complex(b.r_pct, b.x_pct) / 100 * zb;
            for q = 1:3
                [nl, mid] = node(nl);
                if strncmpi(b.conn, 'Dyn', 3)
                    % Dyn1: LV phase k follows HV phases k and k-1 (LV lags HV by 30 degrees)
                    km = mod(q - 2, 3) + 1;
                    nl = add(nl, struct('type', 'xf', 'a', start(q), 'b', mid, 'a2', start(km), 'b2', 0, ...
                        'v1', b.kv1 * 1e3, 'v2', b.kv2 * 1e3 / sqrt(3)));
                else
                    nl = add(nl, struct('type', 'xf', 'a', start(q), 'b', mid, 'a2', 0, 'b2', 0, ...
                        'v1', b.kv1 * 1e3 / sqrt(3), 'v2', b.kv2 * 1e3 / sqrt(3)));
                end
                nl = rl(nl, mid, ti(q), zs);
            end
    end
end

% ------------------------------------------------------------------ loads (delta, constant impedance)
for i = 1:numel(net.loads)
    ld = net.loads(i); bi = bidx(ld.bus); vll = sqrt(3) * net.buses(bi).vbase;
    [nl, nshunt] = shunt(nl, nshunt, bidx, xy, ['Load ' ld.bus], ld.bus, 'load', ...
        {sprintf('%s: delta-connected constant impedance at %.0f %% load', ld.id, 100 * lvl), ld.source});
    for k = 1:3
        S = complex(ld.P(k), ld.Q(k)) * 1e3 * lvl;
        if abs(S) < 1e-9, continue; end
        a = nid(ld.bus, k); bb = nid(ld.bus, mod(k, 3) + 1);
        if a == 0 || bb == 0, continue; end
        nl = rl(nl, a, bb, vll ^ 2 / conj(S));
    end
end
% ------------------------------------------------------------------ capacitors (delta)
caps_on = true(1, numel(net.caps));
if isfield(sc, 'caps_off'), caps_on = ~ismember({net.caps.id}, sc.caps_off); end
for i = find(caps_on)
    c = net.caps(i); vll = sqrt(3) * net.buses(bidx(c.bus)).vbase;
    [nl, nshunt] = shunt(nl, nshunt, bidx, xy, ['Capacitor ' c.id], c.bus, 'cap', ...
        {sprintf('Shunt capacitor bank in delta, %s kvar per phase', mat2str(c.kvar))});
    for k = 1:3
        nl = add(nl, struct('type', 'cap', 'a', nid(c.bus, k), 'b', nid(c.bus, mod(k, 3) + 1), ...
            'c', c.kvar(k) * 1e3 / (w * vll ^ 2)));
    end
end

% ------------------------------------------------------------------ substation (GI) with NGR
s = net.substation;
p800 = xy('800');
nl = group(nl, 'Substation GI 150-20 kV', '', '800', p800 - [50 0], 'source', ...
    {sprintf('%g MVA %g/%g kV %s, uk %.1f %%, grid %g kA at %g kV', s.mva, s.kv_hv, s.kv_lv, s.conn, s.uk_pct, s.isc_hv_ka, s.kv_hv), ...
     sprintf('Source impedance Z1 = %.3f + j%.3f ohm, Z0 = %.3f + j%.3f ohm (transformer only)', real(s.z1), imag(s.z1), real(s.z0), imag(s.z0)), ...
     sprintf('Neutral grounding resistor %g ohm', s.ngr)});
a = exp(2i * pi / 3); A = [1 1 1; 1 a^2 a; 1 a a^2];
Zs = A * diag([s.z0 s.z1 s.z1]) / A;
[nl, nN] = node(nl);
nl = add(nl, struct('type', 'rl', 'a', nN, 'b', 0, 'r', s.ngr, 'x', 0));
n1 = zeros(1, 3); n2 = zeros(1, 3); sub_src = zeros(1, 3); sub_brk = zeros(1, 3);
for k = 1:3
    [nl, n1(k)] = node(nl); [nl, n2(k)] = node(nl);
    [nl, sub_src(k)] = vsrc(nl, n1(k), nN);
end
nl = add(nl, struct('type', 'mutual', 'a', n1, 'b', n2, 'R', real(Zs), 'L', imag(Zs) / w));
for k = 1:3
    [nl, sub_brk(k)] = breaker(nl, n2(k), nid('800', k), R_MIN, 1);
end
cfg.sub = struct('src', sub_src, 'brk', sub_brk, 'E', s.v_pu * net.buses(bidx('800')).vbase, ...
    'bus', bidx('800'), 'neutral', nN, 'closed0', double(sc.t_island ~= 0), 't_island', sc.t_island);

% ------------------------------------------------------------------ faults
faults = {};
for fi_ = 1:numel(sc.faults)
    f = sc.faults(fi_);
    k = arrayfun(@(c) find(PH == c), f.phases);
    rf = max(f.rf, 1e-3);
    [nl, nshunt] = shunt(nl, nshunt, bidx, xy, sprintf('Fault F%d at %s', fi_, f.bus), f.bus, 'fault', ...
        {sprintf('%s fault on phases %s, Rf = %.3g ohm', f.type, f.phases, rf), sprintf('Applied at t = %.3f s', f.t_on)});
    brks = []; mch = []; mph = []; nd = arrayfun(@(q) nid(f.bus, q), 1:3);
    switch f.type
        case 'LG'
            [nl, x, ch] = imeas(nl, nd(k(1))); [nl, b1] = breaker(nl, x, 0, rf, 0); brks = b1; mch = ch; mph = k(1);
        case 'LL'
            [nl, x, ch] = imeas(nl, nd(k(1))); [nl, b1] = breaker(nl, x, nd(k(2)), rf, 0); brks = b1; mch = ch; mph = k(1);
        case {'LLG', 'LLLG', 'LLL'}
            if strcmp(f.type, 'LLG'), kk = k(1:2); else, kk = 1:3; end
            [nl, fn] = node(nl);
            for q = kk
                [nl, x, ch] = imeas(nl, nd(q)); mch(end + 1) = ch; mph(end + 1) = q; %#ok<AGROW>
                if strcmp(f.type, 'LLL'), r = rf; else, r = 1e-3; end
                [nl, bq] = breaker(nl, x, fn, r, 0); brks(end + 1) = bq; %#ok<AGROW>
            end
            if strcmp(f.type, 'LLL')
                nl = add(nl, struct('type', 'rl', 'a', fn, 'b', 0, 'r', 1e6, 'x', 0));
            else
                [nl, bg] = breaker(nl, fn, 0, rf, 0); brks(end + 1) = bg;
            end
        otherwise
            error('sr2_netlist:fault', 'Unknown fault type %s (use LG, LL, LLG, LLLG or LLL).', f.type);
    end
    faults{end + 1} = struct('id', sprintf('F%d', fi_), 'bus', f.bus, 'node', bidx(f.bus), 'type', f.type, ...
        'phases', f.phases, 'rf', rf, 't_on', f.t_on, 't_off', f.t_off, 'brk', brks, 'mch', mch, 'mph', mph); %#ok<AGROW>
end

% ------------------------------------------------------------------ DER
ders = {};
for j = 1:numel(sc.ders)
    d = sr2_der_defaults(sc.ders(j), net);
    n3 = arrayfun(@(k) nid(d.bus, k), 1:3);
    [nl, nshunt] = shunt(nl, nshunt, bidx, xy, sprintf('DER %s (%s) at %s', d.id, d.type, d.bus), d.bus, ['der_' lower(d.type)], ...
        {sprintf('%s, S = %.0f kVA, P setpoint %.2f pu', d.type, d.S / 1e3, d.p_set), ...
         sprintf('Interconnection transformer %s', d.xfmr)});
    conn = zeros(1, 3); d.brk = zeros(1, 3); d.meas = zeros(1, 3);
    for k = 1:3
        [nl, nb_] = node(nl);
        [nl, d.brk(k)] = breaker(nl, n3(k), nb_, R_MIN, d.online);
        [nl, conn(k), d.meas(k)] = imeas(nl, nb_);
    end
    d.vnodes = n3;
    if strcmp(d.type, 'GFL')
        d.isrc = zeros(1, 3);
        for k = 1:3
            [nl, d.isrc(k)] = isrc(nl, conn(k), 0);
            nl = add(nl, struct('type', 'rl', 'a', conn(k), 'b', 0, 'r', 1e6, 'x', 0));
        end
    else
        [nl, nn] = node(nl);
        nl = add(nl, struct('type', 'rl', 'a', nn, 'b', 0, 'r', 1e6, 'x', 0));
        d.vsrc = zeros(1, 3);
        for k = 1:3
            [nl, ns] = node(nl);
            [nl, d.vsrc(k)] = vsrc(nl, ns, nn);
            nl = rl(nl, ns, conn(k), d.z1);
        end
    end
    if strcmp(d.xfmr, 'YgD')                    % zero-sequence path of the Yg-Delta transformer
        z0 = d.ztx; zbig = d.ztx * 1e4;
        Zd = [z0 + 2 * zbig, z0 - zbig, z0 - zbig; z0 - zbig, z0 + 2 * zbig, z0 - zbig; z0 - zbig, z0 - zbig, z0 + 2 * zbig] / 3;
        nl = add(nl, struct('type', 'mutual', 'a', conn, 'b', [0 0 0], 'R', real(Zd), 'L', imag(Zd) / w));
    end
    d.bus_i = bidx(d.bus);
    ders{end + 1} = d; %#ok<AGROW>
end

% ------------------------------------------------------------------ IED points (process level)
ieds = {};
for j = 1:numel(net.ieds)
    m = net.ieds(j);
    bi = find(strcmp({net.branches.from}, m.from) & strcmp({net.branches.to}, m.to));
    ieds{end + 1} = struct('id', m.id, 'name', m.name, 'kind', m.kind, 'from', m.from, 'to', m.to, ...
        'feeder', m.feeder, 'partner', m.partner, 'branch', bi, 'meas', br_meas(bi, :), ...
        'vnodes', bus_nodes(bidx(m.from), :), 'cb', cb_ch{j}, 'cb_init', cb_init(j), ...
        'vbase', net.buses(bidx(m.from)).vbase); %#ok<AGROW>
end

% ------------------------------------------------------------------ topology for islands
topo = struct('f', {}, 't', {}, 'ied', {});
for bi = 1:numel(net.branches)
    b = net.branches(bi); key = [b.from '>' b.to]; j = 0;
    if isKey(ied_branch, key), j = ied_branch(key); end
    topo(end + 1) = struct('f', bidx(b.from), 't', bidx(b.to), 'ied', j); %#ok<AGROW>
end

events = {};
if isfield(sc, 'events')
    for e = 1:numel(sc.events)
        ev = sc.events(e);
        events{end + 1} = struct('t', ev.t, 'type', double(strcmp(ev.type, 'CB_CLOSE')), ...
            'ied', find(strcmp(ied_ids, ev.ied))); %#ok<AGROW>
    end
end

cfg.N = N; cfg.n_nodes = nl.n; cfg.nodes = nodes; cfg.elements = nl.el;
cfg.n_brk = nl.nb; cfg.n_v = nl.nv; cfg.n_i = nl.ni; cfg.n_meas = nl.nm;
cfg.groups = nl.groups; cfg.bus_nodes = bus_nodes; cfg.n_bus = nb; cfg.bus_ids = bus_ids;
cfg.bus_xy = reshape([net.buses.x; net.buses.y], 2, []).';
cfg.br_meas = br_meas; cfg.faults = faults; cfg.ders = ders; cfg.ieds = ieds; cfg.topo = topo;
cfg.events = events; cfg.mode_grid = 1;
cfg.der_bus = cellfun(@(d) d.bus_i, ders); cfg.fault_bus = cellfun(@(f) f.node, faults);
cfg.adapt = [];
if isfield(sc, 'adapt'), cfg.adapt = sc.adapt; end   % adaptation unit P of the scheme (sr2_step, stage comm)
cfg.comm = sc.comm; cfg.mu = sc.mu; cfg.duts = sc.duts; cfg.log_sv = sc.log_sv;
cfg.caps_on = caps_on; cfg.load_level = lvl;
cfg.structure_key = structure_key(cfg);
% communication network of the tier (links, datasets, signals); not part of the Simscape structure
tier = 'ORACLE'; if isfield(sc.comm, 'tier'), tier = sc.comm.tier; end
cfg.cm = sr2_comm_model(tier, cfg, net, sc.comm);
cfg.net_loads = net.loads; cfg.net_caps = net.caps; cfg.net_regs = net.branches(strcmp({net.branches.kind}, 'reg'));
% the protection layer of the model (merging units, devices under test, breaker interfaces,
% communication network) is part of the structure too
LY = sr2_io_layout(cfg);
md = java.security.MessageDigest.getInstance('SHA-1');
h = typecast(md.digest(uint8([cfg.structure_key LY.key])), 'uint8');
cfg.structure_key = lower(reshape(dec2hex(h(1:8)).', 1, []));
end

% ======================================================================== netlist helpers
function [nl, n] = node(nl)
nl.n = nl.n + 1; n = nl.n;
end
function nl = add(nl, e)
e.g = nl.g;
if strcmp(e.type, 'mutual')                      % Simscape requires exactly symmetric matrices
    e.R = (e.R + e.R.') / 2; e.L = (e.L + e.L.') / 2;
end
nl.el{end + 1} = e;
end
function nl = rl(nl, a, b, z)
nl = add(nl, struct('type', 'rl', 'a', a, 'b', b, 'r', max(real(z), 0), 'x', imag(z)));
end
function [nl, b, ch] = imeas(nl, a)
[nl, b] = node(nl); nl.nm = nl.nm + 1; ch = nl.nm;
nl = add(nl, struct('type', 'imeas', 'a', a, 'b', b, 'ch', ch));
end
function [nl, ch] = breaker(nl, a, b, ron, closed)
nl.nb = nl.nb + 1; ch = nl.nb;
nl = add(nl, struct('type', 'brk', 'a', a, 'b', b, 'ron', max(ron, 1e-4), 'init', double(logical(closed)), 'ch', ch));
end
function [nl, ch] = vsrc(nl, a, b)
nl.nv = nl.nv + 1; ch = nl.nv;
nl = add(nl, struct('type', 'vsrc', 'a', a, 'b', b, 'ch', ch));
end
function [nl, ch] = isrc(nl, a, b)
nl.ni = nl.ni + 1; ch = nl.ni;
nl = add(nl, struct('type', 'isrc', 'a', a, 'b', b, 'ch', ch));
end
function nl = group(nl, name, left, right, pos, kind, info)
name = strrep(name, '/', '-');
for i = 1:numel(nl.groups)
    if strcmp(nl.groups{i}.name, name)
        nl.g = i; nl.groups{i}.info = unique([nl.groups{i}.info, info], 'stable'); return
    end
end
nl.groups{end + 1} = struct('name', name, 'left', left, 'right', right, 'x', pos(1), 'y', pos(2), ...
    'kind', kind, 'info', {info});
nl.g = numel(nl.groups);
end
function [nl, nshunt] = shunt(nl, nshunt, bidx, xy, name, bus, kind, info)
bi = bidx(bus);
if ~any(cellfun(@(g) strcmp(g.name, strrep(name, '/', '-')), nl.groups)), nshunt(bi) = nshunt(bi) + 1; end
p = xy(bus);
nl = group(nl, name, bus, '', p + [22 + 24 * (nshunt(bi) - 1), 24], kind, info);
end
function v = ternary(c, a, b)
if c, v = a; else, v = b; end
end
function k = structure_key(cfg)
% Which blocks exist and how they connect (values excluded), for reusing a built model.
s = '';
for i = 1:numel(cfg.elements)
    e = cfg.elements{i};
    s = [s sprintf('%s/%s/%s/%d;', e.type, mat2str(e.a), mat2str(e.b), e.g)]; %#ok<AGROW>
    if strcmp(e.type, 'rl'), s = [s sprintf('%d%d', e.x == 0, e.x > 0)]; end %#ok<AGROW>
end
s = [s sprintf('N%d T%g', cfg.N, cfg.T)];
md = java.security.MessageDigest.getInstance('SHA-1');
h = typecast(md.digest(uint8(s)), 'uint8');
k = lower(reshape(dec2hex(h(1:8)).', 1, []));
end
