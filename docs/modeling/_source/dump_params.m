% Dump the SimRELAY 2 model parameters to JSON for the modeling document.
root = 'C:/Users/Sir Ucup/Downloads/Simrelay 34/sr2/matlab';
addpath(genpath(root));
net = sr2_network();
[net, rep] = sr2_tune_taps(net);
P = struct();
P.opts = net.opts;
src = sr2_ieee34_source();
cf = {'300', '301', '302', '303', '304'};
for k = 1:numel(cf)
    Z50 = sr2_carson(src, cf{k}, 50, 'neutral', false, 'three_phase', any(strcmp(cf{k}, {'302','303','304'})));
    Z60n = sr2_carson(src, cf{k}, 60, 'neutral', true);
    P.zcfg.(['c' cf{k}]) = struct('re50', real(Z50), 'im50', imag(Z50), 're60', real(Z60n), 'im60', imag(Z60n));
end
P.nbus = numel(net.buses);
kinds = {net.branches.kind};
P.branch_kinds = unique(kinds);
for q = P.branch_kinds, P.nbranch.(q{1}) = sum(strcmp(kinds, q{1})); end
ri = find(strcmp(kinds, 'reg'));
for r = ri, P.regs.(net.branches(r).id) = net.branches(r).taps; end
P.log = net.log;
if isfield(net, 'sub'), P.sub = net.sub; end
fn = fieldnames(net);
P.net_fields = fn;
try
    S = poc_settings('base', net, 'puncak_malam');
    P.base = S;
catch e
    P.base_err = e.message;
end
txt = jsonencode(P, 'PrettyPrint', true);
fid = fopen('C:/Users/SIRUCU~1/AppData/Local/Temp/claude/s/687274113157/scratchpad/params.json', 'w');
fwrite(fid, txt); fclose(fid);
disp('done');
