function [Z, phases] = sr2_carson(src, cfgId, f, varargin)
%SR2_CARSON Phase impedance matrix of an IEEE 34 line configuration from its geometry.
%   [Z, phases] = sr2_carson(src, cfgId, f) returns the 3x3 series impedance matrix (ohm per
%   mile, phases a, b, c; zero rows for absent phases) of configuration cfgId at frequency f,
%   computed with the modified Carson equations (Kersting) from the conductor data and pole
%   spacing in src (sr2_ieee34_source).
%
%   Options (name, value):
%     'neutral'   true (default) keeps the neutral conductor and eliminates it by Kron
%                 reduction (four-wire multi-grounded, as in IEEE 34); false removes it
%                 (three-wire system, PLN pattern).
%     'three_phase'  true builds the configuration as a three-phase line on spacing 500 with
%                 its own phase conductor (used for the single-phase laterals of IEEE 34 in a
%                 three-wire system).
%     'rho'       earth resistivity in ohm metre (default 100).
%
%   Modified Carson equations, G = 0.1609347e-3 ohm per mile:
%     z_ii = r_i + pi^2 f G + j 4 pi f G (ln(1/GMR_i) + 7.6786 + 0.5 ln(rho/f))
%     z_ij =       pi^2 f G + j 4 pi f G (ln(1/D_ij)  + 7.6786 + 0.5 ln(rho/f))
p = inputParser;
p.addParameter('neutral', true);
p.addParameter('three_phase', false);
p.addParameter('rho', 100);
p.parse(varargin{:});
o = p.Results;

c = src.configs(strcmp({src.configs.id}, cfgId));
if isempty(c), error('sr2_carson:cfg', 'Unknown line configuration %s.', cfgId); end
cond = @(name) src.conductors(strcmp({src.conductors.name}, name));
cp = cond(c.phase); cn = cond(c.neutral);

if o.three_phase
    sp = src.spacings.s500; phasing = 'BACN';
else
    sp = src.spacings.(c.spacing); phasing = c.phasing;
end
n = numel(phasing);
r = zeros(1, n); gmr = zeros(1, n);
for k = 1:n
    if phasing(k) == 'N', r(k) = cn.r; gmr(k) = cn.gmr; else, r(k) = cp.r; gmr(k) = cp.gmr; end
end
G = 0.1609347e-3;
ke = 7.6786 + 0.5 * log(o.rho / f);
Zp = zeros(n);
for i = 1:n
    for j = 1:n
        if i == j
            Zp(i, i) = r(i) + pi^2 * f * G + 1i * 4 * pi * f * G * (log(1 / gmr(i)) + ke);
        else
            D = hypot(sp.x(i) - sp.x(j), sp.y(i) - sp.y(j));
            Zp(i, j) = pi^2 * f * G + 1i * 4 * pi * f * G * (log(1 / D) + ke);
        end
    end
end
iN = find(phasing == 'N');
iP = find(phasing ~= 'N');
if o.neutral && ~isempty(iN)
    Zr = Zp(iP, iP) - Zp(iP, iN) / Zp(iN, iN) * Zp(iN, iP);   % Kron reduction
else
    Zr = Zp(iP, iP);
end
Z = zeros(3);
idx = arrayfun(@(ch) find('ABC' == ch), phasing(iP));
Z(idx, idx) = Zr;
phases = 'abc';
phases = phases(sort(idx));
end
