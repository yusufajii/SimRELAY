function [frame, s] = sr2_mu(s, mu, Iabc, Vabc, t, dt, f0)
%SR2_MU Merging unit: Sampled Values synthesised from the phasor solution (IEC 61850-9-2 LE fields).
%   [frame, s] = sr2_mu(s, mu, Iabc, Vabc, t, dt, f0) returns the SV samples of one solver step
%   that ends at time t (seconds, app time). Iabc and Vabc are the RMS phasors of the three
%   phase currents (A) and phase-to-ground voltages (V) at the protection point at time t; the
%   merging unit state s keeps the phasors of the previous step and the sample counter.
%
%   Each sample k of the step has the time t_k and the instantaneous value
%       x(t_k) = sqrt(2) * Re( X(t_k) * exp(j 2 pi f0 t_k) )
%   where X(t_k) is the phasor interpolated linearly between the previous and the current step
%   (mu.interp) or the current phasor. The residual channels are the sums of the three phases
%   (I_N = 3 I0, V_N = 3 V0), as in 9-2 LE. Values are quantised to the 9-2 LE resolution (1 mA,
%   10 mV) and stored as integers, so the device under test sees what a real subscriber decodes.
%
%   Limits of this synthesis (recorded in the model card): the waveform carries the fundamental
%   only, with no DC offset, harmonics, CT saturation or travelling-wave content; fast changes
%   inside one solver step appear as the linear interpolation of the phasor.
%
%   frame fields: svID, smpCnt (1 x n, 0..fs-1), t (1 x n), I (4 x n int32, mA), V (4 x n int32,
%   10 mV units), q (validity, 0 good), smpSynch, n.
fs = mu.spc * f0;                       % samples per second (4000 at 50 Hz)
n = round(fs * dt);                     % samples per solver step (4 at dt = 1 ms)
if abs(n - fs * dt) > 1e-9
    error('sr2_mu:step', 'The solver step must hold a whole number of samples (fs*dt = %g).', fs * dt);
end
if isempty(s.Iprev), s.Iprev = Iabc; s.Vprev = Vabc; end
tk = t - dt + (1:n) / fs;               % sample times inside the step, the last one at t
w = 2 * pi * f0;
I4 = zeros(4, n); V4 = zeros(4, n);
for k = 1:n
    if mu.interp
        a = k / n;
        Ik = s.Iprev + a * (Iabc - s.Iprev); Vk = s.Vprev + a * (Vabc - s.Vprev);
    else
        Ik = Iabc; Vk = Vabc;
    end
    rot = exp(1i * w * tk(k));
    i3 = sqrt(2) * real(Ik * rot); v3 = sqrt(2) * real(Vk * rot);
    I4(:, k) = [i3; sum(i3)]; V4(:, k) = [v3; sum(v3)];
end
if mu.noise_i > 0, I4(1:3, :) = I4(1:3, :) + mu.noise_i * randn(s.rs, 3, n); I4(4, :) = sum(I4(1:3, :), 1); end
if mu.noise_v > 0, V4(1:3, :) = V4(1:3, :) + mu.noise_v * randn(s.rs, 3, n); V4(4, :) = sum(V4(1:3, :), 1); end
cnt = mod(s.smpCnt + (0:n - 1), round(fs));
s.smpCnt = mod(s.smpCnt + n, round(fs));
s.Iprev = Iabc; s.Vprev = Vabc;
frame = struct('svID', s.svID, 'smpCnt', cnt, 't', tk, ...
    'I', int32(round(I4 / mu.lsb_i)), 'V', int32(round(V4 / mu.lsb_v)), ...
    'q', zeros(1, n, 'uint32'), 'smpSynch', mu.smp_synch, 'n', n);
end
