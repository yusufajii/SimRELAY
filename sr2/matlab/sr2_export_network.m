function J = sr2_export_network(net, cfg)
%SR2_EXPORT_NETWORK Network description for the web app (single-line diagram and data routing).
%   J = sr2_export_network(net, cfg) lists buses, branches with their sequence impedances,
%   loads, capacitors, the substation, the protection points with their merging units, and the
%   communication links of the SIL architecture: process bus (merging unit to IED, Sampled
%   Values), breaker interface (IED to breaker, GOOSE) and wide-area link (IED to the central
%   unit at the substation, used by the global schemes of DP-2).
a = exp(2i * pi / 3); A = [1 1 1; 1 a^2 a; 1 a a^2];
J.name = net.name; J.f0 = net.f0; J.kv = net.kv;
J.buses = arrayfun(@(b) struct('name', b.name, 'kv', b.kv, 'x', b.x, 'y', b.y, 'feeder', b.feeder, ...
    'phases', b.phases, 'orig_phases', b.orig_phases), net.buses);
br = net.branches;
J.branches = struct('id', {}, 'kind', {}, 'from', {}, 'to', {}, 'len_km', {}, 'cfg', {}, 'z1', {}, 'z0', {}, 'note', {}, 'taps', {});
for k = 1:numel(br)
    b = br(k); z1 = 0; z0 = 0;
    if strcmp(b.kind, 'line')
        S = A \ b.Z * A; z0 = S(1, 1); z1 = S(2, 2);
    end
    J.branches(end + 1) = struct('id', b.id, 'kind', b.kind, 'from', b.from, 'to', b.to, ...
        'len_km', b.len_ft * 0.3048 / 1e3, 'cfg', b.cfg, 'z1', [real(z1) imag(z1)], 'z0', [real(z0) imag(z0)], ...
        'note', b.note, 'taps', b.taps);
end
J.loads = arrayfun(@(l) struct('bus', l.bus, 'p_kw', sum(l.P), 'q_kvar', sum(l.Q), 'conn', l.conn, 'source', l.source), net.loads);
J.caps = arrayfun(@(c) struct('id', c.id, 'bus', c.bus, 'kvar', sum(c.kvar), 'conn', c.conn), net.caps);
s = net.substation;
J.substation = struct('mva', s.mva, 'kv_hv', s.kv_hv, 'kv_lv', s.kv_lv, 'uk_pct', s.uk_pct, 'conn', s.conn, ...
    'ngr_ohm', s.ngr, 'v_pu', s.v_pu, 'isc3_ka', s.isc3_ka, 'isc1_a', s.isc1_a, 'isc_hv_ka', s.isc_hv_ka);
J.ieds = cellfun(@(d) struct('id', d.id, 'name', d.name, 'kind', d.kind, 'from', d.from, 'to', d.to, ...
    'feeder', d.feeder, 'partner', d.partner, 'mu', ['MU-' d.id]), cfg.ieds);
c = cfg.comm;
links = struct('id', {}, 'kind', {}, 'from', {}, 'to', {}, 'protocol', {}, 'latency_ms', {}, 'jitter_ms', {});
for k = 1:numel(J.ieds)
    d = J.ieds(k);
    links(end + 1) = struct('id', ['PB-' d.id], 'kind', 'process', 'from', d.mu, 'to', ['IED-' d.id], ...
        'protocol', 'IEC 61850-9-2 LE Sampled Values', 'latency_ms', c.sv.latency * 1e3, 'jitter_ms', c.sv.jitter * 1e3); %#ok<AGROW>
    links(end + 1) = struct('id', ['GO-' d.id], 'kind', 'goose', 'from', ['IED-' d.id], 'to', ['CB-' d.id], ...
        'protocol', 'IEC 61850-8-1 GOOSE', 'latency_ms', c.goose.latency * 1e3, 'jitter_ms', c.goose.jitter * 1e3); %#ok<AGROW>
    links(end + 1) = struct('id', ['WAN-' d.id], 'kind', 'wan', 'from', ['IED-' d.id], 'to', 'CU-GI', ...
        'protocol', 'IEC 61850-8-1 GOOSE and MMS (wide area)', 'latency_ms', c.wan.latency * 1e3, 'jitter_ms', c.wan.jitter * 1e3); %#ok<AGROW>
end
J.links = links;
J.central_unit = struct('id', 'CU-GI', 'bus', '800', 'role', 'Central unit at the substation for the global schemes (DS-1, AI-1, AI-3, AI-4)');
J.der_sites = {'806', '828', '840', '848', 'B03'};
J.model_card = struct('topic', net.log(:, 1), 'text', net.log(:, 2), 'basis', net.log(:, 3));
end
