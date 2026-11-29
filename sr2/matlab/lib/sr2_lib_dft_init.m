function st = sr2_lib_dft_init(N, nch)
%SR2_LIB_DFT_INIT State of the recursive one-cycle DFT (see sr2_lib_dft).
%   The cosine and sine tables are constants computed once here; on an FPGA they are ROM tables.
n = (0:N - 1);
st.N = N;
st.cosT = cos(2 * pi * n / N);
st.sinT = sin(2 * pi * n / N);
st.buf = zeros(nch, N);
st.re = zeros(nch, 1);
st.im = zeros(nch, 1);
st.p = 1;
st.n = 0;
st.k = sqrt(2) / N;
end
