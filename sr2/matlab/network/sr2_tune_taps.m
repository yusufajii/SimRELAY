function [net, rep] = sr2_tune_taps(net, level)
%SR2_TUNE_TAPS Retune the regulator taps of the converted network for one load level.
%   [net, rep] = sr2_tune_taps(net) sets the taps of every regulator (one per phase, steps of
%   0.625 %, range -16 to +16) so that the voltage at its output bus lies in the band
%   net.opts.reg_target at the peak load, with no DER, using the independent nodal solution
%   (sr2_nodal). The taps stay fixed during a run, as in SimRELAY 1. rep lists the taps and the
%   regulated voltages; a line is added to net.log.
if nargin < 2, level = 'puncak_malam'; end
band = net.opts.reg_target; mid = mean(band);
ri = find(strcmp({net.branches.kind}, 'reg'));
sc = sr2_scenario('load_level', level);
for it = 1:30
    cfg = sr2_netlist(net, sc);
    V = sr2_nodal(cfg);
    changed = false;
    for r = ri
        b = net.branches(r);
        bi = find(strcmp(cfg.bus_ids, b.to));
        v = abs(V(cfg.bus_nodes(bi, :))) / net.buses(bi).vbase;
        for k = 1:3
            if v(k) < band(1) || v(k) > band(2)
                nt = max(min(b.taps(k) + round((mid - v(k)) / b.step), 16), -16);
                if nt ~= b.taps(k), b.taps(k) = nt; changed = true; end
            end
        end
        net.branches(r) = b;
    end
    if ~changed, break; end
end
rep = struct('id', {}, 'bus', {}, 'taps', {}, 'v_pu', {});
for r = ri
    b = net.branches(r); bi = find(strcmp(cfg.bus_ids, b.to));
    v = abs(V(cfg.bus_nodes(bi, :))) / net.buses(bi).vbase;
    rep(end + 1) = struct('id', b.id, 'bus', b.to, 'taps', b.taps, 'v_pu', v.'); %#ok<AGROW>
end
txt = strjoin(arrayfun(@(q) sprintf('%s taps %s (bus %s at %s pu)', q.id, mat2str(q.taps), q.bus, ...
    mat2str(round(q.v_pu, 3))), rep, 'UniformOutput', false), '; ');
net.log(end + 1, :) = {'Regulators', sprintf('Taps retuned at the %s load to keep the regulated bus in %.2f to %.2f pu: %s', ...
    level, band(1), band(2), txt), 'sr2_tune_taps (independent nodal solution)'};
end
