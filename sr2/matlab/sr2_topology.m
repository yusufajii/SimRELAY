function T = sr2_topology(net, sc)
%SR2_TOPOLOGY Network description in the format of the web app (single-line diagram, editor).
%   T = sr2_topology(net) lists buses, branches, loads (per phase, at the load level of sc),
%   capacitors, protection points and the substation with the field names the SimRELAY app
%   reads. T = sr2_topology(net, sc) scales the loads to the load level of scenario sc.
%   sr2_topology(net, [], file) writes the description at the peak load to FILE (JSON).
if nargin < 2 || isempty(sc), sc = sr2_scenario(); end
lvl = sc.load_level; if ischar(lvl) || isstring(lvl), lvl = net.load_levels.(char(lvl)); end
T.f0 = net.f0; T.kv = net.kv; T.name = net.name;
T.buses = arrayfun(@(b) struct('id', b.name, 'kv', b.kv, 'phases', b.phases, 'x', b.x, 'y', b.y, ...
    'feeder', b.feeder, 'virtual', false, 'orig_phases', b.orig_phases), net.buses);
br = cell(1, numel(net.branches));
for k = 1:numel(net.branches)
    b = net.branches(k);
    d = struct('id', b.id, 'kind', b.kind, 'from', b.from, 'to', b.to, 'phases', b.phases);
    switch b.kind
        case 'line', d.len_ft = b.len_ft; d.cfg = b.cfg; d.parent = NaN;
        case 'reg', d.taps = b.taps;
        case 'xfmr', d.kva = b.kva; d.kv1 = b.kv1; d.kv2 = b.kv2; d.r_pct = b.r_pct; d.x_pct = b.x_pct; d.conn = b.conn;
    end
    d.note = b.note;
    br{k} = d;
end
T.branches = br;
fd = containers.Map({net.buses.name}, {net.buses.feeder});
T.loads = arrayfun(@(l) struct('id', l.id, 'bus', l.bus, 'feeder', ternary(strcmp(fd(l.bus), 'B'), 'B', 'A'), ...
    'P', round(l.P * lvl, 3), 'Q', round(l.Q * lvl, 3), 'conn', l.conn, 'model', l.model), net.loads);
T.caps = arrayfun(@(c) struct('id', c.id, 'bus', c.bus, 'kvar', c.kvar, 'on', true, 'conn', c.conn), net.caps);
T.ieds = arrayfun(@(d) struct('id', d.id, 'name', d.name, 'kind', d.kind, 'from', d.from, 'to', d.to, ...
    'feeder', d.feeder, 'partner', nanif(d.partner), 'mu', ['MU-' d.id]), net.ieds);
s = net.substation;
T.substation = struct('kva', s.mva * 1e3, 'kv_hv', s.kv_hv, 'kv_lv', s.kv_lv, 'uk_pct', s.uk_pct, 'conn', s.conn, ...
    'ngr_ohm', s.ngr, 'v_pu', s.v_pu, 'isc3_ka', s.isc3_ka, 'isc1_a', s.isc1_a);
T.model_card = struct('topic', net.log(:, 1), 'text', net.log(:, 2), 'basis', net.log(:, 3));
% lists as cell arrays so that a single element is still a JSON array
for f = {'buses', 'loads', 'caps', 'ieds', 'model_card'}, T.(f{1}) = num2cell(T.(f{1})(:).'); end
end

function v = ternary(c, a, b)
if c, v = a; else, v = b; end
end
function v = nanif(s)
if isempty(s), v = NaN; else, v = s; end
end
