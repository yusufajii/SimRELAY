function [S, rep] = poc_settings(kind, net, varargin)
%POC_SETTINGS OCR settings of the PoC schemes, one struct per protection point.
%   S = poc_settings('base', net, load_level)
%       Frozen conventional baseline, the rules of SimRELAY 1 (engine/settings.py) applied to the
%       20 kV network without DER at the given load level:
%         51P = max(1.5 I_load, 10 A), 51N = max(2 x 3I0_unbalance, 0.75 I_load, 6 A)
%         50 of the upstream relay of each pair = 1.25 x its current for a fault at the downstream relay
%         TMS from the downstream end: t_up >= t_down + 0.3 s for faults in the downstream zone,
%         minimum 0.05 (B1 0.10), IEC standard inverse
%   [S, rep] = poc_settings('ds1', net, sc, S_base)
%       DS-1: the central unit studies the present state of the network (poc_study: three-phase faults
%       and ground faults with Rf 0 and 20 ohm at every bus) and coordinates:
%         pickups from the load current, never below the load current without DER (the DERs may trip)
%         51 pickup raised above the current a relay sees for faults outside its path (DER backfeed)
%           when that keeps a 1.5 margin to the faults of its own zone
%         50 above 1.25 x the current for a fault at the downstream relay and above the backfeed
%         TMS: smallest values (fixed-point iteration from the minimum) that satisfy, by priority,
%           1. t_up >= t_down + CTI for consecutive relays on every fault path
%           2. t_r >= t_primary + CTI for relays outside the path that pick up (sympathetic trip),
%              as far as the speed requirement of r allows
%           3. speed requirement: the primary of every fault operates within 0.9 x max(2 t_ref,
%              t_ref + 0.2 s), t_ref being the baseline time without DER (the F-1 test)
%       rep lists the constraints that could not be met.
%   Fields of each setting: id, p51, tms_p, n51, tms_n, p50, n50, tt.
CTI = 0.30; TMS_MIN = 0.05; TMS_MAX = 1.5; T_INST = 0.02;
switch kind
    case 'base'
        lvl = varargin{1};
        sc = sr2_scenario('load_level', lvl);
        C = poc_study(net, sc);
        S = base_rules(net, C, CTI, TMS_MIN, T_INST);
        rep = struct('C', C);
    case 'ds1'
        [sc, Sb] = varargin{:};
        so = struct('rf_lg', [0 20]);                 % bolted and 20 ohm ground faults
        C = poc_study(net, sc, so);
        sc0 = sc; sc0.ders = sc0.ders([]);
        if sc.t_island == 0
            C0 = []; caps = [];
        else
            C0 = poc_study(net, sc0, so);
            caps = ref_caps(C0, Sb, T_INST);
        end
        [S, rep] = ds1_rules(net, C, C0, caps, Sb, CTI, TMS_MIN, TMS_MAX, T_INST);
        rep.C = C;
end
end

% ======================================================================== baseline
function S = base_rules(net, C, CTI, TMS_MIN, T_INST)
ids = C.ieds; nI = numel(ids);
S = repmat(struct('id', '', 'p51', 0, 'tms_p', TMS_MIN, 'n51', 0, 'tms_n', TMS_MIN, 'p50', 0, 'n50', 0, 'tt', false), 1, nI);
for j = 1:nI
    il = C.load(j, 1); i0 = C.load(j, 2);
    S(j).id = ids{j};
    S(j).p51 = max(round(1.5 * il + 0.5), 10);
    S(j).n51 = max([round(2 * i0 + 0.5), round(0.5 * 1.5 * il), 6]);
end
jB = find(strcmp(ids, 'B1')); S(jB).tms_p = 0.10; S(jB).tms_n = 0.10;
pairs = {'A2', 'A3'; 'A1', 'A2'; 'A1', 'L1'};
order = {'A3', 'L1', 'B1', 'A2', 'A1'};
for o = 1:numel(order)
    for q = 1:size(pairs, 1)
        u = pairs{q, 1}; d = pairs{q, 2};
        if ~strcmp(u, order{o}), continue; end
        ju = find(strcmp(ids, u)); jd = find(strcmp(ids, d));
        loc = net.ieds(strcmp({net.ieds.id}, d)).to;
        fP = C.f(strcmp({C.f.bus}, loc) & strcmp({C.f.type}, 'LLL'));
        fN = C.f(strcmp({C.f.bus}, loc) & strcmp({C.f.type}, 'LG'));
        S(ju).p50 = ceil(1.25 * fP.I(ju, 1));
        S(ju).n50 = ceil(1.25 * fN.I(ju, 2));
        zb = zone(net, d);
        for k = find(ismember({C.f.bus}, zb))
            f = C.f(k);
            for e = 1:2
                if e == 2 && ~strcmp(f.type, 'LG'), continue; end
                [pu_u, tm_u, ~] = el(S(ju), e); [pu_d, tm_d, i50d] = el(S(jd), e);
                Iu = f.I(ju, e); Id = f.I(jd, e);
                if Id <= pu_d || Iu <= pu_u, continue; end
                if i50d > 0 && Id > i50d, td = T_INST; else, td = tm_d * k1(Id / pu_d); end
                need = ceil(max((td + CTI) / k1(Iu / pu_u), TMS_MIN) * 100) / 100;
                if need > tm_u, S(ju) = set_tms(S(ju), e, need); end
            end
        end
    end
end
end

% ======================================================================== DS-1
function caps = ref_caps(C0, Sb, T_INST)
% upper bound on the primary time of every study fault: 0.9 x max(2 t_ref, t_ref + 0.2 s)
caps = nan(numel(C0.f), 2);
for k = 1:numel(C0.f)
    f = C0.f(k);
    for e = 1:2
        if e == 2 && ~strcmp(f.type, 'LG'), continue; end
        tr = NaN;
        for q = numel(f.path):-1:1
            j = find(strcmp(C0.ieds, f.path{q}));
            [pu, tm, i50] = el(Sb(j), e); I = f.I(j, e);
            if pu > 0 && I > pu
                if i50 > 0 && I > i50, tr = T_INST; else, tr = tm * k1(I / pu); end
                break
            end
        end
        if ~isnan(tr), caps(k, e) = 0.9 * max(2 * tr, tr + 0.2); end
    end
end
end

function [S, rep] = ds1_rules(net, C, C0, caps, Sb, CTI, TMS_MIN, TMS_MAX, T_INST)
ids = C.ieds; nI = numel(ids); nF = numel(C.f);
S = Sb;
rep = struct('raised', {{}}, 'violations', {{}}, 'symp_unmet', 0, 'speed_unmet', 0, 'iter', 0);
% ---- pickups
for j = 1:nI
    il = C.load(j, 1); i0 = C.load(j, 2);
    if ~isempty(C0), il = max(il, C0.load(j, 1)); i0 = max(i0, C0.load(j, 2)); end
    S(j).p51 = max(round(1.5 * il + 0.5), 10);
    S(j).n51 = max([round(2 * i0 + 0.5), round(0.5 * S(j).p51), 6]);
    S(j).tms_p = TMS_MIN; S(j).tms_n = TMS_MIN; S(j).p50 = 0; S(j).n50 = 0;
end
onpath = false(nF, nI); prim = zeros(nF, 1);
for k = 1:nF
    for q = 1:numel(C.f(k).path), onpath(k, strcmp(ids, C.f(k).path{q})) = true; end
    if ~isempty(C.f(k).path), prim(k) = find(strcmp(ids, C.f(k).path{end})); end
end
isLG = strcmp({C.f.type}, 'LG');
rev = zeros(nI, 2); zmin = inf(nI, 2);
for k = 1:nF
    for e = 1:2
        if e == 2 && ~isLG(k), continue; end
        for j = 1:nI
            I = C.f(k).I(j, e);
            if ~onpath(k, j), rev(j, e) = max(rev(j, e), I);
            elseif prim(k) == j, zmin(j, e) = min(zmin(j, e), I);
            end
        end
    end
end
for j = 1:nI
    for e = 1:2
        pu = el(S(j), e);
        if rev(j, e) <= pu, continue; end
        nw = ceil(1.1 * rev(j, e));
        if 1.5 * nw <= zmin(j, e)
            rep.raised{end + 1} = sprintf('%s %s %g to %g A', ids{j}, ename(e), pu, nw);
            S(j) = set_pu(S(j), e, nw);
        end
    end
end
% ---- instantaneous elements of the upstream relay of each pair
pairs = {'A2', 'A3'; 'A1', 'A2'; 'A1', 'L1'};
for q = 1:size(pairs, 1)
    ju = find(strcmp(ids, pairs{q, 1})); d = pairs{q, 2};
    loc = net.ieds(strcmp({net.ieds.id}, d)).to;
    for e = 1:2
        ks = find(strcmp({C.f.bus}, loc) & (e == 1 | isLG));
        Imax = 0; for k = ks, Imax = max(Imax, C.f(k).I(ju, e)); end
        v = ceil(max(1.25 * Imax, 1.1 * rev(ju, e)));
        if e == 1, S(ju).p50 = v; else, S(ju).n50 = v; end
    end
end
% ---- TMS: smallest values satisfying the constraints, by fixed-point iteration
T = TMS_MIN * ones(nI, 2);
kk = nan(nF, nI, 2); inst = false(nF, nI, 2);
for k = 1:nF
    for e = 1:2
        if e == 2 && ~isLG(k), continue; end
        for j = 1:nI
            [pu, ~, i50] = el(S(j), e); I = C.f(k).I(j, e);
            if pu > 0 && I > pu
                kk(k, j, e) = k1(I / pu); inst(k, j, e) = i50 > 0 && I > i50;
            end
        end
    end
end
% upper bound of each relay from the speed requirement of its own zone faults
Tup = TMS_MAX * ones(nI, 2);
if ~isempty(caps)
    for k = 1:nF
        for e = 1:2
            j = pfirst(k, e);
            if j == 0 || inst(k, j, e) || isnan(caps(k, e)), continue; end
            Tup(j, e) = min(Tup(j, e), caps(k, e) / kk(k, j, e));
        end
    end
end
for it = 1:200
    Tn = TMS_MIN * ones(nI, 2);
    for k = 1:nF
        for e = 1:2
            j = pfirst(k, e);
            if j == 0, continue; end
            tp = tim(k, j, e, T);
            seq = pick_seq(k, e);
            for q = 1:numel(seq) - 1
                u = seq(q); d = seq(q + 1);
                if inst(k, u, e), continue; end
                Tn(u, e) = max(Tn(u, e), (tim(k, d, e, T) + CTI) / kk(k, u, e));
            end
            for r = find(~onpath(k, :) & ~isnan(kk(k, :, e)))
                if inst(k, r, e), continue; end
                need = (tp + CTI) / kk(k, r, e);
                Tn(r, e) = max(Tn(r, e), min(need, Tup(r, e)));
            end
        end
    end
    Tn = min(Tn, TMS_MAX);
    if max(abs(Tn(:) - T(:))) < 1e-6, T = Tn; break; end
    T = Tn;
end
rep.iter = it; rep.rev = rev; rep.zmin = zmin; rep.Tup = Tup; rep.T = T;
T = ceil(T * 100 - 1e-6) / 100;
for j = 1:nI, S(j).tms_p = T(j, 1); S(j).tms_n = T(j, 2); end
% ---- what could not be met
for k = 1:nF
    for e = 1:2
        j = pfirst(k, e);
        if j == 0, continue; end
        tp = tim(k, j, e, T);
        seq = pick_seq(k, e);
        for q = 1:numel(seq) - 1
            u = seq(q); d = seq(q + 1);
            if inst(k, u, e) || tim(k, u, e, T) < tim(k, d, e, T) + CTI - 1e-3
                rep.violations{end + 1} = sprintf('coord %s %s %s: %s vs %s', C.f(k).bus, C.f(k).type, ename(e), ids{u}, ids{d});
            end
        end
        for r = find(~onpath(k, :) & ~isnan(kk(k, :, e)))
            if tim(k, r, e, T) < tp + CTI - 1e-3, rep.symp_unmet = rep.symp_unmet + 1; end
        end
        if ~isempty(caps) && ~isnan(caps(k, e)) && tp > caps(k, e) / 0.9 + 1e-3, rep.speed_unmet = rep.speed_unmet + 1; end
    end
end
    function j = pfirst(k, e)
        j = 0;
        if e == 2 && ~isLG(k), return; end
        p = C.f(k).path;
        for q = numel(p):-1:1
            jj = find(strcmp(ids, p{q}));
            if ~isnan(kk(k, jj, e)), j = jj; return; end
        end
    end
    function s = pick_seq(k, e)
        s = [];
        p = C.f(k).path;
        for q = 1:numel(p)
            jj = find(strcmp(ids, p{q}));
            if ~isnan(kk(k, jj, e)), s(end + 1) = jj; end %#ok<AGROW>
        end
    end
    function t = tim(k, j, e, TT)
        if inst(k, j, e), t = T_INST; else, t = TT(j, e) * kk(k, j, e); end
    end
end

% ======================================================================== helpers
function v = k1(M)
v = 0.14 / (M ^ 0.02 - 1);
end
function [pu, tms, i50] = el(s, e)
if e == 1, pu = s.p51; tms = s.tms_p; i50 = s.p50; else, pu = s.n51; tms = s.tms_n; i50 = s.n50; end
end
function s = set_tms(s, e, v)
if e == 1, s.tms_p = v; else, s.tms_n = v; end
end
function s = set_pu(s, e, v)
if e == 1, s.p51 = v; else, s.n51 = v; end
end
function n = ename(e)
if e == 1, n = '51P'; else, n = '51N'; end
end
function zb = zone(net, d)
m = net.ieds(strcmp({net.ieds.id}, d));
zb = downstream(net, m.to);
for o = net.ieds
    if ~strcmp(o.id, d) && ismember(o.from, zb), zb = setdiff(zb, downstream(net, o.to)); end
end
end
function b = downstream(net, root)
b = {root}; q = {root};
while ~isempty(q)
    x = q{1}; q(1) = [];
    ch = {net.branches(strcmp({net.branches.from}, x)).to};
    b = [b ch]; q = [q ch]; %#ok<AGROW>
end
end
