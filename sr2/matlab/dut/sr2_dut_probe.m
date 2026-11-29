function [ds, pub] = sr2_dut_probe(ds, in, t, par)
%SR2_DUT_PROBE Environment test probe (not a protection algorithm).
%   Checks the device-under-test interface end to end: it subscribes to the Sampled Values of
%   one merging unit, estimates the phase current phasors with the library DFT (sr2_lib_dft) and
%   publishes a GOOSE dataset with a trip flag. The trip is set either when the largest phase
%   current stays above par.pickup (A, RMS) for par.delay seconds, or at the fixed time
%   par.t_trip (when given), which measures the timing of the GOOSE and breaker chain.
%
%   Interface of every device under test (the same one the DP-2 algorithms will use):
%     ds = fcn('init', par, info)            initial state; info.f0, info.spc, info.lsb_i, info.lsb_v
%     [ds, pub] = fcn(ds, in, t, par)        once per solver step; in.sv is a cell array of SV
%                                            frames delivered in this step (sr2_mu); in.goose,
%                                            in.rgoose, in.mms, in.iec104 and in.oracle are cell
%                                            arrays of the datasets of the communication tier that
%                                            arrived in this step (sr2_comm_step; fields ds, src,
%                                            sigs, v, ts, mask, q, info); pub is the dataset
%                                            published through the device's GOOSE control block
%                                            (pub.trip to the breaker, optional pub.TT transfer trip)
%   Optional state fields read by the environment after each call:
%     ds.out     cell array of text lines, shown in the Relay Output Window of the app
%     ds.pickup  true while a protection element is timing (relay record PICKUP / dropout)
%     ds.prog    progress of the running timer, 0 to 1 (playback of the relay state)
%     ds.t_trip  time of the trip decision (relay record TRIP)
if ischar(ds) && strcmp(ds, 'init')
    par = in; info = t;
    st.dft = sr2_lib_dft_init(info.spc, 3);
    st.lsb = info.lsb_i;
    st.thr = (par.pickup / st.lsb / st.dft.k) ^ 2;   % pickup as a squared DFT magnitude in SV units
    st.timer = 0; st.trip = false; st.t_trip = NaN; st.Ipk = 0;
    st.dt_s = 1 / (info.spc * info.f0);
    st.pickup = false; st.prog = 0; st.started = false;
    st.out = {};
    ds = st; pub = [];
    return
end
if ~ds.started
    ds.started = true;
    ds.out{end + 1} = sprintf('Environment test probe ready: pickup %s, definite time %.3f s, one-cycle DFT on %d samples per cycle', ...
        num2str(par.pickup, '%.1f A'), par.delay, ds.dft.N);
end
m2 = 0;
for f = 1:numel(in.sv)
    fr = in.sv{f};
    for k = 1:fr.n
        [ds.dft, re, im] = sr2_lib_dft(ds.dft, double(fr.I(1:3, k)));
        if ds.dft.n < ds.dft.N, continue; end         % one full cycle before the estimate is valid
        m2 = max(re .^ 2 + im .^ 2);
        ds.Ipk = max(ds.Ipk, sqrt(m2) * ds.dft.k * ds.lsb);
        if m2 > ds.thr
            ds.timer = ds.timer + ds.dt_s;
        else
            ds.timer = 0;
        end
        if ~ds.trip && ds.timer > 0 && ds.timer >= par.delay - 1e-12
            ds.trip = true; ds.t_trip = fr.t(k);
        end
    end
end
pk = ds.timer > 0 && ~ds.trip;
if pk && ~ds.pickup
    ds.out{end + 1} = sprintf('Pickup: largest phase current %.1f A above %.1f A', sqrt(m2) * ds.dft.k * ds.lsb, par.pickup);
elseif ~pk && ds.pickup && ~ds.trip
    ds.out{end + 1} = 'Dropout: current back below the pickup';
end
ds.pickup = pk;
ds.prog = min(ds.timer / max(par.delay, 1e-9), 1) * pk;
if ~ds.trip && isfield(par, 't_trip') && t >= par.t_trip - 1e-12
    ds.trip = true; ds.t_trip = t;
end
if ds.trip && ~isnan(ds.t_trip) && ~isfield(ds, 'said')
    ds.said = true;
    ds.out{end + 1} = sprintf('Trip decided at %.4f s; GOOSE trip published (largest current seen %.1f A)', ds.t_trip, ds.Ipk);
end
pub = struct('trip', ds.trip);
end
