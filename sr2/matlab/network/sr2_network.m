function net = sr2_network(opts)
%SR2_NETWORK SimRELAY 2 network: IEEE 34 converted to 20 kV, 50 Hz, PLN grounding pattern.
%   net = sr2_network() builds the network with the default conversion options; net =
%   sr2_network(opts) overrides any field of sr2_network_defaults(). The result holds every
%   bus, branch, load, capacitor, the substation and the protection points, plus net.log, a
%   list of every conversion step with its source (the model card of the network).
%
%   Conversion (decided with the user on 28 November 2026, see docs/handover/NEXT_SimRELAY2.md):
%     * 20 kV, 50 Hz (DP-2). The 4.16 kV section behind XFM-1 keeps 4.16 kV.
%     * Line impedances recomputed from the IEEE 34 conductor geometry with the modified Carson
%       equations at 50 Hz, as a three-wire system without neutral (PLN pattern).
%     * Single-phase laterals of IEEE 34 become three-phase three-wire laterals with their own
%       phase conductor on spacing 500 (a three-wire system has no phase-to-neutral lateral).
%     * Every load keeps its kW and kvar and becomes a delta (phase-to-phase) constant
%       impedance at 20 kV: the share of phase k is connected between phases k and k+1.
%     * Substation: 150/20 kV, 30 MVA, YNyn0(d), uk 12.5 %, 25 kA at the 150 kV busbar, neutral
%       grounded through 40 ohm (about 289 A), after the user's GI design (EP4081).
%     * DER interface transformers stay YgD. XFM-1 becomes Dyn (distribution transformer, no
%       zero-sequence path on the 20 kV side), as in PLN practice.
%     * Regulators REG1 and REG2 kept; their taps are retuned at the peak load by sr2_tune_taps.
if nargin < 1, opts = struct(); end
o = sr2_network_defaults();
fn = fieldnames(opts);
for k = 1:numel(fn)
    if isstruct(opts.(fn{k})) && isfield(o, fn{k}) && isstruct(o.(fn{k}))
        sub = fieldnames(opts.(fn{k}));
        for q = 1:numel(sub), o.(fn{k}).(sub{q}) = opts.(fn{k}).(sub{q}); end
    else
        o.(fn{k}) = opts.(fn{k});
    end
end
src = sr2_ieee34_source();
FT_PER_MILE = 5280;
lg = {};
note = @(topic, text, basis) {topic, text, basis};

net.name = 'IEEE 34 Node Test Feeder, SimRELAY 2 (20 kV, 50 Hz, PLN pattern)';
net.f0 = o.f0; net.kv = o.kv; net.opts = o;

% ------------------------------------------------------------------ buses
nb = numel(src.buses);
for i = 1:nb
    b = src.buses(i);
    kv = o.kv; if b.kv < 10, kv = b.kv; end
    ph = b.phases; if o.three_phase_laterals, ph = 'abc'; end
    bus(i) = struct('name', b.name, 'kv', kv, 'phases', ph, 'feeder', b.feeder, ...
        'x', b.x, 'y', b.y, 'vbase', kv * 1e3 / sqrt(3), 'orig_phases', b.phases); %#ok<AGROW>
end
net.buses = bus;
lg(end + 1, :) = note('Voltage', sprintf('Medium voltage buses at %.0f kV line to line (IEEE 34: 24.9 kV); 888 and 890 stay at 4.16 kV', o.kv), 'DP-2');
lg(end + 1, :) = note('Frequency', sprintf('%.0f Hz (IEEE 34: 60 Hz)', o.f0), 'DP-2');

% ------------------------------------------------------------------ lines
br = struct('id', {}, 'kind', {}, 'from', {}, 'to', {}, 'phases', {}, 'len_ft', {}, 'cfg', {}, ...
    'Z', {}, 'taps', {}, 'step', {}, 'kva', {}, 'kv1', {}, 'kv2', {}, 'r_pct', {}, 'x_pct', {}, 'conn', {}, 'note', {});
for i = 1:numel(src.lines)
    L = src.lines(i);
    c = src.configs(strcmp({src.configs.id}, L.cfg));
    single = numel(c.phasing) == 2;
    if single && o.three_phase_laterals
        [Zm, ph] = sr2_carson(src, L.cfg, o.f0, 'neutral', o.neutral, 'three_phase', true, 'rho', o.rho);
        nt = sprintf('IEEE 34 configuration %s (single phase) rebuilt as three-phase three-wire on spacing 500 with %s', L.cfg, c.phase);
    else
        [Zm, ph] = sr2_carson(src, L.cfg, o.f0, 'neutral', o.neutral, 'rho', o.rho);
        nt = sprintf('IEEE 34 configuration %s, %s, recomputed at %.0f Hz without neutral', L.cfg, c.phase, o.f0);
    end
    br(end + 1) = brdef(sprintf('L%s-%s', L.from, L.to), 'line', L.from, L.to, ph); %#ok<AGROW>
    br(end).len_ft = L.len_ft; br(end).cfg = L.cfg; br(end).Z = Zm * (L.len_ft / FT_PER_MILE); br(end).note = nt;
end
lg(end + 1, :) = note('Lines', sprintf(['Series impedance from conductor GMR, resistance and pole spacing with the modified Carson ' ...
    'equations at %.0f Hz, earth resistivity %.0f ohm m, %s; shunt capacitance neglected'], o.f0, o.rho, ...
    ternary(o.neutral, 'neutral kept and Kron reduced', 'three wires, no neutral')), 'Kersting, IEEE 34 conductor data');
if o.three_phase_laterals
    lg(end + 1, :) = note('Laterals', ['Single-phase laterals (configurations 302, 303, 304) rebuilt as three-phase three-wire laterals ' ...
        'with the same phase conductor on spacing 500'], 'PLN 20 kV three-wire practice');
end

% ------------------------------------------------------------------ regulators and XFM-1
for i = 1:numel(src.regulators)
    r = src.regulators(i);
    br(end + 1) = brdef(r.id, 'reg', r.from, r.to, 'abc'); %#ok<AGROW>
    br(end).taps = r.taps; br(end).step = r.step;
    br(end).note = 'Three single-phase step regulators, ratio 1 + 0.00625 x tap, series impedance 0.01 + j0.05 ohm';
end
x = src.xfm1;
br(end + 1) = brdef(x.id, 'xfmr', x.from, x.to, 'abc');
br(end).kva = x.kva; br(end).kv1 = o.kv; br(end).kv2 = x.kv2; br(end).r_pct = x.r_pct; br(end).x_pct = x.x_pct;
br(end).conn = o.xfm1_conn;
br(end).note = sprintf('%.0f kVA, %.0f / %.2f kV, %s, R = %.2f %%, X = %.2f %%', x.kva, o.kv, x.kv2, o.xfm1_conn, x.r_pct, x.x_pct);
net.branches = br;
lg(end + 1, :) = note('XFM-1', sprintf('%s instead of Yg-Yg, so the 4.16 kV section adds no zero-sequence path to the 20 kV network', o.xfm1_conn), 'PLN distribution transformer practice');

% ------------------------------------------------------------------ loads (delta, constant impedance)
loads = struct('id', {}, 'bus', {}, 'P', {}, 'Q', {}, 'conn', {}, 'model', {}, 'source', {});
add = @(loads, bus, pq, scale, srcname, conn0, model0) addload(loads, bus, pq * scale, srcname, conn0, model0, o);
for i = 1:numel(src.spot)
    s = src.spot(i); loads = add(loads, s.bus, s.pq, 1, 'spot', s.conn, s.model);
end
for i = 1:numel(src.distributed)
    d = src.distributed(i);
    loads = add(loads, d.from, d.pq, 0.5, sprintf('distributed %s-%s', d.from, d.to), d.conn, d.model);
    loads = add(loads, d.to, d.pq, 0.5, sprintf('distributed %s-%s', d.from, d.to), d.conn, d.model);
end
for i = 1:numel(src.feeder_b)
    s = src.feeder_b(i); loads = add(loads, s.bus, s.pq, 1, 'Feeder B', s.conn, s.model);
end
net.loads = merge_loads(loads);
lg(end + 1, :) = note('Loads', ['Every load keeps its kW and kvar (1,769 kW at peak on Feeder A) and is modelled as a delta-connected ' ...
    'constant impedance at the nominal voltage; the share of phase k (wye in IEEE 34) is connected between phases k and k+1; ' ...
    'distributed loads are split half and half to the segment ends'], 'Three-wire network, no phase-to-neutral load');

% ------------------------------------------------------------------ capacitors (delta)
for i = 1:numel(src.capacitors)
    c = src.capacitors(i);
    caps(i) = struct('id', c.id, 'bus', c.bus, 'kvar', c.kvar, 'conn', 'D'); %#ok<AGROW>
end
net.caps = caps;
lg(end + 1, :) = note('Capacitors', 'C844 and C848 keep their kvar at nominal voltage, connected in delta (ungrounded)', 'Three-wire network');

% ------------------------------------------------------------------ substation (GI)
s = o.sub;
Ib = s.isc_hv_ka * 1e3;
Ssc = sqrt(3) * s.kv_hv * 1e3 * Ib;                      % VA
Zg = (o.kv * 1e3) ^ 2 / Ssc;                             % grid seen from 20 kV, ohm
Zt = s.uk_pct / 100 * (o.kv * 1e3) ^ 2 / (s.mva * 1e6);  % transformer, ohm
zg = Zg * exp(1i * atan(s.xr_grid)); zt = Zt * exp(1i * atan(s.xr_trafo));
net.substation = struct('mva', s.mva, 'kv_hv', s.kv_hv, 'kv_lv', o.kv, 'uk_pct', s.uk_pct, ...
    'isc_hv_ka', s.isc_hv_ka, 'xr_grid', s.xr_grid, 'xr_trafo', s.xr_trafo, 'ngr', s.ngr_ohm, ...
    'v_pu', s.v_pu, 'z1', zg + zt, 'z0', zt * s.z0_ratio, 'zg', zg, 'zt', zt, 'conn', 'YNyn0(d)');
I3 = o.kv * 1e3 / sqrt(3) / abs(zg + zt);
Ig = o.kv * 1e3 / sqrt(3) / abs(s.ngr_ohm + (2 * (zg + zt) + zt * s.z0_ratio) / 3);
net.substation.isc3_ka = I3 / 1e3; net.substation.isc1_a = Ig;
lg(end + 1, :) = note('Substation', sprintf(['%g MVA, %g/%g kV, YNyn0(d), uk %.1f %%, %g kA at the %g kV busbar (X/R %g grid, %g transformer); ' ...
    'positive-sequence source impedance %.3f + j%.3f ohm, three-phase fault at bus 800 about %.2f kA'], s.mva, s.kv_hv, o.kv, s.uk_pct, ...
    s.isc_hv_ka, s.kv_hv, s.xr_grid, s.xr_trafo, real(zg + zt), imag(zg + zt), I3 / 1e3), 'User design GI 150/20 kV 30 MVA (EP4081)');
lg(end + 1, :) = note('Neutral grounding', sprintf(['Transformer neutral grounded through %g ohm; single line to ground fault at bus 800 about %.0f A. ' ...
    'Zero-sequence impedance of the transformer taken equal to its positive-sequence impedance (delta tertiary); the 150 kV grid ' ...
    'adds no zero-sequence path'], s.ngr_ohm, Ig), 'PLN pattern, SPLN 52-3, user design NGR 40 ohm');
lg(end + 1, :) = note('Busbar voltage', sprintf('On-load tap changer holds the 20 kV busbar at %.3f pu', s.v_pu), 'Assumption');

% ------------------------------------------------------------------ protection points
net.ieds = src.ieds;
net.load_levels = src.load_levels;
net.src = src;
net.log = lg;
end

% ======================================================================== helpers
function b = brdef(id, kind, from, to, ph)
b = struct('id', id, 'kind', kind, 'from', from, 'to', to, 'phases', ph, 'len_ft', 0, 'cfg', '', ...
    'Z', zeros(3), 'taps', [0 0 0], 'step', 0, 'kva', 0, 'kv1', 0, 'kv2', 0, 'r_pct', 0, 'x_pct', 0, 'conn', '', 'note', '');
end

function loads = addload(loads, bus, pq, srcname, conn0, model0, o)
% Delta share: phase k of the source load goes between phases k and k+1 (pairs ab, bc, ca).
P = pq([1 3 5]); Q = pq([2 4 6]);
if ~o.delta_loads, error('sr2_network:loads', 'Only delta loads are supported in a three-wire network.'); end
loads(end + 1) = struct('id', ['LD' bus], 'bus', bus, 'P', P, 'Q', Q, 'conn', 'D', 'model', 'Z', ...
    'source', sprintf('%s (IEEE 34: %s, %s)', srcname, conn0, model0));
end

function out = merge_loads(loads)
buses = unique({loads.bus}, 'stable');
out = struct('id', {}, 'bus', {}, 'P', {}, 'Q', {}, 'conn', {}, 'model', {}, 'source', {});
for i = 1:numel(buses)
    m = loads(strcmp({loads.bus}, buses{i}));
    out(end + 1) = struct('id', ['LD' buses{i}], 'bus', buses{i}, 'P', sum(vertcat(m.P), 1), ...
        'Q', sum(vertcat(m.Q), 1), 'conn', 'D', 'model', 'Z', 'source', strjoin({m.source}, '; ')); %#ok<AGROW>
end
end

function v = ternary(c, a, b)
if c, v = a; else, v = b; end
end
