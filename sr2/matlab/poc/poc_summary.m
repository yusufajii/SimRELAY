function T = poc_summary()
%POC_SUMMARY Tables of the PoC results (records of poc_run) for the presentation.
%   Writes <root>/poc/sr2/summary.md and <root>/poc/sr2/summary_cases.csv:
%     1. reproduction: failure codes of the PoU case (SimRELAY 1) against BASE on SimRELAY 2
%     2. per scheme: cases with each failure code, fixed and new failures against BASE,
%        dependability and security
%     3. per stratum: share of cases with a failure for every scheme
%   F-6 (sustained DER backfeed) is listed apart: it ends only when the DER disconnects.
root = fileparts(fileparts(fileparts(fileparts(mfilename('fullpath')))));
SCH = {'BASE', 'DS-1', 'DS-2', 'LUT-1', 'LUT-2'};
CODES = {'F-1', 'F-2', 'F-3', 'F-6', 'NT'};
R = struct();
for s = SCH
    d = fullfile(root, 'poc', 'sr2', 'runs', s{1});
    fs = dir(fullfile(d, '*.json'));
    m = containers.Map();
    for k = 1:numel(fs)
        r = jsondecode(fileread(fullfile(d, fs(k).name)));
        m(r.poc_id) = r;
    end
    R.(strrep(s{1}, '-', '_')) = m;
end
B = R.BASE;
ids = sort(B.keys);
ids = ids(~startsWith(ids, 'ANC'));
L = {};
L{end + 1} = '# PoC SimRELAY 2: hasil';
L{end + 1} = '';
L{end + 1} = sprintf('Kasus dengan rekaman BASE: %d dari 150. Kasus statis, gangguan pada t = 0,2 s, run 1,5 s.', numel(ids));
% ---- 1. reproduction
L{end + 1} = ''; L{end + 1} = '## 1. Reproduksi kegagalan PoU di SimRELAY 2 (BASE)'; L{end + 1} = '';
L{end + 1} = '| Strata | Kasus | Kode PoU muncul lagi | BASE gagal (tanpa F-6) | BASE OK |';
L{end + 1} = '|---|---|---|---|---|';
strata = {'F-1', 'F-2', 'F-3', 'NT', 'F-6', 'OK', 'A0'};
for q = 1:numel(strata)
    n = 0; same = 0; fail = 0; ok = 0;
    for k = 1:numel(ids)
        r = B(ids{k});
        if ~strcmp(r.stratum, strata{q}), continue; end
        n = n + 1;
        pc = cellstr_(r.pou_codes); bc = cellstr_(r.codes);
        if strcmp(strata{q}, 'OK') || strcmp(strata{q}, 'A0'), same = same + isempty(bc);
        else, same = same + any(strcmp(bc, strata{q}));
        end
        fail = fail + any(~strcmp(bc, 'F-6')); ok = ok + isempty(bc);
    end
    L{end + 1} = sprintf('| %s | %d | %d | %d | %d |', strata{q}, n, same, fail, ok); %#ok<AGROW>
end
% ---- 2. per scheme
L{end + 1} = ''; L{end + 1} = '## 2. Per skema (kasus yang punya rekaman BASE dan skema itu)'; L{end + 1} = '';
hdr = '| Skema | Tier | Kasus | Gagal (tanpa F-6) |'; sep = '|---|---|---|---|';
for c = CODES, hdr = [hdr ' ' c{1} ' |']; sep = [sep '---|']; end %#ok<AGROW>
hdr = [hdr ' F-3 near miss | Diperbaiki | Kegagalan baru | Dependability | Security |']; sep = [sep '---|---|---|---|---|'];
L{end + 1} = hdr; L{end + 1} = sep;
rows = {};
for s = SCH
    M = R.(strrep(s{1}, '-', '_'));
    n = 0; fail = 0; cnt = zeros(1, numel(CODES)); fixed = 0; newf = 0; dep = []; sec = []; tier = ''; nm = 0;
    for k = 1:numel(ids)
        if ~isKey(M, ids{k}), continue; end
        r = M(ids{k}); b = B(ids{k}); tier = r.tier;
        n = n + 1;
        rc = cellstr_(r.codes); bc = cellstr_(b.codes);
        rc6 = rc(~strcmp(rc, 'F-6')); bc6 = bc(~strcmp(bc, 'F-6'));
        fail = fail + ~isempty(rc6);
        for q = 1:numel(CODES), cnt(q) = cnt(q) + any(strcmp(rc, CODES{q})); end
        nm = nm + near_miss_only(r);
        fixed = fixed + numel(setdiff(bc6, rc6));
        newf = newf + numel(setdiff(rc6, bc6));
        dep(end + 1) = r.dependability; sec(end + 1) = r.security; %#ok<AGROW>
    end
    if n == 0, continue; end
    line = sprintf('| %s | %s | %d | %d (%.0f %%) |', s{1}, tier, n, fail, 100 * fail / n);
    for q = 1:numel(CODES), line = [line sprintf(' %d |', cnt(q))]; end %#ok<AGROW>
    line = [line sprintf(' %d | %d | %d | %.3f | %.3f |', nm, fixed, newf, mean(dep), mean(sec))]; %#ok<AGROW>
    L{end + 1} = line; %#ok<AGROW>
end
% ---- 3. per stratum
L{end + 1} = ''; L{end + 1} = '## 3. Kasus gagal (tanpa F-6) per strata'; L{end + 1} = '';
hdr = '| Strata |'; sep = '|---|';
for s = SCH, hdr = [hdr ' ' s{1} ' |']; sep = [sep '---|']; end %#ok<AGROW>
L{end + 1} = hdr; L{end + 1} = sep;
for q = 1:numel(strata)
    line = sprintf('| %s |', strata{q});
    for s = SCH
        M = R.(strrep(s{1}, '-', '_')); n = 0; f = 0;
        for k = 1:numel(ids)
            if ~isKey(M, ids{k}), continue; end
            r = M(ids{k});
            if ~strcmp(r.stratum, strata{q}), continue; end
            n = n + 1; rc = cellstr_(r.codes); f = f + any(~strcmp(rc, 'F-6'));
        end
        if n == 0, line = [line ' |']; else, line = [line sprintf(' %d/%d |', f, n)]; end %#ok<AGROW>
    end
    L{end + 1} = line; %#ok<AGROW>
end
fid = fopen(fullfile(root, 'poc', 'sr2', 'summary.md'), 'w', 'n', 'UTF-8');
fprintf(fid, '%s\n', L{:}); fclose(fid);
% ---- per case CSV
fid = fopen(fullfile(root, 'poc', 'sr2', 'summary_cases.csv'), 'w');
fprintf(fid, 'poc_id,stratum,fleet,pen,load,rf,bus,ftype,pou');
for s = SCH, fprintf(fid, ',%s', s{1}); end
fprintf(fid, '\n');
for k = 1:numel(ids)
    b = B(ids{k});
    fprintf(fid, '%s,%s,%s,%d,%s,%g,%s,%s,%s', b.poc_id, b.stratum, b.fleet, b.pen, b.load, b.rf, b.bus, b.ftype, j_(b.pou_codes));
    for s = SCH
        M = R.(strrep(s{1}, '-', '_'));
        if isKey(M, ids{k}), fprintf(fid, ',%s', j_(M(ids{k}).codes)); else, fprintf(fid, ','); end
    end
    fprintf(fid, '\n');
end
fclose(fid);
fprintf('%s\n', L{:});
T = L;
end

function v = near_miss_only(r)
% the case has F-3 findings and all of them are near misses (backup close to tripping, no wrong trip)
F = r.findings; v = false;
if isempty(F), return; end
if iscell(F), F = [F{:}]; end
f3 = F(strcmp({F.code}, 'F-3'));
v = ~isempty(f3) && all(contains({f3.text}, 'from tripping'));
end

function c = cellstr_(x)
if isempty(x), c = {}; elseif ischar(x), c = {x}; else, c = cellstr(x(:)'); end
end
function s = j_(x)
c = cellstr_(x); if isempty(c), s = 'OK'; else, s = strjoin(c, ' '); end
end
