function mu = sr2_mu_defaults()
%SR2_MU_DEFAULTS Merging unit (Sampled Values publisher) settings, IEC 61850-9-2 LE profile.
%   One merging unit sits at every protection point (current transformers on the breaker side,
%   voltage transformers on the bus side) and publishes four currents and four voltages.
%   Decided with the user on 28 November 2026: SV are synthesised from the phasor solution as
%   equivalent data structures (no Ethernet frames), with the field names of 9-2 LE.
mu.spc = 80;                 % samples per nominal cycle (9-2 LE protection profile)
mu.lsb_i = 1e-3;             % current resolution, A per bit (9-2 LE: 1 mA)
mu.lsb_v = 1e-2;             % voltage resolution, V per bit (9-2 LE: 10 mV)
mu.noise_i = 0;              % measurement noise, standard deviation in A (0 = off)
mu.noise_v = 0;              % measurement noise, standard deviation in V (0 = off)
mu.interp = true;            % interpolate the phasor linearly between solver steps
mu.smp_synch = 1;            % 1 = globally synchronised (PTP), as in 9-2 LE
mu.seed = 1;                 % random seed of the noise
end
