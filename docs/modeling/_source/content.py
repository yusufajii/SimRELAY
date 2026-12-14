"""Content of the modeling document: one entry per subsubsection, following the four-part template."""

PH = 'Simulink screenshot pending: EMT model build'

# Each section: id, title, level, and optionally: status, files, figs (list of (file, caption)),
# blocks (list of (png, caption)), inside (list of (png, caption)), placeholder (bool),
# params (list of rows, first row header), why (list of paragraphs), refs (list of file paths),
# code (str) or builtin (str), body (list of paragraphs for non-template sections), bullets.

SECTIONS = [
# ------------------------------------------------------------------ 1
dict(id='1', title='Project Summary', level=1, kind='summary'),
dict(id='1.1', title='Problem and Hypothesis', level=2, kind='text', body=[
    'Distribution protection in Indonesia is designed on three assumptions: power flows in one direction, the network is '
    'radial with a single source, and fault current magnitude and direction are predictable. A high penetration of '
    'Distributed Energy Resources (DER) breaks all three. Conventional overcurrent protection then fails in known ways: '
    'blinding and slow clearing (F-1), sympathetic tripping (F-2), loss of coordination (F-3), wrong direction (F-4) and '
    'DER backfeed after the feeder breaker opens (F-6).',
    'Hypothesis: an adaptive protection scheme that changes the setting group of each relay to match the present network '
    'state, supervised over an IEC 61850 Tier III communication network, removes most of these failures, while a frozen '
    'conventional setting (BASE) does not.'],
    refs=['06_Papers/Norshahrani_Protection_Strategies_Renewable_DG_Energies_2017.pdf',
          '06_Papers/Singh_Protection_Coordination_DER_Review_PCMP_2017.pdf',
          '03_IEEE/ORNL_Adaptive_Protective_Relay_Settings_Vision_2022.pdf',
          '07_Project/Numerical_Study_Protection_Failure_IEEE34.pdf',
          '07_Project/DP2_Kelompok_15_revisi3.1.pdf']),
dict(id='1.2', title='Success Criteria', level=2, kind='table', body=[
    'The final chapter answers whether the adaptive protection works against these criteria, which come from the DP-2 '
    'selection criteria. They are fixed before the campaign runs.'],
    params=[['Criterion', 'Measure', 'Target'],
            ['G-1 Reliability', 'Runs without F-1, F-2, F-3, F-4, NT', 'At least 95 % (score 4), 99 % for score 5'],
            ['G-2 Speed', 'Median t_det, t_proc, t_adapt', 'Lower than the other alternative'],
            ['G-3 Resilience', 'False trip ratio FT under data faults', 'FT at most 1 %'],
            ['L-1 Interpolation', 'Runs without F-3 between grid points', 'At least 95 %'],
            ['D-2 No communication', 'Runs without failure, all links down', 'Not worse than BASE'],
            ['Versus BASE', 'Failure rate adaptive vs frozen', 'Lower, with non-overlapping Wilson 95 % intervals']]),
dict(id='1.3', title='Scope and Limitations', level=2, kind='bullets', bullets=[
    'Network: IEEE 34 Node Test Feeder converted to 20 kV, 50 Hz and the PLN grounding pattern, plus an equivalent Feeder B.',
    'Simulation: electromagnetic transient (EMT) with Simscape Electrical Specialized Power Systems, discrete solver.',
    'Protection: directional phase overcurrent (67P) and non-directional neutral overcurrent (51N), IEC standard inverse.',
    'Communication: fixed Tier III architecture (substation LAN on fibre, field sites on a private wireless WAN).',
    'Not modeled: reclosing sequences, high-impedance arcing faults, harmonics from switching converter models (average models are used), cyber attacks beyond the data faults D1 to D4.',
    'Current state: the phasor version of the model (SimRELAY 2, branch v2/phasor-sil) is built and validated; the EMT version described here is the target and is marked "To build" in every section.']),
# ------------------------------------------------------------------ 2
dict(id='2', title='Fixed Variable', level=1, kind='text', body=[
    'Fixed variables are the plant and infrastructure that stay the same in every run of the campaign. Each subsection '
    'follows the template of section 0.3.']),
dict(id='2.1', title='The IEEE 34 Bus Test Feeder', level=2, kind='text', body=[
    'Figure 2.1 shows the converted feeder with the five protection points, the candidate DER locations and the fault '
    'buses of the campaign.'], figs=[('F01_sld_ieee34_20kV.png', 'IEEE 34 Node Test Feeder at 20 kV, 50 Hz with Feeder B, protection points A1, A2, A3, L1, B1')]),
dict(id='2.1.1', title='Infinite Bus Modeling', level=3, status='Phasor: built as a 20 kV Thevenin source (25 kA, v1.2 values). EMT: to build with the 150 kV grid and the SPLN transformer',
     files='sr2/matlab/network/sr2_network_defaults.m, sr2_network.m',
     figs=[('F02_source_thevenin.png', 'Source equivalent: 150 kV grid, 30 MVA substation transformer, NGR 40 ohm')],
     blocks=[('source.png', 'Three-Phase Source')],
     derivation=[
        ('text', 'Step 1. Boundary data, the only values taken from outside the model: the 150 kV system voltage and the rated '
                 'short-circuit current of the 150 kV side from SPLN T3.003-1:2007 (clause 5 c), the ratio R/Z of about 0.1 for a '
                 '150 kV network from Schneider CT158 (p. 15), and the PLN frequency.'),
        ('eq', r'V_{LL} = 150\ \mathrm{kV},\quad I_{sc} = 40\ \mathrm{kA},\quad \frac{R}{Z} \approx 0.1,\quad f = 50\ \mathrm{Hz}'),
        ('text', 'Step 2. X/R from R/Z. With Z squared equal to R squared plus X squared:'),
        ('eq', r'\frac{X}{R} = \sqrt{\left(\frac{Z}{R}\right)^{2} - 1} = \sqrt{10^{2} - 1} = 9.95 \approx 10'),
        ('text', 'Step 3. Three-phase short-circuit power at the 150 kV busbar. This is the value typed into the block.'),
        ('eq', r'S_{sc} = \sqrt{3}\, V_{LL}\, I_{sc} = \sqrt{3} \times 150 \times 10^{3} \times 40 \times 10^{3} = 10\,392.3\ \mathrm{MVA}'),
        ('text', 'Step 4. Internal impedance that the Three-Phase Source block computes from S_sc and X/R (per phase):'),
        ('eq', r'|Z_{g}| = \frac{V_{LL}^{2}}{S_{sc}} = \frac{(150 \times 10^{3})^{2}}{10\,392.3 \times 10^{6}} = 2.1651\ \Omega'),
        ('eq', r'R_{g} = \frac{|Z_{g}|}{\sqrt{1 + (X/R)^{2}}} = \frac{2.1651}{\sqrt{101}} = 0.2154\ \Omega,\qquad X_{g} = 10\, R_{g} = 2.1543\ \Omega'),
        ('eq', r'L_{g} = \frac{X_{g}}{2 \pi f} = \frac{2.1543}{2 \pi \times 50} = 6.857\ \mathrm{mH}'),
        ('text', 'Step 5. Check: the block returns the boundary current.'),
        ('eq', r'I_{sc} = \frac{V_{LL}}{\sqrt{3}\, |Z_{g}|} = \frac{86\,602.5}{2.1651} = 40\,000\ \mathrm{A}'),
        ('text', 'Step 6. Substation transformer data from SPLN T3.007-2:2016 (power transformer 150/22/10 kV), clauses 6.1 '
                 'to 6.10 and Table 4, row 30 MVA. These are the maximum losses that PLN accepts, so they set the resistance:'),
        ('eq', r'S_{T} = 30\ \mathrm{MVA},\quad 150/22/10\ \mathrm{kV},\quad \mathrm{YNyn0{+}d},\quad u_{k} = 12.5\ \%,\quad P_{LL} = 67\ \mathrm{kW},\quad P_{NL} = 18\ \mathrm{kW},\quad i_{0} = 0.2\ \%'),
        ('text', 'Step 7. Series impedance in per unit of the transformer rating; resistance from the load loss, reactance from u_k, '
                 'split equally between the two windings (the T model of the block):'),
        ('eq', r'r_{T} = \frac{P_{LL}}{S_{T}} = \frac{67}{30\,000} = 0.002233\ \mathrm{pu},\qquad x_{T} = \sqrt{u_{k}^{2} - r_{T}^{2}} = 0.12498\ \mathrm{pu},\qquad \frac{X}{R} = 56.0'),
        ('eq', r'R_{1} = R_{2} = \frac{r_{T}}{2} = 0.0011167\ \mathrm{pu},\qquad L_{1} = L_{2} = \frac{x_{T}}{2} = 0.062490\ \mathrm{pu}'),
        ('text', 'Step 8. Magnetizing branch from the no-load loss and the no-load current:'),
        ('eq', r'R_{m} = \frac{S_{T}}{P_{NL}} = \frac{30\,000}{18} = 1667\ \mathrm{pu},\qquad L_{m} = \frac{1}{\sqrt{i_{0}^{2} - (P_{NL}/S_{T})^{2}}} = \frac{1}{\sqrt{0.002^{2} - 0.0006^{2}}} = 524\ \mathrm{pu}'),
        ('text', 'Step 9. Tap of the on-load tap changer. SPLN T3.007-2 places 17 taps of 1.25 % on the primary, 150 kV at tap 9. '
                 'The tap that brings the no-load secondary closest to 1.05 pu of 20 kV is tap 5:'),
        ('eq', r'V_{1} = 150 \left(1 + (9 - n_{tap}) \times 0.0125\right)\ \mathrm{kV},\qquad n_{tap} = 5:\ V_{1} = 157.5\ \mathrm{kV}'),
        ('eq', r'V_{LV,0} = 22 \times \frac{150}{157.5} = 20.95\ \mathrm{kV} = 1.048\ \mathrm{pu}'),
        ('text', 'Step 10. The fault level at bus 800 is not typed anywhere. It follows once the transformer and the NGR are in the '
                 'model; the hand calculation below is the value the simulation must reproduce. Grid impedance referred through '
                 'the tap ratio, transformer impedance on its 22 kV winding, and their sum:'),
        ('eq', r'Z_{g,LV} = Z_{g} \left(\frac{22}{157.5}\right)^{2} = 0.0042 + j\,0.0420\ \Omega,\qquad Z_{T} = (r_{T} + j\,x_{T}) \frac{(22 \times 10^{3})^{2}}{30 \times 10^{6}} = 0.0360 + j\,2.0163\ \Omega'),
        ('eq', r'Z_{1} = Z_{g,LV} + Z_{T} = 0.0402 + j\,2.0584\ \Omega,\qquad \frac{X_{1}}{R_{1}} = 51.2'),
        ('eq', r'I_{k3,800} = \frac{V_{LV,0}}{\sqrt{3}\, |Z_{1}|} = \frac{20\,952}{\sqrt{3} \times 2.0588} = 5.88\ \mathrm{kA}'),
        ('eq', r'I_{k1,800} = \frac{3 E}{\left| 3 R_{NGR} + 2 Z_{1} + Z_{0} \right|} = \frac{3 \times 12\,097}{\left| 120 + 2 Z_{1} + Z_{T} \right|} = 302\ \mathrm{A}'),
        ('text', 'Step 11. Entries of the blocks (Simscape Electrical Specialized Power Systems). Three-Phase Source:'),
        ('table', [['Field', 'Entry'],
                   ['Configuration', 'Yg'],
                   ['Phase-to-phase voltage (Vrms)', '150e3'],
                   ['Phase angle of phase A (degrees)', '0'],
                   ['Frequency (Hz)', '50'],
                   ['Internal', 'on'],
                   ['Specify short-circuit level parameters', 'on'],
                   ['3-phase short-circuit level at base voltage (VA)', '10392.3e6'],
                   ['Base voltage (Vrms ph-ph)', '150e3'],
                   ['X/R ratio', '10'],
                   ['Load Flow: Generator type', 'swing']]),
        ('text', 'Three-Phase Transformer (Two Windings) and the neutral grounding resistor:'),
        ('table', [['Field', 'Entry'],
                   ['Winding 1 connection (ABC terminals)', 'Yg'],
                   ['Winding 2 connection (abc terminals)', 'Yn'],
                   ['Type', 'Three single-phase transformers'],
                   ['Simulate saturation', 'off'],
                   ['Units', 'pu'],
                   ['Nominal power and frequency [Pn(VA), fn(Hz)]', '[30e6 , 50]'],
                   ['Winding 1 parameters [V1 Ph-Ph(Vrms), R1(pu), L1(pu)]', '[150e3*(1+(9-5)*0.0125) , 0.0011167 , 0.062490]'],
                   ['Winding 2 parameters [V2 Ph-Ph(Vrms), R2(pu), L2(pu)]', '[22e3 , 0.0011167 , 0.062490]'],
                   ['Magnetization resistance Rm (pu)', '1667'],
                   ['Magnetization inductance Lm (pu)', '524'],
                   ['NGR: Series RLC Branch, Branch type', 'R'],
                   ['NGR: Resistance (Ohms)', '40']]),
     ],
     params=[['Parameter', 'Symbol', 'Value', 'Basis'],
             ['Grid voltage', 'V_hv', '150 kV', 'SPLN T3.007-2:2016 clause 6.5'],
             ['Fault current at 150 kV busbar', 'I_sc,hv', '40 kA (Ssc about 10.4 GVA)', 'SPLN T3.003-1:2007 clause 5 c; GI Jajar 40 kA (PLN data)'],
             ['Grid X/R', 'X/R_grid', '10', 'Schneider CT158 p. 15: R/Z about 0.1 at 150 kV'],
             ['Transformer rating', 'S_T', '30 MVA (ONAN 18, ONAF 30)', 'SPLN T3.007-2:2016 Table 1'],
             ['Rated voltages', '', '150/22/10 kV', 'SPLN T3.007-2:2016 clause 6.5'],
             ['Vector group', '', 'YNyn0+d, delta tertiary as stabilizing winding', 'SPLN T3.007-2:2016 clause 6.1'],
             ['Short-circuit impedance', 'u_k', '12.5 % at the rated tap', 'SPLN T3.007-2:2016 Table 4'],
             ['Load loss', 'P_LL', '67 kW, giving X/R 56', 'SPLN T3.007-2:2016 Table 4'],
             ['No-load loss and current', 'P_NL, i_0', '18 kW, 0.2 %', 'SPLN T3.007-2:2016 Table 4'],
             ['Tap changer', '', '150 +/-8 x 1.25 % kV, taps 1 to 17, rated tap 9', 'SPLN T3.007-2:2016 clause 6.6'],
             ['Operating tap', '', 'tap 5 (157.5 kV), no-load 20.95 kV', 'Computed for the 1.05 pu set point'],
             ['OLTC set point at bus 800', 'V_set', '1.05 pu', 'Assumption: upper end of the +5 % band'],
             ['Z0 / Z1 of transformer', '', '1.0 (three single-phase units)', 'Model choice; tertiary impedance is a manufacturer value'],
             ['Neutral grounding resistor', 'R_NGR', '40 ohm', 'SPLN 26:1980, SPLN 52-3:1983 Pola 3'],
             ['Positive-sequence source impedance', 'Z1', '0.040 + j2.058 ohm, X/R 51', 'Computed'],
             ['Three-phase fault at bus 800', 'I_k3', '5.88 kA', 'Computed'],
             ['Single line to ground fault at bus 800', 'I_k1', '302 A', 'Computed']],
     why=['The 150 kV grid is much stronger than the feeder, so a Thevenin source behind the substation transformer is '
          'enough: the grid impedance follows from the busbar fault level and an X/R ratio. The 30 MVA transformer and the '
          '40 ohm resistor fix the fault level and the ground fault current that every relay sees, so they are taken from the PLN '
          'power transformer specification SPLN T3.007-2:2016 and from the PLN grounding pattern. SPLN 2:1978 (Table 1) grounds the '
          '20 kV neutral through a resistance; SPLN 26:1980 and SPLN 52-3:1983 (Pola 3) fix the low resistance at 40 ohm with a '
          'single line to ground fault current of at most 300 A for overhead and mixed networks (12 ohm and 1,000 A apply to cable '
          'networks only). The computed 302 A at bus 800 is just above that limit only because the bus runs at 1.05 pu; at 1.0 pu '
          'it is 288 A.',
          'In EMT the source is the built-in Three-Phase Source with the internal R-L set from Ssc and X/R; the transformer is a '
          'Three-Phase Transformer (Two Windings), Yg on 150 kV and Yn on 22 kV, with the NGR as a resistor from the star point to '
          'ground. SPLN T3.007-2:2016 gives the secondary as 22 kV, not 20 kV: the on-load tap changer brings it down to the '
          'operating voltage, so the model sets the tap as the primary winding voltage written from the SPLN tap number (tap 5, 157.5 kV); changing the tap means changing only that number. The built-in Three-Phase Tap-Changing Transformer (Two-Windings) block was tested and not used: it taps winding 1 only, winding 1 is the only one with a neutral terminal, so with the NGR on the 20 kV neutral the tap would sit on the 22 kV side instead of the 150 kV side that SPLN T3.007-2 clause 6.6 specifies; the Load Flow Analyzer does not support it; and a moving tap is not needed, since the OLTC acts in tens of seconds while a protection run lasts 1 to 2 s. The resistance comes from '
          'the maximum load loss, which gives X/R 56 instead of the 30 assumed in version 1.2. The delta tertiary is not modeled: '
          'its impedances are manufacturer values that the SPLN does not fix, and the zero-sequence loop is dominated by 3 x 40 ohm '
          'of the NGR, so Z0 = Z1 of the transformer changes the ground fault current by less than 1 %.',
          'The grid is a fixed variable: one value holds for every run and it is not part of the campaign factorial. The 150 kV '
          'busbar is the boundary of the model, so its fault level is the only number taken from outside; the fault level and X/R '
          'at bus 800 then follow from the transformer and the NGR inside the model. 40 kA is the rated symmetrical short-circuit '
          'current that SPLN T3.003-1:2007 (clause 5 c) recommends for the 150 kV side of a PLN substation, and GI Jajar in '
          'Surakarta reports 40 kA from PLN data. It is also the condition most favourable to the relays, so a misoperation found '
          'with it cannot be blamed on a weak grid. The grid X/R of 10 follows from R/Z about 0.1 at 150 kV in Schneider CT158.',
          'Weaker grids were considered and not adopted. Version 1.2 used 25 kA without a source; SPLN T3.003-1:2007 gives 25 kA '
          'for the 20 kV incoming, not for the 150 kV side, and some studies apply it at 150 kV in the same way. Real PLN '
          'substations report 23.3 kA (GI Rawalo, 6,063 MVA) down to 5.7 kA (GI Sei Raya, Pontianak, 1,481 MVA), the weakest '
          'found. They were rejected for three reasons: the grid is a fixed variable and a sensitivity dimension would enlarge the '
          'campaign factorial; none of them has a normative basis; and the transformer dominates the source impedance (2.02 ohm '
          'against 0.04 to 0.30 ohm), so the three-phase fault at bus 800 changes by 1.2 % at 25 kA and 11.0 % at 5.7 kA, less on '
          'the feeder, and the ground fault current stays 302 A because the NGR limits it. The journals reviewed are kept in '
          'References/08_Archive.',
          'The phasor model of SimRELAY 2 was built before this revision. It places a Thevenin source directly at 20 kV with '
          'Z1 = 0.062 + j1.727 ohm (25 kA, the transformer impedance on a 20 kV base, X/R 30), so its three-phase fault at bus 800 '
          'is 6.68 kA, about 14 % above the 5.88 kA here, and its ground fault current 288 A, about 5 % below. Its results are kept '
          'as they are and are not rerun; the EMT model follows this section.'],
     refs=['04_SPLN/SPLN_T3.007-2-2016_Spesifikasi_Transformator_Tenaga_150-22-10kV.pdf',
           '04_SPLN/SPLN_26-1980_Distribusi_20kV_Tahanan_Rendah_Tinggi.pdf',
           '04_SPLN/SPLN_52-3-1983_Pola_Pengamanan_Sistem_Distribusi_20kV.pdf',
           '04_SPLN/SPLN_2-1978_Pentanahan_Netral_Sistem_Transmisi_Distribusi.pdf',
           '02_IEC/Schneider_CT158_CalculationShortCircuitCurrents_2000.pdf',
           '06_Papers/Wibisono_SettingOCRGFRRecloserGIRawalo_Transient_2020.pdf',
           '06_Papers/Alfianto_KapasitasPMT_GIJajar150kV_UMS_2019.pdf',
           '06_Papers/Lubis_KapasitasPMT_GISeiRaya150kV_J3EIT_2017.pdf',
           '06_Papers/SEL_Hou_Fault_Resistance_Coverage_Grounding_Methods_2010.pdf',
           '05_GridCode/Permen_ESDM_04-2009_Aturan_Distribusi.pdf'],
     code="""Vhv = 150e3; Isc = 40e3; XR = 10;            % 150 kV busbar, SPLN T3.003-1:2007
Ssc = sqrt(3) * Vhv * Isc;                     % about 10.4 GVA
Z = Vhv^2 / Ssc; R = Z / sqrt(1 + XR^2); X = R * XR;
blk = 'model/Source';
add_block('sps_lib/Sources/Three-Phase Source', blk);
set_param(blk, 'Voltage', '150e3', 'Frequency', '50', ...
    'SpecifyImpedance', 'on', 'ShortCircuitLevel', num2str(Ssc), ...
    'BaseVoltage', '150e3', 'XRratio', num2str(XR));
% substation transformer, SPLN T3.007-2:2016 Table 4 (30 MVA), tap 5
uk = 0.125; r = 67e3 / 30e6; x = sqrt(uk^2 - r^2);  % X/R about 56
tr = 'model/TR-GI';
add_block(sprintf('sps_lib/Power Grid Elements/Three-Phase\nTransformer\n(Two Windings)'), tr);
set_param(tr, 'Winding1Connection', 'Yg', 'Winding2Connection', 'Yn', 'UNITS', 'pu', ...
    'NominalPower', '[30e6 50]', ...
    'Winding1', mat2str([150e3*(1+(9-5)*0.0125) r/2 x/2]), 'Winding2', mat2str([22e3 r/2 x/2]), ...
    'Rm', '1667', 'Lm', '524');"""),
dict(id='2.1.2', title='Bus Voltage and Topology', level=3, status='Phasor: built. EMT: same data',
     files='sr2/matlab/network/sr2_ieee34_source.m, sr2_network.m',
     figs=[('F03_topology_zones.png', 'Voltage zones and topology after conversion')],
     placeholder=True,
     params=[['Item', 'IEEE 34 original', 'This model', 'Basis'],
             ['Nominal voltage', '24.9 kV', '20 kV line to line', 'DP-2, PLN'],
             ['Frequency', '60 Hz', '50 Hz', 'DP-2'],
             ['Low-voltage section 888, 890', '4.16 kV', '4.16 kV (kept)', 'IEEE 34'],
             ['Laterals 302, 303, 304', 'single phase, two wire', 'three phase, three wire on spacing 500', 'SPLN 52-3:1983 Pola 3'],
             ['Neutral conductor', 'multi-grounded four wire', 'none (three wire)', 'SPLN 26:1980, SPLN 52-3:1983'],
             ['Buses', '34', '39 (34 + Feeder B 5)', 'SimRELAY addition'],
             ['Line segments', '32', '35', ''],
             ['Regulators, transformer', 'REG1, REG2, XFM-1', 'REG1, REG2, XFM-1 (Dyn1)', ''],
             ['Feeder A peak load', '1,769 kW', '1,769 kW', 'IEEE 34'],
             ['Protection points', '', 'A1 800-802, A2 828-830, A3 858-834, L1 816-818, B1 800-B01', 'SimRELAY']],
     why=['The IEEE 34 feeder is long, lightly loaded and has two regulators, which makes protection hard: fault currents at the '
          'far end are small and close to load current. This is the reason it was chosen. The conversion keeps the topology and '
          'loads, and changes only what PLN practice requires: 20 kV, 50 Hz and three-wire lines without a neutral conductor. '
          'The three-wire, resistance-grounded overhead network is Pola 3 of SPLN 52-3:1983, the pattern the 40 ohm NGR belongs to.'],
     refs=['01_IEEE34/IEEE-PES_Kersting_RadialDistributionTestFeeders_2001.pdf',
           '01_IEEE34/IEEE-PES_Schneider_DesignBasisIEEETestFeeders_2018.pdf',
           '04_SPLN/SPLN_52-3-1983_Pola_Pengamanan_Sistem_Distribusi_20kV.pdf',
           '04_SPLN/SPLN_26-1980_Distribusi_20kV_Tahanan_Rendah_Tinggi.pdf',
           '05_GridCode/Permen_ESDM_04-2009_Aturan_Distribusi.pdf'],
     code="""net = sr2_network();                 % 20 kV, 50 Hz, PLN pattern
[net, rep] = sr2_tune_taps(net);     % regulator taps at peak load
disp({net.buses.name});              % 39 buses
disp({net.ieds.id});                 % A1 A2 A3 L1 B1"""),
dict(id='2.1.3', title='Line and Transformer Modeling', level=3, status='Phasor: series impedance built. EMT: PI section to build',
     files='sr2/matlab/network/sr2_carson.m',
     figs=[('F04_line_model.png', 'Pole geometry (spacing 500) and the three-phase PI section')],
     blocks=[('pi_line.png', 'Three-Phase PI Section Line'), ('transformer_2w.png', 'Three-Phase Transformer (Two Windings)')],
     params=[['Configuration', 'Conductor', 'z_aa (ohm/mile, 50 Hz)', 'z_ab (ohm/mile, 50 Hz)'],
             ['300 (main)', '1/0 ACSR', '1.1994 + j1.3588', '0.0794 + j0.7188'],
             ['301 (main)', '#2 6/1 ACSR', '1.7694 + j1.3654', '0.0794 + j0.7188'],
             ['302, 303 (lateral)', '#4 6/1 ACSR', '2.6294 + j1.3575', '0.0794 + j0.7188'],
             ['304 (lateral)', '#2 6/1 ACSR', '1.7694 + j1.3654', '0.0794 + j0.7188'],
             ['Earth resistivity', '', '100 ohm m', 'Kersting default'],
             ['XFM-1', '500 kVA 20/4.16 kV', 'R 1.9 %, X 4.08 %', 'Dyn1 (was Yg-Yg)'],
             ['DER interface transformer', 'per DER', 'R 0.01 pu, X 0.06 pu', 'YgD']],
     why=['Line impedances are recomputed from the conductor data and pole geometry with the modified Carson equations at 50 Hz, '
          'not scaled from the published 60 Hz matrices, so that the change of frequency and the removal of the neutral are '
          'physically consistent. The method was checked against the published IEEE 34 matrices at 60 Hz.',
          'In EMT each segment becomes a Three-Phase PI Section Line with the full 3x3 R and L matrices and the shunt capacitance. '
          'The phasor model neglects the shunt capacitance; at 20 kV and these lengths its effect on fault current is small, but '
          'it matters for transients after breaker opening, so it is added in EMT.'],
     refs=['06_Papers/IowaState_EE455_ModifiedCarsonSeriesImpedance_2017.pdf',
           '01_IEEE34/IEEE-PES_Kersting_RadialDistributionTestFeeders_2001.pdf'],
     code="""G = 0.1609347e-3; f = 50; rho = 100;   % ohm/mile constant
zii = r + pi^2*f*G + 1j*4*pi*f*G*(log(1/GMR) + 7.6786 + 0.5*log(rho/f));
zij =     pi^2*f*G + 1j*4*pi*f*G*(log(1/Dij) + 7.6786 + 0.5*log(rho/f));
% three-wire line: no neutral row, so no Kron reduction is needed"""),
dict(id='2.1.4', title='Shunt Capacitor and Regulator Modeling', level=3, status='Phasor: built. EMT: to build',
     files='sr2/matlab/network/sr2_tune_taps.m',
     figs=[('F06_regulator_capacitor.png', 'Step voltage regulator per phase and delta capacitor bank')],
     blocks=[('transformer_12t.png', 'Three-Phase Transformer 12 Terminals (fixed tap)'), ('series_rlc_load.png', 'Three-Phase Series RLC Load (capacitive)')],
     params=[['Item', 'Location', 'Value', 'Basis'],
             ['REG1', '814 to 850', 'taps [16 10 14], 0.625 % per step', 'Retuned at peak load'],
             ['REG2', '852 to 832', 'taps [16 16 16]', 'Retuned at peak load'],
             ['Regulated band', 'output bus', '1.00 to 1.03 pu', 'Assumption'],
             ['Tap range', '', '-16 to +16', 'IEEE 34'],
             ['C844', 'bus 844', '3 x 100 kvar, delta', 'IEEE 34'],
             ['C848', 'bus 848', '3 x 150 kvar, delta', 'IEEE 34']],
     why=['The regulators are kept because they change the impedance seen by the downstream relays and the pre-fault voltage. '
          'Their taps are retuned once at peak load for the 20 kV network and then fixed for the run, because a regulator '
          'control acts in tens of seconds, much slower than any protection event. Capacitors are kept at their rating in '
          'delta, since the network has no neutral.'],
     refs=['06_Papers/IowaState_EE455_ModelingStepVoltageRegulators_2017.pdf',
           '01_IEEE34/IEEE-PES_Kersting_RadialDistributionTestFeeders_2001.pdf'],
     code="""a = 1 - 0.00625 * tap;       % type B regulator ratio per phase
V_out = V_in / a;
% fixed for the whole run; capacitor: C = Q / (2*pi*f*V^2) per delta branch"""),
dict(id='2.1.5', title='Secondary Feeder Modeling', level=3, status='Phasor: built. EMT: same data',
     files='sr2/matlab/network/sr2_ieee34_source.m (feeder_b)',
     figs=[('F05_feeder_B.png', 'Equivalent Feeder B on busbar 800')],
     placeholder=True,
     params=[['Bus', 'Line from', 'Length', 'Load (three phase)'],
             ['B01', '800', '1 mile, config 301', ''],
             ['B02', 'B01', '2 mile', '150 kW, 66 kvar'],
             ['B03', 'B02', '2 mile', '120 kW, 54 kvar'],
             ['B04', 'B03', '1.5 mile', '105 kW, 45 kvar'],
             ['B05', 'B03', '1 mile', '90 kW, 39 kvar'],
             ['Protection', 'B1 at 800-B01', '', 'Feeder B head breaker']],
     why=['A healthy neighbouring feeder on the same busbar is needed to test sympathetic tripping (F-2): a DER on Feeder B can '
          'feed a fault on Feeder A through busbar 800 and trip B1. IEEE 34 has a single feeder, so an equivalent Feeder B with '
          'the same conductor type is added.'],
     refs=['03_IEEE/EPRI_Survey_Distribution_Protection_DG_Integration_2013.pdf',
           '06_Papers/Norshahrani_Protection_Strategies_Renewable_DG_Energies_2017.pdf'],
     code="""L = {'800','B01',5280,'301'; 'B01','B02',10560,'301';
     'B02','B03',10560,'301'; 'B03','B04',7920,'301'; 'B03','B05',5280,'301'};"""),
dict(id='2.2', title='Protection Device and Instrumentation', level=2, kind='text', body=[
    'Every protection point has the same chain: current and voltage transformers, a merging unit, the IED (device under '
    'test) and the breaker with its GOOSE interface (Figure 2.7).'],
    figs=[('F08_ied_signal_chain.png', 'Signal chain at each protection point')]),
dict(id='2.2.1', title='CT and PT Modeling and Saturation', level=3, status='To build (EMT only)',
     files='planned: sr2/matlab/plant/sr2_ct.m, sr2_vt.m',
     figs=[('F09_ct_vt_saturation.png', 'CT equivalent circuit, excitation curve and the effect of DC offset')],
     blocks=[('saturable_tx.png', 'Saturable Transformer'), ('vi_meas.png', 'Three-Phase V-I Measurement')],
     inside=[('vi_meas_inside.png', 'Inside Three-Phase V-I Measurement')],
     params=[['Parameter', 'A1, B1', 'A2', 'A3, L1', 'Basis'],
             ['CT ratio', '400/1', '300/1', '200/1, 100/1', 'Decided 9 Dec 2026'],
             ['Accuracy class', '5P20', '5P20', '5P20', 'IEC 61869-2'],
             ['Rated burden', '10 VA, pf 0.8 (8 + j6 ohm)', '10 VA, pf 0.8', '10 VA, pf 0.8', 'IEC 61869-2 5.5.201, 5.6.202.2.4'],
             ['Secondary winding resistance R_ct', '2 ohm', '1.5 ohm', '1 ohm', 'Typical'],
             ['Secondary limiting e.m.f. E_ALF', '233 V', '225 V', '216 V', 'IEC 61869-2 3.4.209'],
             ['Model knee point E_k', 'set to E_ALF', 'set to E_ALF', 'set to E_ALF', 'Assumption: class P has no rated knee point'],
             ['Highest fault current seen', '5.88 kA, X/R 51', 'about 0.40 kA, X/R 0.7', 'A3 0.27 kA, L1 0.47 kA', 'Hand estimate'],
             ['Saturation check', 'AC: no. DC offset: yes', 'no', 'no', 'IEEE C37.110 Eq. 16 and 17'],
             ['Remanent flux', '0 or 80 % of saturation', '', '', 'IEEE C37.110 4.6, sensitivity case'],
             ['VT ratio', '20/sqrt(3) kV / 100/sqrt(3) V', '', '', 'PLN practice'],
             ['VT class', '0.5/3P', '', '', 'IEC 61869-3'],
             ['EMT sample time', 'Ts', '50 us', '', 'Resolves the saturated wave']],
     why=['Saturation is modeled because a saturated CT reduces and distorts the secondary current, which delays or blocks the '
          'inverse-time element exactly in the high-current faults near the substation, and the DC offset of a fault drives the '
          'core into saturation even below the rated accuracy limit. Only an EMT model can show this; the phasor model cannot.',
          'The CT is a Saturable Transformer with a piecewise flux-current curve fitted to the knee point, plus winding resistance '
          'and burden. The VT uses the same block with its own curve; it supplies the polarizing voltage of the 67P element.',
          'The CT ratios and class were decided on 9 December 2026: each ratio covers the maximum load current of the point and '
          'keeps the highest symmetrical fault current within the accuracy limit factor of 20 (A1: 5.88 kA against 8 kA). '
          'IEC 61869-2 defines the secondary limiting e.m.f. of a class P core as E_ALF = ALF x I_sr x |R_ct + R_b + jX_b|, with the '
          'rated burden at power factor 0.8; this gives 233, 225 and 216 V. Version 1.1 listed 180 and 120 V for A2 and A3/L1, '
          'which did not follow the formula and are corrected here. A rated knee point exists only for class PX, so the model '
          'places the knee of the two-slope curve at E_ALF.',
          'IEEE C37.110 gives the test: no AC saturation if E > I_s Z_s, and no saturation by the DC offset if E > I_s Z_s (1 + X/R), '
          'because the offset raises the flux up to 1 + X/R times. For A1 and B1 a close-in fault gives 14.7 A secondary and '
          '171 V across the rated burden, inside 233 V, but 8.9 kV with the full offset (X/R 51), so the CT saturates within the '
          'first cycle; with 80 % remanence even sooner. A2, A3 and L1 see fault currents below 0.5 kA with X/R under 1 and stay '
          'linear. The fault currents of A2, A3 and L1 are hand estimates from the positive-sequence line impedance with the '
          'regulators at tap; the EMT model replaces them. Saturation is therefore a near-substation effect on A1 and B1.'],
     refs=['02_IEC/IEC_61869-2_Current_Transformers_2012.pdf',
           '03_IEEE/IEEE_Std_C37.110-2007_CT_Application_Guide.pdf',
           '06_Papers/SEL_BeyondTheKneePoint_CTSaturation_2019.pdf',
           '02_IEC/ABB_CTRequirementsProtectionRelays_2005.pdf',
           '02_IEC/Schneider_CT195_CurrentTransformersSpecErrors_2000.pdf',
           '06_Papers/IPST_Chen_JilesAthertonCTParameterEstimation_2015.pdf',
           '02_IEC/ABB_InstrumentTransformersApplicationGuide_2004.pdf',
           '02_IEC/ABB_Vasudevan_InputSourcesProtectiveRelays_2015.pdf'],
     code="""% simplest CT: secondary flux integration with a two-slope core
lam = lam0;                                     % remanence
for k = 1:N
    im = (abs(lam) < lam_s) * lam / Lm1 + ...
         (abs(lam) >= lam_s) * sign(lam) * (lam_s/Lm1 + (abs(lam)-lam_s)/Lm2);
    is(k) = ip(k) / n - im;                     % secondary current
    lam = lam + (Rct + Rb) * is(k) * Ts;        % d(lambda)/dt = v_secondary
end"""),
dict(id='2.2.2', title='Intelligent Electronic Device Modeling and Computation Delay', level=3,
     status='Phasor: built (MU from phasors). EMT: MU samples the CT and VT secondary',
     files='sr2/matlab/env/sr2_mu.m, sr2_mu_defaults.m; sr2/matlab/lib/sr2_lib_dft.m; sr2/matlab/dut/sr2_dut_ocr.m',
     figs=[('F07_simulation_platform.png', 'Software-in-the-loop chain from plant to IED and back')],
     blocks=[('fourier.png', 'Fourier (reference only)')],
     inside=[('fourier_inside.png', 'Inside the built-in Fourier block')],
     params=[['Parameter', 'Value', 'Basis'],
             ['Samples per cycle', '80 (4 kHz at 50 Hz)', 'IEC 61850-9-2 LE protection profile'],
             ['Current resolution', '1 mA per bit', '9-2 LE'],
             ['Voltage resolution', '10 mV per bit', '9-2 LE'],
             ['Time synchronisation', 'global, PTP', '9-2 LE smpSynch'],
             ['SV link latency', '0.25 ms, jitter 0.05 ms', 'Process bus'],
             ['Phasor filter', 'recursive one-cycle DFT, 80 points', 'Relay practice'],
             ['Filter delay', 'one cycle (20 ms) to full response', 'DFT window'],
             ['IED processing step', 'one solver step', 'Model'],
             ['Code rules', 'fixed size, table lookups, no toolbox calls', 'FPGA style DUT']],
     why=['The relay never sees the plant directly. A merging unit samples the secondary signals at 80 samples per cycle and '
          'publishes them as Sampled Values, exactly as a 9-2 LE merging unit does. The IED code is the device under test: it '
          'only receives SV and only sends GOOSE, so the same code can later run on hardware.',
          'The computation delay of the relay is the DFT window (one cycle) plus one processing step; communication delays are '
          'added by the link model. The built-in Fourier block is shown only as a reference: the DUT has its own recursive DFT.'],
     refs=['06_Papers/SEL_Yang_TestingIEC61850MergingUnits_2017.pdf',
           '02_IEC/ABB_Schnakofsky_OverviewIEC61850_2014.pdf',
           '06_Papers/SEL_Zocholl_RelaysRespondHarmonicsSaturation_1998.pdf',
           '02_IEC/ABB_Review_SR_IEC61850_Concept_2010.pdf'],
     code="""% recursive one-cycle DFT, N = 80 samples per cycle
k = mod(n, N) + 1;
X = X + (x_new - buf(k)) * (2/N) * exp(-1j*2*pi*(n)/N);
buf(k) = x_new;  n = n + 1;
I2 = real(X)^2 + imag(X)^2;      % compare squares, no sqrt"""),
dict(id='2.2.3', title='Relay Basic Characteristic: DOCR (67P) and Neutral OCR (51N)', level=3,
     status='Phasor: non-directional 50/51 built. EMT: 67P to build, 51N kept',
     files='sr2/matlab/dut/sr2_dut_ocr.m (to extend with 67P)',
     figs=[('F10_docr_characteristic.png', 'IEC standard inverse curves and the 67P directional characteristic')],
     placeholder=True,
     params=[['Element', 'Quantity', 'Characteristic', 'Settings'],
             ['67P', 'phase current, polarized by quadrature voltage', 'IEC 60255-151 curve A: k 0.14, c 0, alpha 0.02, forward only', 'Ip, TMS, MTA 45 deg'],
             ['50P (with 67P)', 'phase current', 'definite time 0 to 40 ms', 'p50'],
             ['51N', '3I0 (residual)', 'IEC 60255-151 curve A, non-directional', 'In, TMS_N'],
             ['Start threshold G_T', '', '1.0 G_S (allowed 1.0 to 1.3 G_S)', 'IEC 60255-151 4.4.1'],
             ['End of inverse range G_D', '', '20 G_S, definite time above', 'IEC 60255-151 Eq. 2'],
             ['Operate rule', '', 'integral of dt / t(G) reaches 1', 'IEC 60255-151 Eq. 3'],
             ['50N', '3I0', 'definite time', 'n50'],
             ['Reset', '', 'instantaneous', 'Curve A reset declared by the maker'],
             ['Setting groups', '', 'up to 4 active, fallback group', 'MMS SGCB'],
             ['CTI', '', '0.3 s (pending user decision on 0.2 s)', 'DP-2'],
             ['TMS range', '', '0.05 to 1.5, step 0.01', '']],
     why=['The relay type is fixed: directional overcurrent for phase faults and non-directional overcurrent for ground faults. '
          'The directional element is needed because a DER downstream of a relay reverses the current it sees for faults behind it, '
          'which causes sympathetic trips (F-2) that a non-directional relay cannot avoid. With the 40 ohm grounding and YgD DER '
          'transformers the residual current direction is less reliable, so the neutral element stays non-directional.',
          'The 67P uses the 90 degree (quadrature) connection: phase A current with the B-C voltage, maximum torque angle 45 degrees. '
          'The Indonesian grid code limits the operating time of 20 kV feeder OCR and GFR to 700 ms and requires 300 ms margin to the '
          'transformer protection, which bounds the TMS.',
          'PLN prescribes this pair for resistance-grounded 20 kV feeders: SPLN 2:1978 (Table 1) and SPLN 52-3:1983 (Pola 3) protect '
          'each overhead feeder with an overcurrent relay for phase faults and a ground overcurrent relay for ground faults, '
          'plus reclosing. The 67P adds direction to the first; the second is kept as PLN uses it.',
          'The curve and its integration follow IEC 60255-151: curve A (k 0.14, alpha 0.02) is the standard inverse, the relay '
          'trips when the integral of 1/t(G) reaches 1 (Eq. 3), which handles currents that change during the fault, and above '
          'G_D (at least 20 times the setting) the time stays constant. For curve A the standard leaves the reset to the maker, so '
          'instantaneous reset is a valid choice.'],
     refs=['02_IEC/IEC_60255-151_Overcurrent_Protection_Functional_Requirements_2009.pdf',
           '04_SPLN/SPLN_52-3-1983_Pola_Pengamanan_Sistem_Distribusi_20kV.pdf',
           '04_SPLN/SPLN_2-1978_Pentanahan_Netral_Sistem_Transmisi_Distribusi.pdf',
           '06_Papers/SEL_Zimmerman_FundamentalsDirectionalRelays_2010.pdf',
           '02_IEC/ABB_DAHandbook_8-2_RelayCoordination_2011.pdf',
           '02_IEC/ABB_DAHandbook_8-5_FeederShortCircuitProtection_2011.pdf',
           '05_GridCode/Permen_ESDM_20-2020_Aturan_Jaringan_Grid_Code_2020.pdf',
           '06_Papers/Wibisono_SettingOCRGFRRecloserGIRawalo_Transient_2020.pdf'],
     code="""% 67P phase A: forward if the angle of Ia against Vbc is inside +-90 deg of MTA
fwd = real(Ia * conj(Vbc * exp(1j*deg2rad(45)))) > 0;
M = min(abs(Ia) / Ip, 20);                     % G_D = 20 G_S
if fwd && M > 1
    prog = prog + Ts / (TMS * 0.14 / (M^0.02 - 1));   % IEC SI integration
else
    prog = 0;                                         % instantaneous reset
end
trip = prog >= 1;"""),
dict(id='2.2.4', title='CB Modeling and Trip Delay', level=3, status='Phasor: built (ideal switch). EMT: Three-Phase Breaker',
     files='sr2/matlab/env/sr2_cb_if.m, sr2_goose_pub.m',
     figs=[('F11_cb_timing.png', 'Timing from fault inception to arc extinction')],
     blocks=[('breaker.png', 'Three-Phase Breaker')],
     inside=[('breaker_inside.png', 'Inside the built-in Three-Phase Breaker')],
     params=[['Parameter', 'Value', 'Basis'],
             ['Breaker type', 'vacuum, 24 kV', 'PLN 20 kV practice'],
             ['Opening time t_cb', '60 ms (3 cycles)', 'Catalogue, about 40 to 60 ms'],
             ['Current interruption', 'at the next current zero per pole', 'Built-in block'],
             ['Breaker resistance Ron', '0.001 ohm', 'Block default'],
             ['Snubber', 'Rs 1e6 ohm, Cs inf', 'Block default'],
             ['Trip transport', 'GOOSE, latency 1 ms, jitter 0.2 ms', 'IEC 61850-5 TT6 (3 ms)'],
             ['GOOSE retransmission', 'Tmin 2 ms doubling to Tmax 1 s', 'IEC 61850-8-1'],
             ['Supervision', 'alarm after time allowed to live', 'Model']],
     why=['The breaker interface is a GOOSE subscriber: the trip only exists when a new GOOSE message with trip true arrives. '
          'The contacts part t_cb after the message, and in EMT each pole then interrupts at its own current zero, so the '
          'clearing time differs slightly per phase, as in a real vacuum breaker.'],
     refs=['02_IEC/ABB_VD4_MVVacuumCircuitBreakers12-24kV_Catalogue.pdf',
           '02_IEC/SEL_Understanding_Validating_Ethernet_Networks_PAC_2014.pdf',
           '06_Papers/Loenders_GOOSE_Performance_Testing_CHIL_KULeuven_2018.pdf'],
     code="""if m.stNum > last_st && m.data.trip && cb_closed
    open_at = m.t_arrival + t_cb;   % contacts part 60 ms after the GOOSE arrives
end
% Three-Phase Breaker: external control input goes to 0 at open_at,
% each pole clears at its next current zero"""),
dict(id='2.3', title='Telecommunication Infrastructure (Tier III)', level=2, kind='text', body=[
    'The communication architecture is fixed as Tier III: IEC 61850 end to end, time synchronised, with a central unit P '
    '(Figure 2.11). Latency values are design limits; the data faults of section 5.1.2 change them during a run.'],
    figs=[('F12_comm_tier3.png', 'Tier III communication architecture')]),
dict(id='2.3.1', title='Substation Automation (Fiber Optic)', level=3, status='Built (all tiers in the phasor model)',
     files='sr2/matlab/env/sr2_comm_model.m, sr2_h_goose.m, sr2_h_mms.m',
     placeholder=True,
     params=[['Link', 'Protocol', 'Ends', 'Latency', 'Medium'],
             ['III-1', 'SV', 'MU to IED', '1 ms', 'Process bus'],
             ['III-2', 'GOOSE', 'A1 to B1', '4 ms', 'Substation LAN'],
             ['III-3', 'MMS', 'A1, B1 to gateway', '0.1 s', 'Substation LAN'],
             ['III-3', 'MMS', 'gateway to P', '0.1 s', 'Fibre'],
             ['Time sync', 'PTP IEEE 1588 power profile', 'all', '1 us class', 'Fibre']],
     why=['Inside the substation the IEC 61850 transfer time classes apply: trips and SV in 3 ms (TT6), reports in 100 ms. '
          'The values used are the design limits of these classes, so the model is conservative.'],
     refs=['02_IEC/SEL_Understanding_Validating_Ethernet_Networks_PAC_2014.pdf',
           '02_IEC/SEL_Station_Device_Network_Performance_Stress_2010.pdf',
           '02_IEC/ABB_Review_SR_IEC61850_Concept_2010.pdf',
           '04_SPLN/SPLN_S5.001-2-2022_Teleinformasi_Data_Distribusi.pdf'],
     code="""% one message on one link
t_arrival = t_send + latency + jitter * rand(rs);
lost = rand(rs) < loss || in_outage(link, t_send);
% delivered at the first solver step at or after t_arrival"""),
dict(id='2.3.2', title='Wide Area Network (Wireless Interface)', level=3, status='Built (phasor model)',
     files='sr2/matlab/env/sr2_comm_model.m, sr2_h_rgoose.m',
     placeholder=True,
     params=[['Link', 'Protocol', 'Ends', 'Latency', 'Medium'],
             ['III-4', 'MMS', 'A2, A3, L1 to P', '0.2 s', 'Private 5G APN + VPN'],
             ['III-5', 'R-GOOSE', 'relay pairs (BLK)', '10 ms', 'Fibre or 5G'],
             ['III-6', 'R-GOOSE', 'relay to DER (transfer trip)', '50 ms', 'Cellular'],
             ['III-7', 'MMS', 'DER to P', '0.2 s', 'Private 5G'],
             ['III-8, III-9', 'MMS', 'regulators, capacitors to P', '0.2 s', 'Private 5G'],
             ['III-10', 'DLMS', 'AMI meters to P', '0.2 s', 'AMI radio'],
             ['Backup path', '4G other operator + VPN', '', 'larger, swept', '']],
     why=['Field sites are spread along tens of kilometres and cannot be reached by layer-2 GOOSE, so they use routable R-GOOSE '
          'and MMS over a private 5G or 4G network with a VPN. Measured 5G latencies for IEC 61850 traffic are around 10 ms, '
          'so 10 ms for R-GOOSE and 200 ms for MMS reports are conservative design limits.'],
     refs=['06_Papers/Jafary_RGOOSE_over_5G_Energies_2022.pdf',
           '06_Papers/Kazme_5G_IEC61850_Latency_Energies_2025.pdf',
           '02_IEC/WPRC_Routable_GOOSE_SV_Overview_2021.pdf',
           '03_IEEE/5GPPP_Empowering_Vertical_Industries_5G_2020.pdf'],
     code="""link('RGOOSE', 'A2', 'A3', 0.010, 'III-5', false, 'Fibre');
link('MMS',    'A3', 'P',  0.200, 'III-4', true,  'Private 5G');"""),
dict(id='2.3.3', title='Control Center and SCADA', level=3, status='Built (phasor model)',
     files='sr2/matlab/sr2_step.m (adapt_unit), sr2_h_mms.m',
     placeholder=True,
     params=[['Function', 'Mechanism', 'Value'],
             ['Status of DER, regulators, capacitors', 'MMS buffered report (RPT)', 'integrity period 1 s'],
             ['Setting group change', 'MMS Operate on SGCB (dataset SG)', 'one command per relay'],
             ['Scheme computation time', 'measured from the scheme code', 'DS-1 about 1.6 to 3.1 s, LUT about 0.01 s'],
             ['Fallback hold time T_hold', 'keep last group, then default', '5 s (Tier III)'],
             ['SCADA (IEC 104) for operators', 'not in the protection loop', 'SPLN response 6 s, 10 s, 12 s']],
     why=['The central unit P sits in the control centre and holds the adaptive algorithm. It changes setting groups over MMS, '
          'which is the standard IEC 61850 service for setting group control. Operator SCADA over IEC 104 stays outside the '
          'protection loop because its response times (seconds) are too slow.'],
     refs=['06_Papers/Mederer_FailSafe_Adaptive_Protection_IEC61850_PESGM_2026.pdf',
           '06_Papers/Memon_Adaptive_Protection_IEC61850_Offline_Energies_2020.pdf',
           '02_IEC/IEC_60870-5-104_Interoperability_APP_V2_0_0_en.pdf',
           '04_SPLN/SPLN_S3.001-2021_Peralatan_SCADA.pdf'],
     code="""% central unit P
if status_changed
    t_ready = t + t_scheme;                 % computation time of the scheme
end
if t >= t_ready
    send('MMS', 'P', relay, struct('SG', group(relay)));
end"""),
dict(id='2.4', title='Simulation Platform', level=2, status='Phasor: built. EMT: to build',
     files='sr2/matlab/sr2_run.m, sr2_step.m, plant/sr2_build.m',
     figs=[('F07_simulation_platform.png', 'Plant, instrumentation, merging units, IED and communication in one loop')],
     blocks=[('powergui.png', 'powergui in discrete mode, Ts 50 us')],
     params=[['Parameter', 'Value', 'Basis'],
             ['Software', 'MATLAB R2024b Update 10, Simulink, Simscape, Simscape Electrical', 'Licensed'],
             ['Library', 'Specialized Power Systems (sps_lib)', ''],
             ['Solver', 'powergui Discrete, Tustin/Backward Euler', 'EMT'],
             ['Plant sample time', '50 us (20 kHz, 400 per cycle)', 'Resolves CT saturation'],
             ['MU sample time', '250 us (80 per cycle)', '9-2 LE'],
             ['Feedback to plant', 'Unit Delay, one step', 'Avoids algebraic loops'],
             ['Converter models', 'average value', 'No switching harmonics'],
             ['Parallel runs', 'parfor, 4 workers', 'Section 5.4']],
     why=['EMT is used instead of phasor mode because CT saturation, DC offset, breaker current-zero interruption and converter '
          'current limiting during the first cycles are all instantaneous-value effects that change the relay decision.',
          'The relay, merging unit and communication run in the same Simulink loop as the plant, so the closed loop (trip opens the '
          'breaker, the network changes, the relays see it) is exact to one step.'],
     refs=['06_Papers/Almas_Vanfretti_Relay_Testing_RT_HIL_IPST_2013.pdf',
           '06_Papers/Loenders_GOOSE_Performance_Testing_CHIL_KULeuven_2018.pdf'],
     code="""add_block('sps_lib/powergui', 'model/powergui');
set_param('model/powergui', 'SimulationMode', 'Discrete', 'SampleTime', '50e-6');"""),
# ------------------------------------------------------------------ 3
dict(id='3', title='Independent Variable', level=1, kind='text', body=[
    'Independent variables change from run to run. Their values and combinations are set by the campaign design of section 5.']),
dict(id='3.1', title='Distributed Energy Resources', level=2, kind='text', body=['Three DER technologies are modeled, each behind its own interface transformer.']),
dict(id='3.1.1', title='GFM Inverter Based PV Modeling', level=3, status='Phasor: built. EMT: average model to build',
     files='sr2/matlab/plant/sr2_der_defaults.m (type GFM)',
     figs=[('F13_der_gfm.png', 'Grid-forming control chain')],
     blocks=[('two_levelConverter.png', 'Two-Level Converter (average model)'), ('pv_array.png', 'PV Array')],
     params=[['Parameter', 'Value', 'Basis'],
             ['Control', 'voltage source behind virtual impedance, P-f and Q-V droop', 'GFM'],
             ['Virtual impedance', 'Rv 0.02 pu, Xv 0.15 pu', 'Model'],
             ['Current limit', '1.3 pu', 'GFM practice 1.2 to 1.5 pu'],
             ['Use', 'island case: GFM at 824 carries 60 % of the DER rating', 'Campaign C1b'],
             ['Ride-through', 'category III, simplified', 'IEEE 1547-2018 Tables 13 and 16'],
             ['Anti-islanding', 'trip within 2 s of island formation', 'IEEE 1547-2018 8.1.1']],
     why=['A grid-forming inverter is the only source that can hold voltage and frequency when the feeder is islanded, so the '
          'island cases need it. Its fault current is limited to about 1.2 to 1.5 times rated current, which is the reason '
          'overcurrent relays become blind in an island.',
          'IEEE 1547-2018 requires an unintentional island to be detected and the DER to trip within 2 s. The island cases '
          '(C1b) are an intentional island held by the GFM, so the 2 s trip is disabled there and kept for the GFL units in '
          'grid-connected cases.'],
     refs=['03_IEEE/IEEE_Std_1547-2018_DER_Interconnection.pdf',
           '03_IEEE/NREL_Research_Roadmap_Grid-Forming_Inverters_2020.pdf',
           '03_IEEE/UNIFI_Specifications_GFM_IBR_v2_2024.pdf',
           '03_IEEE/NERC_GFM_Functional_Specification_BESS_2023.pdf',
           '06_Papers/Baeckeland_Overcurrent_Limiting_GFM_Inverters_Review_IEEE-TPEL_2024.pdf'],
     code="""w = w0 - mp * (P - Pset);  E = E0 - mq * (Q - Qset);
theta = theta + w * Ts;
I = (E*exp(1j*theta) - V) / (Rv + 1j*Xv);
if abs(I) > 1.3, I = 1.3 * I / abs(I); end    % current limit"""),
dict(id='3.1.2', title='GFL Inverter Based PV Modeling', level=3, status='Phasor: built. EMT: average model to build',
     files='sr2/matlab/plant/sr2_der_defaults.m (type GFL)',
     figs=[('F14_der_gfl.png', 'Grid-following control chain')],
     blocks=[('pll.png', 'PLL (3ph)'), ('two_levelConverter.png', 'Two-Level Converter (average model)')],
     params=[['Parameter', 'Value', 'Basis'],
             ['Control', 'current source, SRF-PLL on positive sequence', 'GFL'],
             ['Current limit', '1.2 pu', 'Inverter fault current 1.1 to 1.2 pu'],
             ['Fault ride-through', 'reactive current priority, k_q 2', 'Grid code reactive current table'],
             ['Negative sequence injection', 'off (option k2 2)', 'Option'],
             ['Response lag', 'first order, one cycle', 'Model'],
             ['UV1 / UV2 trip', '0.88 pu 21 s / 0.50 pu 2 s', 'IEEE 1547-2018 Table 13'],
             ['OV1 / OV2 trip', '1.10 pu 13 s / 1.20 pu 0.16 s', 'IEEE 1547-2018 Table 13'],
             ['Ride-through 0.50 to 0.88 pu', 'mandatory operation, 10 to 20 s', 'IEEE 1547-2018 Table 16'],
             ['Below 0.50 pu', 'current injection kept', 'Table 16 note c, assumption'],
             ['Power factor', '1.0', 'Case translation']],
     why=['Most rooftop and utility PV in Indonesia is grid following. It injects a controlled current with a small fault '
          'contribution (1.1 to 1.2 pu), mostly reactive during faults. This small, phase-controlled current is what causes '
          'blinding and the failure of the directional element to see the DER as a source.',
          'The trip and ride-through values are the category III defaults of IEEE 1547-2018 (Tables 13 and 16). Below 0.50 pu '
          'category III asks for momentary cessation, which would remove the DER current during a close fault. Note c of Table 16 '
          'lets the operator move that threshold to allow dynamic voltage support, and the Indonesian grid code asks for reactive '
          'current during faults, so the model keeps injecting. This is an assumption: with momentary cessation the GFL '
          'contribution, and with it the blinding, would be smaller.'],
     refs=['03_IEEE/IEEE_Std_1547-2018_DER_Interconnection.pdf',
           '03_IEEE/NREL_Fault_Characteristics_Inverter-Based_DG_2010.pdf',
           '03_IEEE/NERC_Reliability_Guideline_BPS_IBR_Performance_2018.pdf',
           '03_IEEE/PNNL_IBR_Negative-Sequence_Current_Review_2024.pdf',
           '06_Papers/Cao_Review_Control-Based_Protection_IBR_PowerTech_2023.pdf',
           '05_GridCode/Permen_ESDM_02-2024_PLTS_Atap_2024.pdf'],
     code="""Iq = kq * max(0, 0.9 - V1);                   % reactive priority during dips
Id = min(P/V1, sqrt(max(1.2^2 - Iq^2, 0)));    % limit 1.2 pu
I_ref = (Id - 1j*Iq) * exp(1j*theta_pll);"""),
dict(id='3.1.3', title='Synchronous Generator Modeling', level=3, status='Phasor: built. EMT: to build',
     files='sr2/matlab/plant/sr2_der_defaults.m (type SG)',
     figs=[('F15_der_sg.png', 'SG equivalent and the decay of its fault contribution')],
     blocks=[('sync_machine.png', 'Synchronous Machine pu Standard'), ('excitation.png', 'Excitation System')],
     params=[['Parameter', 'Symbol', 'Value', 'Basis'],
             ['Subtransient reactance', "X''d", '0.15 pu', 'Small SG 0.09 to 0.17 pu'],
             ['Transient reactance', "X'd", '0.25 pu', 'Small SG 0.13 to 0.20 pu (conservative)'],
             ['Synchronous reactance', 'Xd', '1.0 pu', ''],
             ['Time constants', "T''d, T'd", '0.03 s, 0.6 s', ''],
             ['Armature resistance', 'Ra', '0.01 pu', ''],
             ['Inertia', 'H', '1.0 s', 'Small unit'],
             ['Excitation', '', 'constant (EMT: Excitation System block optional)', '']],
     why=['A synchronous generator (small hydro or biomass) gives the largest fault contribution, several times rated current, '
          'decaying from subtransient to transient values within the time a relay needs to operate. It is the worst case for '
          'loss of coordination and sympathetic tripping.'],
     refs=['06_Papers/SINTEF_Reigstad_Fault_Current_Contribution_DG_2016.pdf',
           '03_IEEE/NERC_Inter-Entity_Short-Circuit_Model_2022.pdf'],
     builtin='Synchronous Machine pu Standard with the reactances and time constants of the table; mechanical power Pm constant; '
             'field voltage from the Excitation System block or a constant.'),
dict(id='3.1.4', title='Transformer Interface', level=3, status='Phasor: built. EMT: to build',
     files='sr2/matlab/network/sr2_network_defaults.m (der_xfmr)',
     figs=[('F16_der_interface_tx.png', 'DER interface transformer and its zero-sequence effect')],
     blocks=[('transformer_2w.png', 'Three-Phase Transformer (Two Windings), Yg on 20 kV, D on DER side')],
     params=[['Parameter', 'Value', 'Basis'],
             ['Connection', 'YgD (grounded star on 20 kV)', 'Decided with the user'],
             ['Impedance', 'R 0.01 pu, X 0.06 pu on DER rating', 'Typical'],
             ['Island case GFL', 'DYg', 'Case C1b'],
             ['Rating', 'equal to the DER rating', '']],
     why=['The winding connection decides whether the DER becomes a zero-sequence source. A grounded star on the 20 kV side gives '
          'a path for ground fault current at the DER bus, which shares the residual current with the substation NGR and '
          'reduces the 3I0 seen by the upstream 51N. This is a real and common protection problem, so it is kept.'],
     refs=['03_IEEE/EPRI_Survey_Distribution_Protection_DG_Integration_2013.pdf',
           '06_Papers/SEL_Behrendt_Protection_Unexpected_Delta_Sources_2002.pdf'],
     builtin='Three-Phase Transformer (Two Windings): Winding 1 Yg (20 kV), Winding 2 Delta (DER side), nominal power equal to the DER rating.'),
dict(id='3.1.5', title='Variation of Penetration and Location', level=3, status='Phasor: built. Generator C1 to C4: to build',
     files='sr2/matlab/poc/poc_scenario.m',
     figs=[('F17_der_penetration_location.png', 'Latin square of placement, penetration and load in C1a')],
     placeholder=True,
     params=[['Factor', 'Values', 'Notes'],
             ['Placement (grid)', 'SG or GFL at 806, 828, 840, 848, B03', '10 placements'],
             ['Placement (island)', 'GFM at 824 (60 %) + GFL at 806, 840 or 848 (40 %)', '3 placements, islanded from t = 0'],
             ['Penetration, design', '20, 40, 60, 80, 100, 120 %', 'percent of 1,769 kW'],
             ['Penetration, in between', '30, 70, 110 %', 'C1d'],
             ['Penetration, out of domain', '150 %', 'C3c'],
             ['DER rating', 'S = 1,769 kW x p / 100, power factor 1', '']],
     why=['Penetration and location are the two DER factors that change fault current distribution the most. Locations are '
          'chosen to put a DER upstream, inside and downstream of each protection zone, and on the neighbouring feeder.'],
     refs=['06_Papers/Norshahrani_Protection_Strategies_Renewable_DG_Energies_2017.pdf',
           '06_Papers/Singh_Protection_Coordination_DER_Review_PCMP_2017.pdf',
           '05_GridCode/Permen_ESDM_02-2024_PLTS_Atap_2024.pdf'],
     code="""for s = 0:29                      % C1a Latin square
    k = floor(s/3);                % placement 0..9
    i = mod(s, 6);                 % penetration index
    l = mod(s + floor(s/6), 3);    % load index
end"""),
dict(id='3.2', title='Fault (Short Circuit)', level=2, kind='text', body=['Faults are applied with the built-in Three-Phase Fault block at the campaign buses.']),
dict(id='3.2.1', title='SLG, LLG, LLLG, and LLL Modeling', level=3, status='Phasor: built (LG, LL, LLG, LLLG, LLL). EMT: built-in block',
     files='sr2/matlab/plant/sr2_scenario.m, sr2_netlist.m',
     figs=[('F18_fault_types.png', 'Fault connections with fault resistance Ron and ground resistance Rg')],
     blocks=[('fault.png', 'Three-Phase Fault')],
     inside=[('fault_inside.png', 'Inside the built-in Three-Phase Fault')],
     params=[['Type', 'Phases', 'Ground', 'Block setting'],
             ['SLG', 'a', 'yes', 'FaultA on, GroundFault on'],
             ['LLG', 'a, b', 'yes', 'FaultA, FaultB on, GroundFault on'],
             ['LLLG', 'a, b, c', 'yes', 'all phases, GroundFault on'],
             ['LLL', 'a, b, c', 'no', 'all phases, GroundFault off'],
             ['Inception', 't_on 0.2 s (static) or t_f (dynamic)', '', 'SwitchTimes'],
             ['Duration', 'until cleared', '', '']],
     why=['These four types are the DP-2 fault types. SLG is the most frequent fault on overhead lines and the hardest for the '
          'neutral element; LLL gives the highest current and tests the phase element and CT saturation.'],
     refs=['02_IEC/Schneider_CT158_CalculationShortCircuitCurrents_2000.pdf'],
     code="""set_param('model/Fault848', 'FaultA', 'on', 'FaultB', 'off', 'FaultC', 'off', ...
    'GroundFault', 'on', 'FaultResistance', '20', 'GroundResistance', '0.001', ...
    'SwitchTimes', '[0.2]');"""),
dict(id='3.2.2', title='Variation of Fault Impedance and Location', level=3, status='Phasor: built',
     files='sr2/matlab/poc/poc_scenario.m',
     figs=[('F19_fault_locations.png', 'Fault buses of the campaign')],
     placeholder=True,
     params=[['Factor', 'Values'],
             ['Buses', '812, 830, 834, 848, B04; 822 for SLG only'],
             ['Rf for SLG and LLG', '0 and 20 ohm'],
             ['Rf for LLLG and LLL', '0 ohm'],
             ['Variants', '32 (5 buses x 6 + 822 x 2)'],
             ['Core variants (C1d, C4)', '8: buses 812, 834, 848, B04 x {SLG Rf 0, LLL}']],
     why=['The buses cover every protection zone (A2, A3, L1, B1 and the far end) and the far end of each lateral. A fault '
          'resistance of 20 ohm is a moderate value well inside the coverage of a 300 A grounded system (about 70 ohm), so '
          'relays should still see it; larger values belong to high-impedance fault detection, which is outside the scope.'],
     refs=['06_Papers/SEL_Hou_Fault_Resistance_Coverage_Grounding_Methods_2010.pdf',
           '06_Papers/SEL_Hou_High-Impedance_Fault_Detection_Field_Tests_2009.pdf'],
     code="""V = {};
for b = {'812','830','834','848','B04'}
    V = [V; {b{1},'SLG',0; b{1},'SLG',20; b{1},'LLG',0; b{1},'LLG',20; b{1},'LLLG',0; b{1},'LLL',0}];
end
V = [V; {'822','SLG',0; '822','SLG',20}];     % 32 variants"""),
dict(id='3.3', title='Load Modeling', level=2, kind='text', body=['Loads are static and set per run.']),
dict(id='3.3.1', title='Static Load Modeling', level=3, status='Phasor: built. EMT: built-in block',
     files='sr2/matlab/network/sr2_network.m (loads)',
     figs=[('F20_load_model.png', 'Constant impedance delta load and the load levels')],
     blocks=[('parallel_rlc_load.png', 'Three-Phase Parallel RLC Load')],
     params=[['Parameter', 'Value', 'Basis'],
             ['Model', 'constant impedance (Z)', 'Protection time scale'],
             ['Connection', 'delta (phase to phase)', 'Three-wire network'],
             ['Phase share', 'IEEE 34 phase k load placed between k and k+1', 'Conversion'],
             ['Distributed loads', 'half to each segment end', 'IEEE 34 practice'],
             ['Feeder A peak', '1,769 kW', 'IEEE 34'],
             ['Feeder B peak', '465 kW', 'SimRELAY addition']],
     why=['During a fault the voltage dips deeply, and constant power loads would draw unrealistic currents. Constant impedance is '
          'the usual choice for protection studies and keeps the EMT model linear for the loads.'],
     refs=['03_IEEE/NREL_ZIP_Time-Voltage-Dependent_Load_Profiles_2021.pdf'],
     builtin='Three-Phase Parallel RLC Load, configuration Delta, nominal voltage 20 kV, active and inductive reactive power from the table scaled by the load level.'),
dict(id='3.3.2', title='Variation of Load Level Percentage', level=3, status='Phasor: 40, 70, 100 % built; 55, 85 % to build',
     files='sr2/matlab/network/sr2_ieee34_source.m (load_levels)',
     placeholder=True,
     params=[['Level', 'Name', 'Use'],
             ['40 %', 'min_siang', 'design'],
             ['55 %', '', 'in between (C1d)'],
             ['70 %', 'menengah', 'design'],
             ['85 %', '', 'in between (C1d)'],
             ['100 %', 'puncak_malam', 'design, BASE setting'],
             ['Step 40 to 100 %', 'event', 'C2 dynamic (to build)']],
     why=['Load level moves the 51 pickup: a pickup set for minimum load trips on peak load, and one set for peak load is blind '
          'to small faults. Three design levels and two in-between levels test both the setting groups and their interpolation.'],
     refs=['03_IEEE/NREL_ZIP_Time-Voltage-Dependent_Load_Profiles_2021.pdf'],
     code="""levels = struct('min_siang', 0.40, 'menengah', 0.70, 'puncak_malam', 1.00);
P = P_peak * levels.(name);  Q = Q_peak * levels.(name);"""),
# ------------------------------------------------------------------ 4
dict(id='4', title='Adaptive Protection Modeling', level=1, kind='text', body=[
    'The relay core is the same in every scheme (section 2.2.3). A scheme only decides the setting values and how they reach '
    'the relay. Four adaptive schemes are compared with the frozen baseline.']),
dict(id='4.1', title='Adaptivity Modeling of Outer Loop and Group Setting Framework', level=2, status='Built (phasor model)',
     files='sr2/matlab/sr2_step.m (adapt_unit), dut/sr2_dut_ocr.m',
     figs=[('F21_adaptive_outer_loop.png', 'Outer loop from condition change to the new setting group')],
     placeholder=True,
     params=[['Step', 'Mechanism', 'Time'],
             ['Condition change', 'DER in or out, load step', 't_c'],
             ['Report', 'MMS RPT from DER to P', '0.2 s'],
             ['Computation', 'scheme code at P', 'DS-1 1.6 to 3.1 s, LUT 0.01 s'],
             ['Command', 'MMS Operate SG to each relay', '0.2 s'],
             ['Activation', 'relay switches group, 51 progress kept', 't_a'],
             ['Adaptation time', 't_adapt = t_a - t_c', 'G-2'],
             ['Fallback', 'hold last group T_hold 5 s, then default group', 'D-2']],
     why=['Adaptivity is an outer loop around fixed relays: the inner loop (trip) stays local and fast, the outer loop changes '
          'settings in seconds. This separation is what makes the scheme safe when communication fails: the relay keeps tripping '
          'with its last valid group.'],
     refs=['06_Papers/Mederer_FailSafe_Adaptive_Protection_IEC61850_PESGM_2026.pdf',
           '06_Papers/Coffele_Adaptive_Overcurrent_Distribution_IEEE_TPWRD_2015.pdf',
           '03_IEEE/ORNL_Adaptive_Protective_Relay_Settings_Vision_2022.pdf'],
     code="""case 'SG'                                  % in the relay
    S = groups(cmd.group);                  % new pickups and TMS
    % keep st.prog: a running 51 timer is not reset by a group change"""),
dict(id='4.2', title='Baseline Condition of Frozen Setting', level=2, status='Built',
     files='sr2/matlab/poc/poc_settings.m (base)',
     figs=[('F24_base_tcc.png', 'BASE phase settings computed at peak load without DER')],
     placeholder=True,
     params=[['IED', 'Ip phase (A)', 'TMS phase', 'In (A)', 'TMS neutral', '50P (A)', '50N (A)'],
             ['A1', '92', '0.13', '46', '0.12', '563', '194'],
             ['A2', '74', '0.09', '37', '0.08', '288', '121'],
             ['A3', '46', '0.05', '23', '0.05', 'off', 'off'],
             ['L1', '15', '0.05', '7', '0.05', 'off', 'off'],
             ['B1', '23', '0.10', '11', '0.10', 'off', 'off']],
     why=['BASE is what a utility engineer sets today: one study at peak load without DER, pickup 1.5 times load, TMS from the '
          'downstream end with a CTI of 0.3 s. It is the reference that every adaptive scheme must beat, and it is not part of '
          'the selection.',
          'Values above come from the current (phasor) study and will be recomputed with the EMT model and the 67P element.'],
     refs=['02_IEC/IEC_60255-151_Overcurrent_Protection_Functional_Requirements_2009.pdf',
           '02_IEC/ABB_DAHandbook_8-2_RelayCoordination_2011.pdf',
           '05_GridCode/Permen_ESDM_20-2020_Aturan_Jaringan_Grid_Code_2020.pdf',
           '06_Papers/Wibisono_SettingOCRGFRRecloserGIRawalo_Transient_2020.pdf'],
     code="""p51 = max(1.5 * I_load, 10);
n51 = max([2 * I0_unbalance, 0.75 * I_load, 6]);
TMS_up = max(TMS_up, (t_down + CTI) / (0.14 / (M_up^0.02 - 1)));  % CTI 0.3 s"""),
dict(id='4.3', title='Look Up Table Design', level=2, status='Built',
     files='sr2/matlab/poc/poc_lut.m (build1, select1, build2, select2)',
     figs=[('F22_lut_design.png', 'LUT-1 clustering and LUT-2 interpolation')],
     placeholder=True,
     params=[['Item', 'LUT-1', 'LUT-2'],
             ['Training states', '276 (13 placements x 7 penetrations x 3 loads + 3 no DER)', 'grid per placement'],
             ['Offline settings', 'DS-1 per training state', 'DS-1 at grid points'],
             ['Table', 'K = 4 groups per IED (k-means, medoid)', 'load {40, 100} % x penetration {0, 50, 100, 150} %'],
             ['Online input', 'state vector, 14 values', 'load x, penetration y'],
             ['Online rule', 'nearest training state, its group', 'bilinear interpolation, clamped'],
             ['Delivered by', 'P, MMS SG command', 'P, MMS settings']],
     why=['Lookup tables move the heavy study offline: the online step is a table search that takes milliseconds. LUT-1 limits '
          'the relay to a few real setting groups, as most relays allow four; LUT-2 gives a continuous setting but needs the '
          'relay to accept new values.'],
     refs=['06_Papers/Memon_Adaptive_Protection_IEC61850_Offline_Energies_2020.pdf',
           '06_Papers/GutierrezRojas_Review_Adaptive_Protection_Communications_arXiv_2020.pdf'],
     code="""[~, k] = min(sum((F - x).^2, 2));   % LUT-1: nearest training state
g = group_of(k);
s = (s11*(x2-x)*(y2-y) + s21*(x-x1)*(y2-y) + s12*(x2-x)*(y-y1) + s22*(x-x1)*(y-y1)) ...
    / ((x2-x1)*(y2-y1));                % LUT-2: bilinear"""),
dict(id='4.4', title='Dynamic Study Design', level=2, status='Built',
     files='sr2/matlab/poc/poc_settings.m (ds1), poc_study.m; dut/sr2_dut_ocr.m (learn, blk, d50)',
     figs=[('F23_ds_design.png', 'DS-1 central study and DS-2 local adaptation')],
     placeholder=True,
     params=[['Item', 'DS-1 (central)', 'DS-2 (local)'],
             ['Where', 'central unit P', 'inside each relay'],
             ['Input', 'present state: DER, load, island', 'measured load current, BLK from downstream'],
             ['Method', 'short-circuit study, pickups, TMS fixed-point iteration', 'pickup 1.5 x load, 50 delay 40 ms, blocking'],
             ['Studied faults', 'LLL Rf 0, SLG Rf 0 and 20 at every bus', 'none'],
             ['Limits', 'TMS 0.05 to 1.5, CTI 0.3 s, speed bound 0.9 max(2 t_ref, t_ref + 0.2 s)', 'never below BASE'],
             ['Deviation from DP-2', 'fixed-point iteration instead of linear optimisation', 'load-based pickup instead of RLS Thevenin']],
     why=['DS-1 recomputes the coordination for the actual state, which is the most accurate scheme but the slowest and fully '
          'dependent on communication. DS-2 needs no central unit: each relay learns its own load and uses blocking signals '
          'from downstream, so it keeps working when the WAN is down.'],
     refs=['06_Papers/Coffele_Adaptive_Overcurrent_Distribution_IEEE_TPWRD_2015.pdf',
           '06_Papers/Singh_Protection_Coordination_DER_Review_PCMP_2017.pdf'],
     code="""TMS(:) = 0.05;
for it = 1:200                                   % fixed-point iteration
    old = TMS;
    for c = constraints                           % u upstream of d, fault k
        TMS(c.u) = max(TMS(c.u), (t_op(c.d, TMS) + CTI) / k1(c.u));
    end
    TMS = min(max(TMS, 0.05), 1.5);
    if max(abs(TMS - old)) < 1e-6, break; end
end
TMS = ceil(TMS * 100) / 100;"""),
# ------------------------------------------------------------------ 5
dict(id='5', title='Campaign Design and Simulation', level=1, kind='text', body=[
    'A campaign is a loop over test cases, protection schemes and communication conditions. Every combination is one run with a '
    'fixed case ID, so the runner can resume. Totals and timing are in section 5.4.']),
dict(id='5.1', title='Simulation Modeling and Event Entrance', level=2, status='DER events built; load step to build',
     files='sr2/matlab/plant/sr2_scenario.m (events, trip_at, connect_at)',
     figs=[('F25_event_timeline.png', 'Structure of a dynamic run')],
     placeholder=True,
     params=[['Time', 'Meaning', 'Value'],
             ['t = 0', 'start after initialisation', 'steady state from load flow'],
             ['t_c', 'condition change (event)', '0.5 s'],
             ['Delta', 't_f - t_c', '0.05, 0.2, 0.5, 1, 2, 5, 10, 20 s'],
             ['t_f', 'fault inception', 't_c + Delta'],
             ['T', 'end of run', 't_f + 3 s'],
             ['Events', 'DER connects, DER trips, load 40 to 100 %', 'C2']],
     why=['A run is static (fault only) or dynamic (condition change, then fault). The dynamic runs measure how long the '
          'protection is exposed: if the fault comes before the new group is active, the old group must still protect.'],
     refs=['06_Papers/Mederer_FailSafe_Adaptive_Protection_IEC61850_PESGM_2026.pdf'],
     code="""sc.ders(1).connect_at = 0.5;       % DER connects at t_c
sc.faults = struct('bus','848','type','SLG','phases','a','rf',0, ...
                   't_on', 0.5 + Delta, 't_off', inf);
sc.T = 0.5 + Delta + 3;"""),
dict(id='5.1.1', title='Complete Combination of Steady State Pre-Condition', level=3, status='To build (generator)',
     files='planned: sr2/matlab/campaign/cmp_cases.m',
     figs=[('F17_der_penetration_location.png', 'C1a Latin square (same as Figure 3.5)')],
     placeholder=True,
     params=[['Group', 'Construction', 'Cases', 'Schemes', 'Runs'],
             ['C1a grid', '30 states (Latin square) x 32 fault variants', '960', '5', '4,800'],
             ['C1b island', '3 locations x {60, 120} % x 21 variants Rf 0', '126', '5', '630'],
             ['C1c anchor', 'no DER: 3 loads x 32 variants', '96', 'BASE', '96'],
             ['C1d in between', '10 placements x {30, 70, 110} % x {55, 85} % x 8 core variants', '480', 'LUT-1, LUT-2', '960']],
     why=['The full factorial of 10 placements, 6 penetrations and 3 loads is 180 states; with 32 fault variants and 5 schemes it '
          'would be 28,800 runs. A Latin square keeps every penetration and every load level balanced with 30 states, which '
          'cuts the runs by a factor of 6 without losing any main effect.'],
     refs=['03_IEEE/NIST_SEMATECH_eHandbook_Ch5_Process_Improvement_DOE_2012.pdf',
           '03_IEEE/Sandia_Helton_Davis_Latin_Hypercube_Sampling_SAND2001-0417_2002.pdf'],
     code="""id = sprintf('C1a-%s-P%d-L%d-V%02d', placement, pen, load, v);   % fixed case ID"""),
dict(id='5.1.2', title='Example for Sudden Group Setting Change', level=3, status='Built (DER events)',
     files='sr2/matlab/sr2_step.m (adapt_unit)',
     figs=[('F25_event_timeline.png', 'Fault after and within the communication delay window')],
     placeholder=True,
     params=[['Case', 'Condition', 'Expected'],
             ['Fault after the window', 'Delta > t_adapt', 'new group active, adaptive scheme clears correctly'],
             ['Fault within the window', 'Delta < t_adapt', 'old group active, failure possible'],
             ['Vulnerable window', 'smallest Delta without failure', 'reported per scheme'],
             ['Pairs', '6 (state, fault) pairs chosen from C1a', 'largest setting change, BASE failed']],
     why=['These two examples show the core risk of adaptive protection: there is always a window between the change of the '
          'network and the activation of the new settings. The campaign measures that window instead of assuming it is zero.'],
     refs=['06_Papers/Mederer_FailSafe_Adaptive_Protection_IEC61850_PESGM_2026.pdf',
           '06_Papers/Coffele_Adaptive_Overcurrent_Distribution_IEEE_TPWRD_2015.pdf'],
     code="""for Delta = [0.05 0.2 0.5 1 2 5 10 20]
    r = run_case(pair, event, Delta);
    ok(Delta) = isempty(r.codes);
end
window = min(Delta(ok));"""),
dict(id='5.1.3', title='Example for Data Losses and Bad Data Injection', level=3, status='Loss and latency built; noise to build',
     files='sr2/matlab/env/sr2_link.m, sr2_comm_defaults.m',
     figs=[('F26_data_loss_bad_data.png', 'Data faults D1 to D4')],
     placeholder=True,
     params=[['Code', 'Data fault', 'Application'],
             ['D1', 'latency x 3', 'every Tier III link'],
             ['D2', 'loss 10 %', 'probability per message 0.1'],
             ['D3', 'loss 30 %', 'probability per message 0.3'],
             ['D4', 'noise', 'SV: Gaussian 1 % of nominal; state vector: 5 % on analog values'],
             ['Seed', 'hash(case ID, scheme, data fault)', 'repeatable runs']],
     why=['An adaptive scheme adds a new failure path: wrong or late data can select a wrong group. These four faults test '
          'resilience (G-3) and are reproducible through fixed random seeds.'],
     refs=['06_Papers/GutierrezRojas_Adaptive_Protection_Cyber_Attacks_TCSII_2023.pdf',
           '06_Papers/Kazme_5G_IEC61850_Latency_Energies_2025.pdf'],
     code="""rs = RandStream('mt19937ar', 'Seed', seed);
if rand(rs) < loss, return; end              % message lost
t_arrival = t_send + 3 * latency;             % D1"""),
dict(id='5.1.4', title='Example for Out of Domain Fixed Variable', level=3, status='To build',
     files='planned: campaign C3c',
     figs=[('F27_out_of_domain.png', 'Out-of-domain states')],
     placeholder=True,
     params=[['State', 'Values', 'Cases'],
             ['DER at untrained buses', 'SG and GFL at 824 and 890 x {60, 120} %', '8 states x 8 core variants'],
             ['Penetration beyond design', '10 grid placements at 150 %', '10 states x 8 core variants'],
             ['Schemes', 'DS-1, DS-2, LUT-1, LUT-2', '576 runs']],
     why=['A lookup table is only valid inside the states it was built from. These cases check what each scheme does outside '
          'that domain, where LUT schemes must fall back to a nearest group.'],
     refs=['06_Papers/GutierrezRojas_Review_Adaptive_Protection_Communications_arXiv_2020.pdf'],
     code="""ood = [cartesian({'SG','GFL'}, {'824','890'}, [60 120]);
       cartesian(placements, 150)];"""),
dict(id='5.2', title='Baseline Condition of Frozen Setting', level=2, status='Built (PoC)',
     files='sr2/matlab/poc/poc_run.m',
     placeholder=True,
     params=[['Item', 'Value'],
             ['Scheme', 'BASE (section 4.2)'],
             ['Communication', 'none (Tier I behaviour)'],
             ['Runs', 'C1a, C1b (as one of 5 schemes), C1c anchors'],
             ['Role', 'reference failure rate; anchor times t_ref for F-1C']],
     why=['The baseline runs come first because F-1C needs the anchor time t_ref of the same fault without DER.'],
     refs=['07_Project/Numerical_Study_Protection_Failure_IEEE34.pdf'],
     code="""cases = cmp_cases('C1c');                % anchors first
parfor k = 1:numel(cases), poc_run(cases(k), 'base'); end"""),
dict(id='5.3', title='Adaptive Protection Main Campaign', level=2, status='To build (runner)',
     files='planned: sr2/matlab/campaign/cmp_run.m',
     figs=[('F28_campaign_runs.png', 'Runs per group')],
     placeholder=True,
     params=[['Group', 'Purpose', 'Runs'],
             ['C1a, C1b', 'reliability G-1', '5,430'],
             ['C1c', 'anchors', '96'],
             ['C1d', 'interpolation L-1', '960'],
             ['C2', 'speed and adaptation G-2', '720'],
             ['C3a, C3b, C3c', 'resilience G-3, out of domain', '1,344'],
             ['C4', 'no communication D-2', '480'],
             ['Total', '', '9,030']],
     why=['Each group answers one DP-2 criterion, so no run is wasted on a question nobody asks.'],
     refs=['07_Project/DP2_Kelompok_15_revisi3.1.pdf'],
     code="""for g = {'C1c','C1a','C1b','C1d','C2','C3a','C3b','C3c','C4'}
    tasks = cmp_tasks(g{1});
    tasks = tasks(~exist_record(tasks));     % resume
    parfor k = 1:numel(tasks), cmp_one(tasks(k)); end
end"""),
dict(id='5.4', title='Computing Resources and Run Time Estimate', level=2, kind='table', body=[
    'Target machine: campus PC Dell Precision 5820, Intel Xeon W-2223 (4 cores, 8 threads, 3.6 GHz), 32 GB RAM, about 2.5 TB '
    'free disk. Simscape does not use the GPU. Use 4 workers (one per physical core). The numbers are estimates and must be '
    'calibrated with a 40-run pilot once the EMT model exists.'],
    params=[['Item', 'Optimistic', 'Realistic', 'Pessimistic'],
            ['EMT sample time', '50 us', '50 us', '20 us'],
            ['Slower than real time', '10 x', '40 x', '150 x'],
            ['Time per run', 'about 25 s', 'about 90 s', 'about 6.5 min'],
            ['Workers', '4', '4', '3 (RAM)'],
            ['RAM used', 'about 12 GB', 'about 16 GB', 'about 18 GB'],
            ['Total time (incl. builds, 10 % reruns)', 'about 22 h', 'about 77 h (3.2 days)', 'about 390 h (16 days)'],
            ['Waveforms kept', 'failed runs + 5 % sample', 'all runs at 4 kHz + 10 % at full rate', 'all runs at full rate'],
            ['Disk (incl. about 10 GB Simulink cache)', 'about 20 GB', 'about 80 GB', 'about 380 GB']]),
# ------------------------------------------------------------------ 6
dict(id='6', title='Post Processing', level=1, kind='text', body=[
    'Every run produces one record. Post processing turns records into codes, then into scores and figures (Figure 6.1).'],
    figs=[('F29_postprocessing_pipeline.png', 'Post-processing pipeline')]),
dict(id='6.1', title='Behavior Reference', level=2, status='Built',
     files='sr2/matlab/poc/poc_hunter.m (path, primary, backup); sr2_app_run.m (ground truth)',
     figs=[('F31_behavior_reference_path.png', 'Fault path and expected primary and backup for a fault at 848')],
     placeholder=True,
     params=[['Item', 'Definition'],
             ['Fault path', 'from the fault bus up to bus 800 (radial parents)'],
             ['Primary P', 'first IED on the path'],
             ['Backup B', 'second IED on the path'],
             ['Downstream of P', 'zone that is de-energised when P opens (F-2D, information only)'],
             ['Must trip', 'P, or B when P fails'],
             ['Anchor t_ref', 'primary time of the same fault without DER, BASE setting'],
             ['Valid window', 't_on to T + 0.05 s']],
     why=['The behavior reference is the oracle: what a correct protection system would do for this fault. Every code of the '
          'fault identifier is a difference between the run and this reference.'],
     refs=['02_IEC/SEL_Line_Protection_Redundancy_Reliability_2011.pdf',
           '03_IEEE/ORNL_NERC_Misoperations_Review_2021.pdf'],
     code="""up = {}; b = fault_bus;
while isKey(parent, b)
    if isKey(ied_at, b), up{end+1} = ied_at(b); end   %#ok<AGROW>
    b = parent(b);
end
P = up{1}; B = up{2};"""),
dict(id='6.2', title='Fault Identifier', level=2, status='Built (F-4 to build with 67P)',
     files='sr2/matlab/poc/poc_hunter.m',
     figs=[('F30_fault_identifier_codes.png', 'Failure codes in evaluation order')],
     placeholder=True,
     params=[['Code', 'Rule', 'In G-1'],
             ['NT', 'relay outside the path trips on 51 that picked up before t_on', 'yes (pending user decision)'],
             ['F-1A', 'primary never picks up', 'yes'],
             ['F-1B', 'primary picks up, nothing clears in the window', 'yes'],
             ['F-1C', 't_P - t_on > max(2 t_ref, t_ref + 0.2 s)', 'yes'],
             ['F-2', 'relay outside the path trips, its zone stays energised', 'yes'],
             ['F-2D', 'relay downstream of P trips', 'no, information'],
             ['F-3', 'upstream trips before P, or t_U - t_P < CTI, or backup margin < CTI', 'yes'],
             ['F-4', '67P operates for a reverse fault', 'yes (new with DOCR)'],
             ['F-6', 'fault current > 1 A 0.1 s after the path breaker opens', 'no, reported'],
             ['Confusion matrix', 'TP, FN, FP, TN per relay', 'dependability, security']],
     why=['Codes follow the failure modes of conventional protection under DER and map to the NERC misoperation categories '
          '(failure to trip, slow trip, unnecessary trip). F-4 becomes active now that the phase element is directional.'],
     refs=['06_Papers/Norshahrani_Protection_Strategies_Renewable_DG_Energies_2017.pdf',
           '03_IEEE/ORNL_NERC_Misoperations_Review_2021.pdf',
           '02_IEC/SEL_Line_Protection_Redundancy_Reliability_2011.pdf'],
     code="""if ~pickup(P),                         code = 'F-1A';
elseif ~any(trip_in_window),            code = 'F-1B';
elseif t(P) - t_on > max(2*t_ref, t_ref + 0.2), code = 'F-1C';
end
dependability = TP / (TP + FN);  security = TN / (TN + FP);"""),
dict(id='6.3', title='Scoring', level=2, status='To build',
     files='planned: sr2/matlab/campaign/cmp_score.m',
     placeholder=True,
     params=[['Criterion', 'Data', 'Value', 'Weight'],
             ['G-1', 'C1a + C1b', 'percent of runs without F-1, F-2, F-3, F-4, NT', '25 %'],
             ['G-2', 'C1, C2', 'median t_det, t_proc, t_adapt', '15 %'],
             ['G-3', 'C3', 'FT = sum FP / sum (FP + TN), pass at 1 %', '15 %'],
             ['L-1, L-2, L-3', 'C1d, offline', 'interpolation, memory, recomputation', '15 % each (LUT pair)'],
             ['D-1, D-2, D-3', 'C1a, C4, study log', 'operating time, no communication, study accuracy', '15 % each (DS pair)'],
             ['Score S(x)', '', '5 at 99 %, 4 at 95 %, 3 at 90 %, 2 at 80 %, else 1', ''],
             ['Interval', '', 'Wilson 95 %, half width about 1.3 % at p 0.95, n 1,086', '']],
     why=['The scoring is the DP-2 decision matrix. Each percentage is reported with a Wilson interval, and a score that changes '
          'within that interval is flagged in the report.'],
     refs=['07_Project/DP2_Kelompok_15_revisi3.1.pdf',
           '03_IEEE/NIST_SEMATECH_eHandbook_Ch7_Product_Process_Comparisons_2012.pdf'],
     code="""z = 1.96;
c = (p + z^2/(2*n)) / (1 + z^2/n);
h = z * sqrt(p*(1-p)/n + z^2/(4*n^2)) / (1 + z^2/n);
ci = [c - h, c + h];"""),
dict(id='6.4', title='Spreadsheet Recap', level=2, kind='table', body=[
    'One row per run in an Excel workbook, generated from the JSON records. Sheets: Runs, Codes per scheme, Scores, Pilot timing.'],
    params=[['Column group', 'Columns'],
            ['Identity', 'case ID, group, scheme, tier, data fault, seed'],
            ['Case factors', 'placement, technology, penetration, load, bus, fault type, Rf, event, Delta'],
            ['Outcome', 'codes, subcodes, primary, backup, trip time per relay, CB open time'],
            ['Timing', 't_det, t_proc, t_adapt, run time, scheme computation time'],
            ['Confusion', 'TP, FN, FP, TN per relay']]),
dict(id='6.5', title='Data and Visualization to Collect', level=2, kind='table', body=[
    'Not applicable for the four-part template: these are outputs of the campaign. The list fixes what will be produced.'],
    params=[['Output', 'Form', 'Source'],
            ['Baseline failure vs adaptive failure', 'table and bar chart with Wilson intervals', 'G-1 per scheme'],
            ['Breakdown of specific failure codes', 'table and pie chart per scheme', 'codes F-1 to F-6, NT'],
            ['Performance of each treatment', '4 confusion matrices (LUT-1, LUT-2, DS-1, DS-2)', 'TP, FN, FP, TN'],
            ['Setting group change', 'TCC curves before and after a change', 'C2 runs'],
            ['Effect of DER and load', 'confusion matrices by penetration and load', 'C1a']]),
dict(id='6.6', title='Computational Performance', level=2, kind='table', body=[
    'Timing is measured inside the run, not estimated.'],
    params=[['Measure', 'Definition'],
            ['Adaptivity processing time per treatment', 'mean and median scheme computation time at P or in the relay'],
            ['Actual operating time vs instantaneous oracle', 't_trip,P - t_on compared with the oracle (behavior reference with zero delay)'],
            ['Run time', 'wall time per run and per group on the campus PC']]),
# ------------------------------------------------------------------ 7
dict(id='7', title='Summary of System Actual Specification and Performance', level=1, kind='text', body=[
    'To be completed after the campaign. This chapter compares the measured values with the success criteria of section 1.2.']),
dict(id='7.1', title='Does the Adaptive Protection Work as Intended', level=2, kind='table', body=[
    'The answer is a table of each criterion, its measured value with interval, and pass or fail.'],
    params=[['Criterion', 'Target', 'Measured', 'Pass'],
            ['G-1', 'at least 95 %', 'pending', ''],
            ['G-2', 'better than the pair', 'pending', ''],
            ['G-3', 'FT at most 1 %', 'pending', ''],
            ['D-2', 'not worse than BASE', 'pending', ''],
            ['Versus BASE', 'lower failure rate', 'pending', '']]),
]
