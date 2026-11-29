function out = poc_nodal(cmd, varargin)
%POC_NODAL Fast steady-state phasor solutions of one netlist for many breaker and source states.
%   Same element models as sr2_nodal (modified nodal analysis), split so that a central unit can
%   run a short-circuit study quickly: the admittance triplets are stamped once, a breaker state
%   gives a factorised system, and every source state is one forward and back substitution.
%     S = poc_nodal('sys', cfg)             stamp the netlist (fixed part and breaker part)
%     F = poc_nodal('factor', S, brk)       factorise for the breaker state brk (1 closed)
%     [V, Im] = poc_nodal('solve', S, F, vsrc, isrc)   RMS node voltages and measured currents
switch cmd
    case 'sys', out = build(varargin{1});
    case 'factor'
        S = varargin{1}; brk = varargin{2};
        g = S.bg_open * ones(numel(S.bk), 1);
        on = brk(S.bk) > 0;
        g(on) = 1 ./ S.bron(on);
        val = [S.S; S.bsign .* g(S.bmap)];
        Y = sparse([S.I; S.bI], [S.J; S.bJ], val, S.nt, S.nt);
        out = decomposition(Y, 'lu');
    case 'solve'
        [S, F, vsrc, isrc] = varargin{:};
        rhs = zeros(S.nt, 1);
        rhs(S.vrow) = vsrc(S.vch);
        for k = 1:numel(S.ich)
            if S.ia(k) > 0, rhs(S.ia(k)) = rhs(S.ia(k)) + isrc(S.ich(k)); end
            if S.ib(k) > 0, rhs(S.ib(k)) = rhs(S.ib(k)) - isrc(S.ich(k)); end
        end
        x = F \ rhs;
        out = {x(1:S.n), x(S.meas)};
end
end

function S = build(cfg)
els = cfg.elements; n = cfg.n_nodes; w = 2 * pi * cfg.f0;
nx = 0;
for k = 1:numel(els)
    if any(strcmp(els{k}.type, {'vsrc', 'imeas', 'xf'})), nx = nx + 1; end
end
nt = n + nx;
cap = 40 * numel(els);
I = zeros(cap, 1); J = I; V = complex(I); m = 0;
bI = zeros(4 * cfg.n_brk + 8, 1); bJ = bI; bs = bI; bmap = bI; mb = 0;
bk = zeros(0, 1); bron = zeros(0, 1);
vrow = []; vch = []; ich = []; ia = []; ib = [];
meas = zeros(cfg.n_meas, 1);
xi = n;
    function put(r, c, v)
        if r > 0 && c > 0
            m = m + 1; I(m) = r; J(m) = c; V(m) = v;
        end
    end
    function stamp(a, b, y)
        put(a, a, y); put(b, b, y); put(a, b, -y); put(b, a, -y);
    end
    function bput(r, c, s, q)
        if r > 0 && c > 0
            mb = mb + 1; bI(mb) = r; bJ(mb) = c; bs(mb) = s; bmap(mb) = q;
        end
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
            bk(end + 1, 1) = e.ch; bron(end + 1, 1) = e.ron; q = numel(bk); %#ok<AGROW>
            bput(e.a, e.a, 1, q); bput(e.b, e.b, 1, q); bput(e.a, e.b, -1, q); bput(e.b, e.a, -1, q);
        case 'mutual'
            Z = e.R + 1i * w * e.L; Y = inv(Z);
            mm = numel(e.a);
            for p = 1:mm
                for q = 1:mm
                    put(e.a(p), e.a(q), Y(p, q)); put(e.b(p), e.b(q), Y(p, q));
                    put(e.a(p), e.b(q), -Y(p, q)); put(e.b(p), e.a(q), -Y(p, q));
                end
            end
        case {'vsrc', 'imeas'}
            xi = xi + 1;
            put(e.a, xi, 1); put(e.b, xi, -1); put(xi, e.a, 1); put(xi, e.b, -1);
            if strcmp(e.type, 'vsrc'), vrow(end + 1) = xi; vch(end + 1) = e.ch; else, meas(e.ch) = xi; end %#ok<AGROW>
        case 'isrc'
            ich(end + 1) = e.ch; ia(end + 1) = e.a; ib(end + 1) = e.b; %#ok<AGROW>
        case 'xf'
            xi = xi + 1; nr = e.v2 / e.v1;
            a2 = gf(e, 'a2'); b2 = gf(e, 'b2');
            put(e.b, xi, 1); put(b2, xi, -1);
            put(e.a, xi, -nr); put(a2, xi, nr);
            put(xi, e.b, 1); put(xi, b2, -1); put(xi, e.a, -nr); put(xi, a2, nr);
    end
end
S = struct('n', n, 'nt', nt, 'I', I(1:m), 'J', J(1:m), 'S', V(1:m), ...
    'bI', bI(1:mb), 'bJ', bJ(1:mb), 'bsign', bs(1:mb), 'bmap', bmap(1:mb), 'bk', bk, 'bron', bron, ...
    'bg_open', 1e-6, 'vrow', vrow(:), 'vch', vch(:), 'ich', ich(:), 'ia', ia(:), 'ib', ib(:), 'meas', meas);
end

function v = gf(e, f)
if isfield(e, f), v = e.(f); else, v = 0; end
end
