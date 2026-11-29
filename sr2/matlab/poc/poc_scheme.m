function [S, tier, rep] = poc_scheme(scheme, c, net, Sb, sc)
%POC_SCHEME Settings of the OCR relays under one protection scheme of the PoC, for one case.
%   [S, tier, rep] = poc_scheme(scheme, c, net, Sb): c is a case of poc/cases.json (fleet, pen,
%   load, rf, bus, ftype), Sb the frozen BASE settings (poc_settings('base')). Used by poc_run and by
%   the app bridge (sr2_app_run), so both run the same settings.
%     BASE   frozen conventional settings (peak load, no DER), Tier I
%     DS-1   central short-circuit study and coordination of the present state, Tier III, transfer trip
%     DS-2   BASE settings plus local adaptation: measured load pickups, blocking over R-GOOSE, transfer trip
%     LUT-1  setting group chosen by each relay from the Tier II state vector
%     LUT-2  settings interpolated by the central unit over a load and DER grid, Tier III, transfer trip
%   sc (optional): scenario whose operating state DS-1 studies instead of the state of case c.
%   Every relay also gets S(j).group (active setting group) and S(j).note (report of the scheme for
%   its Relay Output Window); the relay prints both at the start of the run.
rep = struct();
switch scheme
    case 'BASE'
        S = Sb; tier = 'I';
        for j = 1:numel(S), S(j).group = 'BASE'; S(j).note = {'Frozen settings: peak load, no DER'}; end
    case 'DS-1'
        if nargin >= 5, sc0 = sc; else, sc0 = poc_scenario(c, Sb, 'III'); end
        [S, r] = poc_settings('ds1', net, sc0, Sb); tier = 'III';
        rep = rmfield(r, 'C');
        for j = 1:numel(S)
            S(j).tt = true; S(j).group = 'DS-1';
            id = S(j).id;
            nt = {sprintf('Central study of the present state: %d fault cases, %d iterations', numel(r.C.f), r.iter)};
            for q = 1:numel(r.raised)
                if startsWith(r.raised{q}, [id ' ']), nt{end + 1} = ['Raised ' r.raised{q}(numel(id) + 2:end)]; end %#ok<AGROW>
            end
            for q = 1:numel(r.violations)
                if contains(r.violations{q}, id), nt{end + 1} = ['Not met: ' r.violations{q}]; end %#ok<AGROW>
            end
            S(j).note = nt;
        end
    case 'DS-2'
        S = Sb; tier = 'III';
        for j = 1:numel(S)
            S(j).tt = true; S(j).learn = 0.1; S(j).blk = true; S(j).d50 = 0.04 * (S(j).p50 > 0 || S(j).n50 > 0);
            S(j).group = 'BASE'; S(j).note = {'Local adaptation: load measured until 0.1 s, 50 elements blocked by the downstream relay'};
        end
    case 'LUT-1'
        [S, grp] = poc_lut('select1', c); tier = 'II';
        L = load(fullfile(fileparts(fileparts(fileparts(fileparts(mfilename('fullpath'))))), 'poc', 'sr2', 'lut1.mat'));
        L1F = L.L1.F; K1 = L.L1.K;
        for j = 1:numel(S)
            S(j).group = sprintf('G%d', grp(j));
            S(j).note = {sprintf('Selected from the Tier II state vector: nearest of %d training states, %d groups', size(L1F, 1), K1)};
        end
    case 'LUT-2'
        S = poc_lut('select2', c); tier = 'III';
        for j = 1:numel(S)
            S(j).group = 'LUT-2'; S(j).note = {'Settings interpolated by the central unit (load, DER penetration)'};
        end
    otherwise, error('poc_scheme:scheme', 'Unknown scheme %s', scheme);
end
end
