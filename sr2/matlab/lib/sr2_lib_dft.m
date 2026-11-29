function [st, re, im] = sr2_lib_dft(st, x)
%SR2_LIB_DFT Recursive (sliding) one-cycle DFT of one sample per channel, written for FPGA.
%   st = sr2_lib_dft_init(N, nch) prepares the filter for N samples per cycle and nch channels.
%   [st, re, im] = sr2_lib_dft(st, x) takes one new sample of every channel (column vector x,
%   in the SV units) and returns the real and imaginary parts of the fundamental, scaled so that
%   the RMS phasor is (re + j im) * st.k with st.k = sqrt(2) / N.
%
%   Each channel keeps the last N samples in a ring buffer and the running sums
%       re = sum x_n cos(2 pi n / N),  im = -sum x_n sin(2 pi n / N)
%   updated with the difference between the new sample and the sample it replaces, using
%   fixed tables of N cosine and sine values. Only additions, multiplications and table reads,
%   with fixed sizes and no toolbox calls, so the same code maps to fixed-point FPGA logic
%   (in fixed point the sums are exact; in double precision they drift by rounding only).
%   The magnitude is compared as re^2 + im^2 to avoid a square root.
p = st.p;
d = x - st.buf(:, p);
st.buf(:, p) = x;
st.re = st.re + d * st.cosT(p);
st.im = st.im - d * st.sinT(p);
p = p + 1;
if p > st.N, p = 1; end
st.p = p;
st.n = min(st.n + 1, st.N);
re = st.re; im = st.im;
end
