function [V, Im, info] = sr2_nodal(cfg, st)
%SR2_NODAL Independent steady-state phasor solution of a SimRELAY 2 netlist.
%   [V, Im] = sr2_nodal(cfg, st) solves the netlist of cfg (sr2_netlist) by modified nodal
%   analysis, with no Simulink involved. st gives the operating state:
%     st.brk   breaker states (1 closed, 0 open), one per breaker channel (default: initial state)
%     st.vsrc  RMS phasor of every controlled voltage source channel (default: substation E, zero)
%     st.isrc  RMS phasor of every controlled current source channel (default: zero)
%   V holds the RMS phasor of every node (1..cfg.n_nodes), Im the current of every measurement
%   channel (from node a to node b). Used for the regulator tap tuning, the analytic fault
%   levels and the cross-check of the Simscape model (sr2_validate).
%   Element models are the ones sr2_build gives Simscape: breakers Ron when closed and the 1e6 ohm
%   snubber when open, ideal transformers, measurements as zero-voltage branches.
if nargin < 2, st = struct(); end
els = cfg.elements; n = cfg.n_nodes; w = 2 * pi * cfg.f0;
if ~isfield(st, 'brk'), st.brk = brk_init(cfg); end
if ~isfield(st, 'vsrc')
    st.vsrc = zeros(cfg.n_v, 1);
    a = exp(2i * pi / 3); pos = [1; a^2; a];
    st.vsrc(cfg.sub.src) = cfg.sub.E * pos;
end
if ~isfield(st, 'isrc'), st.isrc = zeros(cfg.n_i, 1); end

% count extra unknowns: voltage sources, measurements (0 V sources), ideal transformers
nx = 0;
for k = 1:numel(els)
    if any(strcmp(els{k}.type, {'vsrc', 'imeas', 'xf'})), nx = nx + 1; end
end
nt = n + nx;
I = []; J = []; S = [];
rhs = zeros(nt, 1);
xi = n;
meas = zeros(cfg.n_meas, 1);
    function stamp(a, b, y)
        if a > 0, I(end + 1) = a; J(end + 1) = a; S(end + 1) = y; end
        if b > 0, I(end + 1) = b; J(end + 1) = b; S(end + 1) = y; end
        if a > 0 && b > 0
            I(end + 1) = a; J(end + 1) = b; S(end + 1) = -y;
            I(end + 1) = b; J(end + 1) = a; S(end + 1) = -y;
        end
    end
    function put(r, c, v)
        if r > 0 && c > 0, I(end + 1) = r; J(end + 1) = c; S(end + 1) = v; end
    end
for k = 1:numel(els)
    e = els{k};
    switch e.type
        case 'rl'
            z = complex(e.r, e.x); if abs(z) < 1e-6, z = 1e-6; end
            stamp(e.a, e.b, 1 / z);
        case 'cap'
            stamp(e.a, e.b, 1i * w * e.c);
        case 'brk'
            if st.brk(e.ch), r = e.ron; else, r = 1e6; end
            stamp(e.a, e.b, 1 / r);
        case 'mutual'
            Z = e.R + 1i * w * e.L; Y = inv(Z);
            m = numel(e.a);
            for p = 1:m
                for q = 1:m
                    put(e.a(p), e.a(q), Y(p, q)); put(e.b(p), e.b(q), Y(p, q));
                    put(e.a(p), e.b(q), -Y(p, q)); put(e.b(p), e.a(q), -Y(p, q));
                end
            end
        case {'vsrc', 'imeas'}
            xi = xi + 1;                       % branch current from a to b through the source
            put(e.a, xi, 1); put(e.b, xi, -1); put(xi, e.a, 1); put(xi, e.b, -1);
            if strcmp(e.type, 'vsrc'), rhs(xi) = st.vsrc(e.ch); else, meas(e.ch) = xi; end
        case 'isrc'
            if e.a > 0, rhs(e.a) = rhs(e.a) + st.isrc(e.ch); end
            if e.b > 0, rhs(e.b) = rhs(e.b) - st.isrc(e.ch); end
        case 'xf'
            % ideal ratio nr = v2 / v1; x = current into winding 2 at b, winding 1 draws -nr x at a
            xi = xi + 1; nr = e.v2 / e.v1;
            a2 = getf(e, 'a2'); b2 = getf(e, 'b2');
            put(e.b, xi, 1); put(b2, xi, -1);
            put(e.a, xi, -nr); put(a2, xi, nr);
            put(xi, e.b, 1); put(xi, b2, -1); put(xi, e.a, -nr); put(xi, a2, nr);
            % magnetising branch of the Simscape block (1e6 pu): negligible, left out
    end
end
Y = sparse(I, J, S, nt, nt);
x = Y \ rhs;
V = x(1:n);
Im = x(meas);
info = struct('cond', condest(Y));
end

function v = getf(e, f)
if isfield(e, f), v = e.(f); else, v = 0; end
end

function b = brk_init(cfg)
b = zeros(cfg.n_brk, 1);
for k = 1:numel(cfg.elements)
    e = cfg.elements{k};
    if strcmp(e.type, 'brk'), b(e.ch) = e.init; end
end
end
