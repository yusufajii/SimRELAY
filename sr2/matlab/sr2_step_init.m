function y0 = sr2_step_init(part, j)
%SR2_STEP_INIT Initial output of a Unit Delay of the model (values before the first step).
%   sr2_step_init('plant')    breakers, substation breaker, fault switches and source (stage 'plant')
%   sr2_step_init('der', j)   DER j: in service and its source command (stage 'der')
%   sr2_step_init('comm')     inbox and transfer trip: nothing delivered yet (stage 'comm')
global SR2 %#ok<GVMIS>
cfg = SR2; pk = sqrt(2);
switch part
    case 'plant'
        st = sr2_state0(cfg);
        E = pk * cfg.sub.E * st.POS;
        y0 = [st.cb(:); st.sub; zeros(numel(cfg.faults), 1); real(E); imag(E)];
    case 'der'
        a = exp(2i*pi/3); POS = [1; a^2; a];
        d = cfg.ders{j};
        if d.code == 2, x = zeros(3, 1); else, x = d.vbase * POS; end
        y0 = [double(logical(d.online)); real(pk * x); imag(pk * x)];
    case 'comm'
        LY = sr2_io_layout(cfg);
        y0 = zeros(LY.comm_len, 1);
end
end
