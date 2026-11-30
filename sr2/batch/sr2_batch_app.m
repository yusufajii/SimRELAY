function sr2_batch_app(manifest, nw)
%SR2_BATCH_APP Run app scenarios in parallel and store each one where the web app looks for it.
%   sr2_batch_app(manifest, nw) reads the manifest written by demo_run.py (rows: id, key, dir) and
%   runs every scenario dir/scenario.json with sr2_app_run on a pool of nw workers (default 2). Each
%   run writes result.json, wave.mat and wave.json in its folder (cache/sr2runs/<key>). A failed run
%   is reported and the others go on; demo_run.py runs only the folders without result.json again.
if nargin < 2, nw = 2; end
R = jsondecode(fileread(manifest)); if iscell(R), R = [R{:}]; end
root = fullfile(fileparts(fileparts(mfilename('fullpath'))), 'matlab');   % sr2/matlab
p = gcp('nocreate'); if isempty(p), parpool('local', nw); end
spmd, cd(root); sr2_setup(); addpath(fullfile(root, 'poc')); end
n = numel(R); ok = false(1, n);
parfor k = 1:n
    t0 = tic;
    try
        sr2_app_run([R(k).dir '/scenario.json'], R(k).dir, R(k).key);
        ok(k) = true;
        fprintf('[batch] %s done %.0f s\n', R(k).id, toc(t0));
    catch ME
        fprintf('[batch] %s ERROR %s\n', R(k).id, ME.message);
    end
end
fprintf('[batch] %d of %d ok\n', sum(ok), n);
end
