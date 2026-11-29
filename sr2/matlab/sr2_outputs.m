function y = sr2_outputs(cfg, st)
%SR2_OUTPUTS Pack the plant state into the step output vector.
%   y = [breaker states; real(V cmd); imag(V cmd); real(I cmd); imag(I cmd)], phasors in peak values.
pk = sqrt(2);
brk = zeros(cfg.n_brk, 1); vc = zeros(cfg.n_v, 1); ic = zeros(cfg.n_i, 1);
for j = 1:numel(cfg.ieds), brk(cfg.ieds{j}.cb) = st.cb(j); end
brk(cfg.sub.brk) = st.sub;
for f = 1:numel(cfg.faults), brk(cfg.faults{f}.brk) = double(st.fault_on(f)); end
vc(cfg.sub.src) = pk * cfg.sub.E * st.POS;
for j = 1:numel(cfg.ders)
    d = cfg.ders{j}; s = st.der(j);
    brk(d.brk) = double(s.online);
    if d.code == 2, ic(d.isrc) = pk * s.Iinj; else, vc(d.vsrc) = pk * s.Eeff; end
end
y = [brk; real(vc); imag(vc); real(ic); imag(ic)];
end
