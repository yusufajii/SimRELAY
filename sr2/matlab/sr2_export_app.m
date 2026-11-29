function sr2_export_app(outdir)
%SR2_EXPORT_APP Write the network description the web app reads at start (outdir/topology.json).
%   Includes the converted network (sr2_topology at the peak load), the buses where DER and
%   faults can be placed, and the conversion model card.
if nargin < 1, outdir = fullfile(sr2_setup(), 'sr2', 'out'); end
if ~exist(outdir, 'dir'), mkdir(outdir); end
net = sr2_tune_taps(sr2_network());
T = sr2_topology(net);
T.der_buses = {net.buses(~strcmp({net.buses.name}, '800') & [net.buses.kv] > 10).name};
T.fault_buses = {net.buses.name};
fid = fopen(fullfile(outdir, 'topology.json'), 'w', 'n', 'UTF-8');
fwrite(fid, jsonencode(T), 'char'); fclose(fid);
end
