function o = sr2_network_defaults()
%SR2_NETWORK_DEFAULTS Conversion options of the SimRELAY 2 network (see sr2_network).
%   Values marked "decided" were agreed with the user on 28 November 2026; the others are
%   proposals recorded in the model card and may be changed here.
o.f0 = 50;                       % Hz, decided (DP-2)
o.kv = 20;                       % kV line to line, decided (DP-2)
o.rho = 100;                     % earth resistivity, ohm m (Kersting default)
o.neutral = false;               % three-wire lines, decided (PLN pattern)
o.three_phase_laterals = true;   % proposal: single-phase laterals become three-phase three-wire
o.delta_loads = true;            % proposal: loads phase to phase
o.xfm1_conn = 'Dyn1';            % proposal: XFM-1 as a distribution transformer
o.sub.mva = 30;                  % user GI design (EP4081)
o.sub.kv_hv = 150;
o.sub.uk_pct = 12.5;
o.sub.isc_hv_ka = 25;            % fault current at the 150 kV busbar
o.sub.xr_grid = 10;              % assumption
o.sub.xr_trafo = 30;             % assumption (typical for 30 MVA)
o.sub.z0_ratio = 1.0;            % Z0 / Z1 of the transformer (delta tertiary), assumption
o.sub.ngr_ohm = 40;              % decided: 40 ohm, overhead lines
o.sub.v_pu = 1.05;               % OLTC setpoint at the 20 kV busbar (SPLN upper limit +5 %), assumption
o.reg_target = [1.00 1.03];      % regulator band at the peak load (pu), assumption
o.der_xfmr = 'YgD';              % decided: DER interface transformer stays YgD
end
