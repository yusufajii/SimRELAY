function C = poc_study(net, sc, opt)
%POC_STUDY Short-circuit study of one operating state, as a central unit computes it.
%   C = poc_study(net, sc) takes the operating state of the scenario SC (DER units, load level,
%   islanded or not; its faults are ignored) and returns the currents every protection point sees
%     C.load(j, :)        [largest phase current, 3I0] at load (A RMS)
%     C.f(k)              bolted fault k: bus, type ('LLL' or 'LG' on phase a), path (protection
%                         points from the source to the fault, primary last) and I(j, :) as above
%   with the DERs at their prefault operating point: SG and GFM as E behind their impedance
%   (GFM limited to imax), GFL as a current source following its FRT rule (reactive priority,
%   imax), solved by fixed-point iteration on the independent nodal solver (poc_nodal).
%   opt.load_only = true skips the faults; opt.rf_lg lists the fault resistances of the LG faults
%   (default 0: bolted only; DS-1 also studies 20 ohm, the low end of the fault currents).
if nargin < 3, opt = struct(); end
load_only = isfield(opt, 'load_only') && opt.load_only;
rf_lg = 0; if isfield(opt, 'rf_lg'), rf_lg = opt.rf_lg; end
buses = {net.buses.name};
buses = buses(~strcmp(buses, '800'));
f = struct('bus', {}, 'type', {}, 'phases', {}, 'rf', {}, 't_on', {}, 't_off', {});
if ~load_only
    for b = 1:numel(buses)
        f(end + 1) = struct('bus', buses{b}, 'type', 'LLL', 'phases', 'abc', 'rf', 0, 't_on', 0, 't_off', inf); %#ok<AGROW>
        for r = rf_lg
            f(end + 1) = struct('bus', buses{b}, 'type', 'LG', 'phases', 'a', 'rf', r, 't_on', 0, 't_off', inf); %#ok<AGROW>
        end
    end
end
sc.faults = f; sc.duts = struct('id', {}, 'fcn', {}, 'ied', {}, 'params', {});
cfg = sr2_netlist(net, sc);
S = poc_nodal('sys', cfg);
nI = numel(cfg.ieds); nD = numel(cfg.ders);
a = exp(2i * pi / 3); A = [1 1 1; 1 a^2 a; 1 a a^2]; Ainv = inv(A); POS = [1; a^2; a];
island = sc.t_island == 0;
brk0 = zeros(cfg.n_brk, 1);
for k = 1:numel(cfg.elements)
    e = cfg.elements{k}; if strcmp(e.type, 'brk'), brk0(e.ch) = e.init; end
end
if island, brk0(cfg.sub.brk) = 0; end
vs = zeros(cfg.n_v, 1); is = zeros(cfg.n_i, 1);
if ~island, vs(cfg.sub.src) = cfg.sub.E * POS; end

% ---------------------------------------------------------------- prefault operating point
F0 = poc_nodal('factor', S, brk0);
E = cell(1, nD); I1 = zeros(1, nD);
for j = 1:nD
    d = cfg.ders{j};
    if island && d.code ~= 2, E{j} = 1.03 * d.vbase; else, E{j} = d.vbase; end
end
for it = 1:12
    [vs, is] = sources(cfg, vs, is, E, I1, POS, A);
    r = poc_nodal('solve', S, F0, vs, is); V = r{1}; Im = r{2};
    for j = 1:nD
        d = cfg.ders{j};
        v = Ainv * V(d.vnodes(:)); V1 = v(2);
        Sd = complex(d.p_set, d.q_set) * d.S;
        if island && d.code ~= 2, continue; end             % grid-forming swing source of the island
        Ij = conj(Sd / (3 * V1));
        if d.code == 2, I1(j) = Ij; else, E{j} = V1 + d.z1 * Ij; end
    end
end
C.load = meas(cfg, Im);
C.E = E; C.I1 = I1;
C.ieds = cellfun(@(x) x.id, cfg.ieds, 'UniformOutput', false);
C.f = struct('bus', {}, 'type', {}, 'rf', {}, 'path', {}, 'I', {});
if load_only, return; end

% ---------------------------------------------------------------- faults
par = containers.Map();
for b = net.branches, par(b.to) = b.from; end
for k = 1:numel(cfg.faults)
    x = cfg.faults{k};
    brk = brk0; brk(x.brk) = 1;
    Fk = poc_nodal('factor', S, brk);
    Ek = E; Ik = I1; lim = false(1, nD); Il = zeros(3, nD);
    for it = 1:8
        [vsk, isk] = sources(cfg, vs, is, Ek, Ik, POS, A);
        for j = 1:nD
            d = cfg.ders{j};
            if d.code == 3 && lim(j), vsk(d.vsrc) = Vd_of(V, d) + d.z1 * Il(:, j); end
        end
        r = poc_nodal('solve', S, Fk, vsk, isk); V = r{1}; Im = r{2};
        ch = false;
        for j = 1:nD
            d = cfg.ders{j};
            Vd = V(d.vnodes(:)); v = Ainv * Vd; V1 = v(2);
            switch d.code
                case 2                                          % GFL: FRT rule of sr2_step gfl_target
                    Ik(j) = gfl_current(d, V1);
                case 3                                          % GFM: current limit
                    Iout = -Im(d.meas(:));
                    mm = max(abs(Iout)) / (d.imax * d.Ibase);
                    if mm > 1, lim(j) = true; Il(:, j) = Iout / mm; ch = true; end
            end
        end
        if it > 3 && ~ch && all(arrayfun(@(j) cfg.ders{j}.code ~= 2, 1:nD)), break; end
    end
    up = {}; b = x.bus;
    while isKey(par, b)
        p = par(b);
        jj = find(strcmp({net.ieds.from}, p) & strcmp({net.ieds.to}, b), 1);
        if ~isempty(jj), up{end + 1} = net.ieds(jj).id; end %#ok<AGROW>
        b = p;
    end
    C.f(end + 1) = struct('bus', x.bus, 'type', x.type, 'rf', x.rf, 'path', {fliplr(up)}, 'I', meas(cfg, Im));
end
end

function [vs, is] = sources(cfg, vs, is, E, I1, POS, A)
for j = 1:numel(cfg.ders)
    d = cfg.ders{j};
    if d.code == 2, is(d.isrc) = A * [0; I1(j); 0];
    else, vs(d.vsrc) = E{j} * POS;
    end
end
end

function v = Vd_of(V, d)
v = V(d.vnodes(:));
end

function I1 = gfl_current(d, V1)
v1pu = abs(V1) / d.vbase;
if abs(V1) > 1e-3 * d.vbase, ang = angle(V1); else, ang = 0; end
P = d.p_set;
if v1pu >= 0.9
    ip = P / max(v1pu, 0.5); iq = -d.q_set / max(v1pu, 0.5);
elseif ~d.frt_q
    ip = min(P / max(v1pu, 0.05), d.imax); iq = 0;
else
    iqm = min(d.imax, d.kq * (0.9 - v1pu) + max(d.q_set, 0));
    ip = min(P / max(v1pu, 0.05), sqrt(max(d.imax ^ 2 - iqm ^ 2, 0)));
    iq = -iqm;
end
mag = hypot(ip, iq);
if mag > d.imax, ip = ip * d.imax / mag; iq = iq * d.imax / mag; end
I1 = complex(ip, iq) * d.Ibase * exp(1i * ang);
end

function M = meas(cfg, Im)
nI = numel(cfg.ieds); M = zeros(nI, 2);
for j = 1:nI
    ch = cfg.ieds{j}.meas;
    I = zeros(3, 1); I(ch > 0) = Im(ch(ch > 0));
    M(j, :) = [max(abs(I)), abs(sum(I))];
end
end
