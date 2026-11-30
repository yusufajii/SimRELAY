function d = sr2_der_defaults(u, net)
%SR2_DER_DEFAULTS Complete one DER definition of a scenario with the SimRELAY default parameters.
%   d = sr2_der_defaults(u, net) fills every missing field of the DER U (id, bus, type 'SG',
%   'GFL' or 'GFM', kva, ...) and adds the per-unit bases at its bus. The models are the
%   SimRELAY 1 models (engine/der.py, matlab/sr34_ctrl.m) with the cycle-based constants
%   expressed at the network frequency:
%     SG  : voltage E'' behind X(t) decaying X'' to X' to Xd (IEC 60909 style), constant excitation
%     GFL : current source, PLL on the positive-sequence voltage, first-order lag of one cycle,
%           fault ride-through with reactive current priority (IEEE 2800), current limit
%     GFM : voltage source behind a virtual impedance with a current limit
%   Ride-through and anti-islanding follow IEEE 1547-2018 category III (simplified).
%   trip_at >= 0 disconnects the DER at that time; connect_at >= 0 keeps it out of service until
%   that time and then closes its interface breaker (condition change of the adaptability tests).
T = struct('SG', 1, 'GFL', 2, 'GFM', 3);
dflt = struct('id', 'DER1', 'bus', '840', 'type', 'SG', 'kva', 500, 'p_pu', 1.0, 'q_pu', 0.0, ...
    'online', true, 'xfmr', net.opts.der_xfmr, 'ztx_r', 0.01, 'ztx_x', 0.06, 'trip_at', -1, 'connect_at', -1, ...
    'xdpp', 0.15, 'xdp', 0.25, 'xd', 1.0, 'tdpp', 0.03, 'tdp', 0.6, 'ra', 0.01, 'H', 1.0, ...
    'imax', [], 'frt_q', true, 'kq', 2.0, 'neg_seq', false, 'k2', 2.0, 'mc', false, 'mc_v', 0.5, ...
    'tau', 1 / net.f0, 'rv', 0.02, 'xv', 0.15, 'pv', true, 'irr', [0 1000], ...
    'uv1', [0.88 21.0], 'uv2', [0.50 2.0], 't_anti_island', 2.0);
f = fieldnames(dflt);
for k = 1:numel(f)
    if ~isfield(u, f{k}) || isempty(u.(f{k})), u.(f{k}) = dflt.(f{k}); end
end
d = u;
if d.connect_at >= 0, d.online = false; end      % connects during the run: interface breaker open until then
if isempty(d.imax), if strcmp(d.type, 'GFM'), d.imax = 1.3; else, d.imax = 1.2; end, end
bi = find(strcmp({net.buses.name}, d.bus));
d.code = T.(d.type);
d.vbase = net.buses(bi).vbase;
d.S = d.kva * 1e3;
d.Zbase = 3 * d.vbase ^ 2 / max(d.S, 1);
d.Ibase = d.S / (3 * d.vbase);
d.p_set = d.p_pu; d.q_set = d.q_pu;
d.ztx = complex(d.ztx_r, d.ztx_x) * d.Zbase;
switch d.type
    case 'SG',  d.z1 = complex(d.ra, d.xdpp) * d.Zbase + d.ztx;
    case 'GFM', d.z1 = complex(d.rv, d.xv) * d.Zbase + d.ztx;
    otherwise,  d.z1 = 0;
end
d.pv = d.pv && ~strcmp(d.type, 'SG');
end
