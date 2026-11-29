function poc_chain(schemes, nw)
%POC_CHAIN Run the algorithm batches of the PoC one after the other, then the summary and figure.
%   poc_chain({'DS-1', 'DS-2', 'LUT-1', 'LUT-2'}, 2)
warning('off', 'MATLAB:nearlySingularMatrix');
for s = schemes
    t0 = tic;
    n = poc_run('batch', s{1}, 'poc', nw);
    fprintf('[chain] %s: %d runs in %.0f min\n', s{1}, n, toc(t0) / 60);
    poc_summary(); poc_figure();
end
disp('CHAIN DONE')
end
