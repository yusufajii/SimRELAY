function out = poc_run(cmd, varargin)
%POC_RUN Runner of the PoC milestone on SimRELAY 2 (static cases, poc/cases.json).
%   Schemes (relay core sr2_dut_ocr in every case, settings and tier per scheme):
%     BASE   frozen conventional settings (peak load, no DER), Tier I
%     DS-1   central short-circuit study and coordination of the present state, Tier III,
%            transfer trip to the paired DERs (III-6)
%     LUT-1  setting groups from offline clustering, chosen by the relay from the state vector, Tier II
%     LUT-2  settings interpolated over a load and DER grid by the central unit, Tier III, transfer trip
%   poc_run('case', id, scheme)         one case, returns the record (and saves it)
%   poc_run('batch', scheme, ids, nw)   cases ids (cell, {} for all) on nw parallel workers
%   Records: <root>/poc/sr2/runs/<scheme>/<poc_id>.json; anchors without DER are the BASE records
%   of the no-DER cases with the same load level, Rf, bus and fault type.
root = fileparts(fileparts(fileparts(fileparts(mfilename('fullpath')))));
switch cmd
    case 'case'
        [id, scheme] = varargin{:};
        cs = cases(root); c = cs(strcmp({cs.poc_id}, id));
        out = run_one(root, c, scheme);
    case 'anchor'                       % trip times of the no-DER anchor of case c (for poc_hunter)
        out = load_anchor(root, varargin{1});
    case 'batch'
        [scheme, ids, nw] = varargin{:};
        cs = cases(root);
        if ischar(ids) && strcmp(ids, 'anchors'), cs = cs([cs.pen] == 0);
        elseif ischar(ids) && strcmp(ids, 'der'), cs = cs([cs.pen] > 0);
        elseif ischar(ids) && strcmp(ids, 'poc'), cs = cs(startsWith({cs.poc_id}, 'PoC'));
        elseif ~isempty(ids), cs = cs(ismember({cs.poc_id}, ids)); end
        done = cellfun(@(x) exist(rec_file(root, scheme, x), 'file') == 2, {cs.poc_id});
        cs = cs(~done);
        % same model structure (DER placement and fault) next to each other: fewer rebuilds
        key = arrayfun(@(c) sprintf('%s|%s|%s', c.fleet, c.bus, c.ftype), cs, 'UniformOutput', false);
        [~, o] = sort(key); cs = cs(o);
        fprintf('[poc] %s: %d cases to run on %d workers\n', scheme, numel(cs), nw);
        if nw <= 1
            for k = 1:numel(cs), run_one(root, cs(k), scheme); end
        else
            p = gcp('nocreate');
            if isempty(p) || p.NumWorkers ~= nw, delete(p); parpool('local', nw); end
            here = fileparts(mfilename('fullpath'));
            spmd, addpath(here); sr2_setup(); warning('off', 'MATLAB:nearlySingularMatrix'); end
            % each worker takes a contiguous block, so it keeps its Simscape model across cases
            blk = cell(1, nw); n = numel(cs); e = round(linspace(0, n, nw + 1));
            for w = 1:nw, blk{w} = cs(e(w) + 1:e(w + 1)); end %#ok<NASGU>
            parfor w = 1:nw
                b = blk{w};
                for k = 1:numel(b), run_one(root, b(k), scheme); end
            end
        end
        out = numel(cs);
end
end

function rec = run_one(root, c, scheme)
persistent NET SB
if isempty(NET), NET = sr2_tune_taps(sr2_network()); end
fn = rec_file(root, scheme, c.poc_id);
if isempty(SB)
    f = fullfile(root, 'poc', 'sr2', 'settings_base.mat');
    if exist(f, 'file'), L = load(f); SB = L.S;
    else
        SB = poc_settings('base', NET, 'puncak_malam'); S = SB; %#ok<NASGU>
        if ~exist(fileparts(f), 'dir'), mkdir(fileparts(f)); end
        save(f, 'S');
    end
end
warning('off', 'MATLAB:nearlySingularMatrix'); warning('off', 'MATLAB:singularMatrix');
t0 = tic;
[S, tier, rep] = poc_scheme(scheme, c, NET, SB);    % same settings code as the app bridge (sr2_app_run)
t_set = toc(t0);
sc = poc_scenario(c, S, tier);
try
    R = sr2_run(sc, NET);
    anchor = load_anchor(root, c);
    H = poc_hunter(R, anchor);
    err = '';
catch ME
    H = struct('codes', {{'ERR'}}, 'sub', {{}}, 'info', {{}}, 'findings', [], 'confusion', [], 'trip', struct(), 'dependability', NaN, 'security', NaN, 'primary', '', 'backup', '');
    err = getReport(ME, 'basic'); R = struct('wall', NaN, 't_build', NaN);
end
rec = struct('poc_id', c.poc_id, 'scheme', scheme, 'tier', tier, 'stratum', c.stratum, 'fleet', c.fleet, 'pen', c.pen, ...
    'load', c.load, 'rf', c.rf, 'bus', c.bus, 'ftype', c.ftype, 'pou_codes', {c.baseline_codes}, ...
    'codes', {H.codes}, 'sub', {H.sub}, 'info', {H.info}, 'findings', H.findings, 'trip', H.trip, 'primary', H.primary, 'backup', H.backup, ...
    'confusion', H.confusion, 'dependability', H.dependability, 'security', H.security, ...
    'settings', S, 'rep', rep, 't_settings', t_set, 'wall', R.wall, 't_build', R.t_build, 'error', err);
d = fileparts(fn); if ~exist(d, 'dir'), mkdir(d); end
fid = fopen(fn, 'w'); fwrite(fid, jsonencode(rec), 'char'); fclose(fid);
fprintf('[poc] %s %s %-12s pen %3d %s %s: PoU %s  SR2 %s  (%.0f s)\n', scheme, c.poc_id, c.fleet, c.pen, c.bus, c.ftype, ...
    strjoin(codes_or_ok(c.baseline_codes), ','), strjoin(codes_or_ok(H.codes), ','), R.wall);
end

function a = load_anchor(root, c)
a = [];
if startsWith(c.fleet, 'ISL'), return; end
cs = cases(root);
k = find(arrayfun(@(x) x.pen == 0 && strcmp(x.load, c.load) && x.rf == c.rf && strcmp(x.bus, c.bus) && strcmp(x.ftype, c.ftype), cs), 1);
if isempty(k), return; end
fn = rec_file(root, 'BASE', cs(k).poc_id);
if ~exist(fn, 'file'), return; end
r = jsondecode(fileread(fn));
a = struct();
for x = fieldnames(r.trip)'
    t = r.trip.(x{1}).t;
    if ~isempty(t) && isfinite(t), a.(x{1}) = t; end
end
end

function c = codes_or_ok(x)
if isempty(x), c = {'OK'}; elseif ischar(x), c = {x}; else, c = cellstr(x); end
end

function fn = rec_file(root, scheme, id)
fn = fullfile(root, 'poc', 'sr2', 'runs', scheme, [id '.json']);
end

function cs = cases(root)
persistent CS
if isempty(CS)
    J = jsondecode(fileread(fullfile(root, 'poc', 'cases.json')));
    CS = J.cases;
    if iscell(CS), CS = [CS{:}]; end
    % anchors without DER that the 150 cases need and that are not among the A0 cases
    n = 0;
    for k = 1:numel(CS)
        c = CS(k);
        if c.pen == 0 || startsWith(c.fleet, 'ISL'), continue; end
        has = arrayfun(@(x) x.pen == 0 && strcmp(x.load, c.load) && x.rf == c.rf && strcmp(x.bus, c.bus) && strcmp(x.ftype, c.ftype), CS);
        if any(has), continue; end
        n = n + 1;
        a = c; a.poc_id = sprintf('ANC-%02d', n); a.stratum = 'ANC'; a.fleet = 'none'; a.tech = 'none'; a.site = 'none';
        a.pen = 0; a.baseline_codes = {}; a.pou_run = ''; a.pou_key = '';
        CS(end + 1) = a; %#ok<AGROW>
    end
end
cs = CS;
end
