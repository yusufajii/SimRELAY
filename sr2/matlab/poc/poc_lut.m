function [out, aux] = poc_lut(cmd, varargin)
%POC_LUT Look-up table schemes of the PoC, built offline from DS-1 settings.
%   LUT-1 (Tier II, the relays choose their group): DS-1 settings of a training grid of operating
%   states (13 DER fleets x 7 penetrations x 3 load levels, plus no DER). Every relay has its own K
%   setting groups, as an IEC 61850 IED does: its own six settings over the training states are
%   clustered with k-means, and each group is the medoid of a cluster (the relay's DS-1 settings of
%   one training state). Every relay holds its K groups and the table (state features, group). It
%   takes the nearest training state to the state vector it receives (DER output per site and
%   technology, load level, substation breaker) and activates the group of that state.
%   LUT-2 (Tier III, the central unit interpolates): DS-1 settings at the nodes of a coarse grid per
%   DER fleet (load 40 % and 100 %, penetration 0, 50, 100 and 150 %; islands 20, 70, 120 %),
%   bilinear interpolation of every pickup and TMS at the present load and penetration.
%     poc_lut('build1', net, Sb, K)   build and save LUT-1 (<root>/poc/sr2/lut1.mat)
%     poc_lut('build2', net, Sb)      build and save LUT-2 (<root>/poc/sr2/lut2.mat)
%     S = poc_lut('select1', c)       settings LUT-1 gives the case c (poc/cases.json entry)
%     S = poc_lut('select2', c)       settings LUT-2 gives the case c
persistent L1c L2c
aux = [];
root = fileparts(fileparts(fileparts(fileparts(mfilename('fullpath')))));
LOADS = {'min_siang', 'menengah', 'puncak_malam'}; LPU = [0.40 0.70 1.00];
FLEETS = {};
for s = {'806', '828', '840', '848', 'B03'}, FLEETS = [FLEETS, {['SG@' s{1}], ['IBR-GFL@' s{1}]}]; end %#ok<AGROW>
FLEETS = [FLEETS, {'ISL@806', 'ISL@840', 'ISL@848'}];
switch cmd
    case 'build1'
        [net, Sb, K] = varargin{:};
        PENS = [20 40 60 80 90 100 120];
        st = struct('fleet', {}, 'pen', {}, 'load', {});
        for L = LOADS, st(end + 1) = struct('fleet', 'none', 'pen', 0, 'load', L{1}); end %#ok<AGROW>
        for f = FLEETS, for p = PENS, for L = LOADS, st(end + 1) = struct('fleet', f{1}, 'pen', p, 'load', L{1}); end, end, end %#ok<AGROW>
        n = numel(st);
        cf = fullfile(root, 'poc', 'sr2', 'lut1_train.mat');
        if exist(cf, 'file'), Lc = load(cf); X = Lc.X; SS = Lc.SS;
        else
            X = []; SS = cell(1, n);
            for k = 1:n
                SS{k} = ds1_of(net, Sb, st(k));
                X(k, :) = svec(SS{k}); %#ok<AGROW>
                if mod(k, 20) == 0, fprintf('[lut1] %d/%d\n', k, n); end
            end
            save(cf, 'X', 'SS', 'st');
        end
        nI = numel(SS{1}); lab = zeros(n, nI); G = cell(nI, K); med = zeros(nI, K);
        for j = 1:nI                                   % groups of each relay from its own settings
            Xj = X(:, 6 * (j - 1) + (1:6));
            Z = (Xj - mean(Xj, 1)) ./ max(std(Xj, 0, 1), 1e-9);
            [lab(:, j), med(j, :)] = kmeans_lloyd(Z, K, 20, 7);
            for q = 1:K, G{j, q} = SS{med(j, q)}(j); end
        end
        F = zeros(n, numel(feat(st(1), LOADS, LPU))); for k = 1:n, F(k, :) = feat(st(k), LOADS, LPU); end
        L1 = struct('states', st, 'F', F, 'label', lab, 'groups', {G}, 'medoid', med, 'K', K, 'X', X); %#ok<NASGU>
        save(fullfile(root, 'poc', 'sr2', 'lut1.mat'), 'L1');
        out = lab;
    case 'build2'
        [net, Sb] = varargin{:};
        LG = {'min_siang', 'puncak_malam'};
        T = struct();
        for f = [{'none'}, FLEETS]
            if strcmp(f{1}, 'none'), P = 0; elseif startsWith(f{1}, 'ISL'), P = [20 70 120]; else, P = [0 50 100 150]; end
            nodes = cell(numel(LG), numel(P));
            for a = 1:numel(LG)
                for b = 1:numel(P)
                    fl = f{1}; if P(b) == 0, fl = 'none'; end
                    nodes{a, b} = svec(ds1_of(net, Sb, struct('fleet', fl, 'pen', P(b), 'load', LG{a})));
                end
            end
            T.(matlab.lang.makeValidName(f{1})) = struct('pens', P, 'loads', [0.40 1.00], 'nodes', {nodes});
            fprintf('[lut2] %s\n', f{1});
        end
        L2 = struct('T', T, 'template', Sb); %#ok<NASGU>
        save(fullfile(root, 'poc', 'sr2', 'lut2.mat'), 'L2');
        out = T;
    case 'select1'
        c = varargin{1};
        if isempty(L1c), L = load(fullfile(root, 'poc', 'sr2', 'lut1.mat')); L1c = L.L1; end
        x = feat(struct('fleet', c.fleet, 'pen', c.pen, 'load', c.load), LOADS, LPU);
        [~, k] = min(sum((L1c.F - x) .^ 2, 2));
        out = L1c.groups{1, 1}([]);
        for j = 1:size(L1c.groups, 1), out(j) = L1c.groups{j, L1c.label(k, j)}; out(j).tt = false; end
        aux = L1c.label(k, :);                      % setting group each relay activates
    case 'select2'
        c = varargin{1};
        if isempty(L2c), L = load(fullfile(root, 'poc', 'sr2', 'lut2.mat')); L2c = L.L2; end
        fl = c.fleet; if c.pen == 0, fl = 'none'; end
        G = L2c.T.(matlab.lang.makeValidName(fl));
        lp = LPU(strcmp(LOADS, c.load));
        v = interp2grid(G, lp, c.pen);
        out = vset(L2c.template, v);
        for j = 1:numel(out), out(j).tt = true; end
end
end

% ------------------------------------------------------------------------ helpers
function S = ds1_of(net, Sb, s)
c = struct('poc_id', 'train', 'fleet', s.fleet, 'pen', s.pen, 'load', s.load, 'rf', 0, 'bus', '812', 'ftype', 'SLG');
sc = poc_scenario(c, Sb, 'III');
S = poc_settings('ds1', net, sc, Sb);
end

function v = svec(S)
% settings as one vector: per relay p51, n51, p50, n50, tms_p, tms_n
v = [];
for j = 1:numel(S), v = [v, S(j).p51, S(j).n51, S(j).p50, S(j).n50, S(j).tms_p, S(j).tms_n]; end %#ok<AGROW>
end

function S = vset(S, v)
for j = 1:numel(S)
    w = v(6 * (j - 1) + (1:6));
    S(j).p51 = round(w(1)); S(j).n51 = round(w(2)); S(j).p50 = round(w(3)); S(j).n50 = round(w(4));
    S(j).tms_p = ceil(w(5) * 100 - 1e-6) / 100; S(j).tms_n = ceil(w(6) * 100 - 1e-6) / 100;
end
end

function x = feat(s, LOADS, LPU)
% state vector the relays receive: DER output per site and technology (per unit of 1,769 kW),
% load level, substation breaker open (island)
sites = {'806', '828', '840', '848', 'B03', '824'}; techs = {'SG', 'GFL'};
x = zeros(1, numel(sites) * numel(techs) + 2);
if ~strcmp(s.fleet, 'none') && s.pen > 0
    p = split(s.fleet, '@'); tech = p{1}; bus = p{2}; P = s.pen / 100;
    if strcmp(tech, 'ISL')
        x(idx(sites, techs, '824', 'SG')) = 0.6 * P;            % grid-forming unit, in the SG column
        x(idx(sites, techs, bus, 'GFL')) = 0.4 * P;
        x(end) = 2;
    else
        if strcmp(tech, 'IBR-GFL'), tech = 'GFL'; end
        x(idx(sites, techs, bus, tech)) = P;
    end
end
x(end - 1) = LPU(strcmp(LOADS, s.load));
end

function k = idx(sites, techs, bus, tech)
k = (find(strcmp(sites, bus)) - 1) * numel(techs) + find(strcmp(techs, tech));
end

function v = interp2grid(G, lp, pen)
P = G.pens; L = G.loads;
pen = min(max(pen, P(1)), P(end)); lp = min(max(lp, L(1)), L(end));
b = find(P <= pen, 1, 'last'); if b == numel(P), b = b - 1; end
if isempty(b) || b < 1, b = 1; end
if numel(P) == 1, wp = 0; b2 = 1; else, b2 = b + 1; wp = (pen - P(b)) / (P(b2) - P(b)); end
wl = (lp - L(1)) / (L(2) - L(1));
v = (1 - wl) * ((1 - wp) * G.nodes{1, b} + wp * G.nodes{1, b2}) + wl * ((1 - wp) * G.nodes{2, b} + wp * G.nodes{2, b2});
end

function [lab, med] = kmeans_lloyd(Z, K, restarts, seed)
% k-means (Lloyd) with k-means++ starts, best of several restarts; medoid = member nearest its centre
rs = RandStream('mt19937ar', 'Seed', seed);
n = size(Z, 1); best = inf;
for r = 1:restarts
    c = Z(randi(rs, n), :);
    for q = 2:K
        d = min(pdist2_(Z, c), [], 2);
        p = cumsum(d .^ 2); p = p / p(end);
        c(q, :) = Z(find(rand(rs) <= p, 1), :);
    end
    for it = 1:100
        D = pdist2_(Z, c); [~, l] = min(D, [], 2);
        cn = c;
        for q = 1:K, if any(l == q), cn(q, :) = mean(Z(l == q, :), 1); end, end
        if max(abs(cn(:) - c(:))) < 1e-9, break; end
        c = cn;
    end
    D = pdist2_(Z, c); [dm, l] = min(D, [], 2); J = sum(dm .^ 2);
    if J < best, best = J; lab = l; cbest = c; end
end
med = zeros(1, K);
for q = 1:K
    m = find(lab == q);
    [~, i] = min(sum((Z(m, :) - cbest(q, :)) .^ 2, 2));
    med(q) = m(i);
end
end

function D = pdist2_(A, B)
D = sqrt(max(sum(A .^ 2, 2) + sum(B .^ 2, 2)' - 2 * A * B', 0));
end
