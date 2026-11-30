function cur = sr2_comm_sample(cfg, st, V, Im)
%SR2_COMM_SAMPLE Values of every signal of the communication model at its origin, for one step.
%   cur(k) is the value of cfg.cm.sigs(k) as its owner measures or holds it at the end of the step:
%     relay X   X.ST status code (1 breaker closed + 2 pickup + 4 trip), X.I largest phase current
%               (A), X.V lowest phase voltage at its VT (pu)
%     GW        CB-GI.ST substation breaker closed (1) or open (0)
%     DER d     d.ST in service (1) or not, d.P and d.Q at its terminals (kW, kvar)
%     bus V     lowest phase voltage of the bus (pu), measured by a DER gateway, a regulator
%               controller or an AMI meter
%     REG       tap position (mean of the phases, fixed during a run)
%     capacitor C.ST in service, C.Q output (kvar)
%     AMI meter aggregate load P at the bus (kW)
%     commands  setting group (commanded by the adaptation unit P, sr2_step; 1 without one), transfer trip and set-points
%               (0 unless the device under test publishes them)
%   V and Im are the RMS phasors of the step (node voltages, measured branch currents).
S = cfg.cm.sigs; cur = zeros(numel(S), 1);
bv = @(b) bus_v(cfg, V, b);
for k = 1:numel(S)
    s = S(k); r = s.ref;
    switch s.kind
        case 'ied_st'
            u = find(cellfun(@(m) ~isempty(m) && m(1) == r, st.dut_mu), 1);
            p = 0; tr = 0;
            if ~isempty(u), p = st.dut_pick(u); tr = st.dut_trip(u); end
            cur(k) = st.cb(r) + 2 * p + 4 * tr;
        case 'ied_i', cur(k) = max(abs(chan(Im, cfg.ieds{r}.meas)));
        case 'ied_v', cur(k) = min(abs(V(cfg.ieds{r}.vnodes(cfg.ieds{r}.vnodes > 0)))) / cfg.ieds{r}.vbase;
        case 'sub_st', cur(k) = st.sub;
        case 'der_st', cur(k) = st.der(r).online;
        case {'der_p', 'der_q'}
            d = cfg.ders{r};
            Sd = sum(chan(V, d.vnodes) .* conj(-chan(Im, d.meas))) / 1e3;
            if strcmp(s.kind, 'der_p'), cur(k) = real(Sd); else, cur(k) = imag(Sd); end
        case 'bus_v', cur(k) = bv(r);
        case 'const', cur(k) = r;
        case 'cap_st', cur(k) = cfg.caps_on(r);
        case 'cap_q'
            c = cfg.net_caps(r);
            cur(k) = cfg.caps_on(r) * sum(c.kvar) * bv(find(strcmp(cfg.bus_ids, c.bus), 1)) ^ 2;
        case 'ami_p'
            ld = cfg.net_loads(strcmp({cfg.net_loads.bus}, cfg.bus_ids{r}));
            cur(k) = sum(arrayfun(@(x) sum(x.P), ld)) * cfg.load_level * bv(r) ^ 2;
        case 'cmd_sg'
            cur(k) = 1;
            if isfield(st, 'ad'), cur(k) = st.ad.g; end    % setting group commanded by the adaptation unit P
        case 'cmd_tt'
            cur(k) = 0;
            if isfield(st, 'dut_tt'), cur(k) = st.dut_tt(r); end
        otherwise, cur(k) = 0;
    end
end
end

function v = bus_v(cfg, V, b)
n = cfg.bus_nodes(b, :); n = n(n > 0);
if isempty(n), v = NaN; return; end
v = min(abs(V(n)) ./ [cfg.nodes(n).vbase].');
end
function I = chan(Im, ch)
I = zeros(numel(ch), 1);
for q = 1:numel(ch), if ch(q) > 0, I(q) = Im(ch(q)); end, end
end
