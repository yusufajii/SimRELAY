function src = sr2_ieee34_source()
%SR2_IEEE34_SOURCE Original IEEE 34 Node Test Feeder data (24.9 kV, 60 Hz) and the SimRELAY additions.
%   src = sr2_ieee34_source() returns the source data that sr2_network converts to the
%   SimRELAY 2 network (20 kV, 50 Hz, PLN pattern). Nothing here is converted yet.
%
%   Sources:
%     IEEE PES Distribution System Analysis Subcommittee, "IEEE 34 Node Test Feeder" (line
%     segments, spot and distributed loads, capacitors, regulators, transformer XFM-1).
%     W. H. Kersting, Distribution System Modeling and Analysis, appendix data of the test
%     feeders (conductor resistance and GMR, pole spacings 500 and 510), used to recompute the
%     phase impedance matrices from geometry with the modified Carson equations.
%   SimRELAY additions (not part of IEEE 34): the equivalent Feeder B on busbar 800 (used to test
%   sympathetic trips) and the five protection points A1, A2, A3, L1, B1 of SimRELAY 1.
%
%   Units as in the source document: lengths in feet, loads in kW and kvar per phase.

% ------------------------------------------------------------------ conductors (Kersting)
% name, resistance (ohm/mile at 50 C), GMR (ft), outside diameter (in)
src.conductors = struct( ...
    'name', {'1/0 ACSR', '#2 6/1 ACSR', '#4 6/1 ACSR'}, ...
    'r',    {1.12,        1.69,          2.55}, ...
    'gmr',  {0.00446,     0.00418,       0.00452}, ...
    'diam', {0.398,       0.316,         0.257});

% ------------------------------------------------------------------ pole spacings (ft)
% x, y of each conductor position; the last position is the neutral.
src.spacings.s500 = struct('x', [0 2.5 7.0 4.0], 'y', [28 28 28 24]);   % three-phase, four-wire
src.spacings.s510 = struct('x', [0.5 0.0],       'y', [29 24]);         % single-phase, two-wire

% ------------------------------------------------------------------ line configurations
% phasing lists the phase held by each position of the spacing; the neutral is last.
src.configs = struct( ...
    'id',      {'300',      '301',         '302',         '303',         '304'}, ...
    'phasing', {'BACN',     'BACN',        'AN',          'BN',          'BN'}, ...
    'phase',   {'1/0 ACSR', '#2 6/1 ACSR', '#4 6/1 ACSR', '#4 6/1 ACSR', '#2 6/1 ACSR'}, ...
    'neutral', {'1/0 ACSR', '#2 6/1 ACSR', '#4 6/1 ACSR', '#4 6/1 ACSR', '#2 6/1 ACSR'}, ...
    'spacing', {'s500',     's500',        's510',        's510',        's510'});

% Published phase impedance matrices at 60 Hz (ohm/mile), used only to check sr2_carson.
src.published.c300 = sym3(1.3368 + 1.3343i, 0.2101 + 0.5779i, 0.2130 + 0.5015i, ...
                          1.3238 + 1.3569i, 0.2066 + 0.4591i, 1.3294 + 1.3471i);
src.published.c301 = sym3(1.9300 + 1.4115i, 0.2327 + 0.6442i, 0.2359 + 0.5691i, ...
                          1.9157 + 1.4281i, 0.2288 + 0.5238i, 1.9219 + 1.4209i);
src.published.c302 = 2.7995 + 1.4855i;
src.published.c304 = 1.9217 + 1.4212i;

% ------------------------------------------------------------------ buses
% name, nominal kV (line to line, original), phases, feeder; SLD coordinates (display only)
M = 300; S = 95;
B = { ...
 '800', 24.9, 'abc', 'SUB', 130,  M;      '802', 24.9, 'abc', 'A', 230,  M;
 '806', 24.9, 'abc', 'A',   306,  M;      '808', 24.9, 'abc', 'A', 382,  M;
 '810', 24.9, 'b',   'A',   382,  M + S;  '812', 24.9, 'abc', 'A', 458,  M;
 '814', 24.9, 'abc', 'A',   534,  M;      '850', 24.9, 'abc', 'A', 646,  M;
 '816', 24.9, 'abc', 'A',   722,  M;      '818', 24.9, 'a',   'A', 722,  M - S;
 '820', 24.9, 'a',   'A',   722,  M - 2*S;'822', 24.9, 'a',   'A', 798,  M - 2*S;
 '824', 24.9, 'abc', 'A',   798,  M;      '826', 24.9, 'b',   'A', 798,  M + S;
 '828', 24.9, 'abc', 'A',   874,  M;      '830', 24.9, 'abc', 'A', 1004, M;
 '854', 24.9, 'abc', 'A',   1080, M;      '856', 24.9, 'b',   'A', 1080, M + S;
 '852', 24.9, 'abc', 'A',   1156, M;      '832', 24.9, 'abc', 'A', 1268, M;
 '888', 4.16, 'abc', 'A',   1268, M + S;  '890', 4.16, 'abc', 'A', 1268, M + 2*S;
 '858', 24.9, 'abc', 'A',   1344, M;      '864', 24.9, 'a',   'A', 1344, M - S;
 '834', 24.9, 'abc', 'A',   1509, M;      '842', 24.9, 'abc', 'A', 1509, M - S;
 '844', 24.9, 'abc', 'A',   1509, M - 2*S;'846', 24.9, 'abc', 'A', 1585, M - 2*S;
 '848', 24.9, 'abc', 'A',   1661, M - 2*S;'860', 24.9, 'abc', 'A', 1585, M;
 '836', 24.9, 'abc', 'A',   1661, M;      '840', 24.9, 'abc', 'A', 1737, M;
 '862', 24.9, 'abc', 'A',   1661, M + S;  '838', 24.9, 'b',   'A', 1661, M + 2*S;
 'B01', 24.9, 'abc', 'B',   290,  M + 215;'B02', 24.9, 'abc', 'B', 390,  M + 215;
 'B03', 24.9, 'abc', 'B',   490,  M + 215;'B04', 24.9, 'abc', 'B', 590,  M + 215;
 'B05', 24.9, 'abc', 'B',   490,  M + 125};
src.buses = struct('name', B(:, 1), 'kv', B(:, 2), 'phases', B(:, 3), 'feeder', B(:, 4), ...
                   'x', B(:, 5), 'y', B(:, 6));

% ------------------------------------------------------------------ line segments (ft)
L = { ...
 '800','802',2580,'300';  '802','806',1730,'300';  '806','808',32230,'300'; '808','810',5804,'303';
 '808','812',37500,'300'; '812','814',29730,'300'; '850','816',310,'301';   '816','818',1710,'302';
 '818','820',48150,'302'; '820','822',13740,'302'; '816','824',10210,'301'; '824','826',3030,'303';
 '824','828',840,'301';   '828','830',20440,'301'; '830','854',520,'301';   '854','856',23330,'303';
 '854','852',36830,'301'; '832','858',4900,'301';  '858','864',1620,'302';  '858','834',5830,'301';
 '834','842',280,'301';   '842','844',1350,'301';  '844','846',3640,'301';  '846','848',530,'301';
 '834','860',2020,'301';  '860','836',2680,'301';  '836','840',860,'301';   '836','862',280,'301';
 '862','838',4860,'304';  '888','890',10560,'300';
 % equivalent Feeder B (SimRELAY addition)
 '800','B01',5280,'301';  'B01','B02',10560,'301'; 'B02','B03',10560,'301'; 'B03','B04',7920,'301';
 'B03','B05',5280,'301'};
src.lines = struct('from', L(:, 1), 'to', L(:, 2), 'len_ft', L(:, 3), 'cfg', L(:, 4));

% ------------------------------------------------------------------ regulators and transformer
src.regulators = struct('id', {'REG1', 'REG2'}, 'from', {'814', '852'}, 'to', {'850', '832'}, ...
                        'taps', {[12 5 5], [13 11 12]}, 'step', {0.00625, 0.00625});
src.xfm1 = struct('id', 'XFM1', 'from', '832', 'to', '888', 'kva', 500, 'kv1', 24.9, 'kv2', 4.16, ...
                  'r_pct', 1.9, 'x_pct', 4.08, 'conn', 'Yg-Yg');
src.substation = struct('kva', 2500, 'kv_hv', 69, 'kv_lv', 24.9, 'r_pct', 1, 'x_pct', 8, 'conn', 'D-Yg');

% ------------------------------------------------------------------ loads (kW, kvar per phase)
% bus, connection, IEEE model, [Pa Qa Pb Qb Pc Qc]
src.spot = struct( ...
    'bus',  {'860', '840', '844', '848', '890', '830'}, ...
    'conn', {'Y',   'Y',   'Y',   'D',   'D',   'D'}, ...
    'model',{'PQ',  'I',   'Z',   'PQ',  'I',   'Z'}, ...
    'pq',   {[20 16 20 16 20 16], [9 7 9 7 9 7], [135 105 135 105 135 105], ...
             [20 16 20 16 20 16], [150 75 150 75 150 75], [10 5 10 5 25 10]});
D = { ...
 '802','806','Y','PQ',[0 0 30 15 25 14];   '808','810','Y','I',[0 0 16 8 0 0];
 '818','820','Y','Z',[34 17 0 0 0 0];      '820','822','Y','PQ',[135 70 0 0 0 0];
 '816','824','D','I',[0 0 5 2 0 0];        '824','826','Y','I',[0 0 40 20 0 0];
 '824','828','Y','PQ',[0 0 0 0 4 2];       '828','830','Y','PQ',[7 3 0 0 0 0];
 '854','856','Y','PQ',[0 0 4 2 0 0];       '832','858','D','Z',[7 3 2 1 6 3];
 '858','864','Y','PQ',[2 1 0 0 0 0];       '858','834','D','PQ',[4 2 15 8 13 7];
 '834','860','D','Z',[16 8 20 10 110 55];  '860','836','D','PQ',[30 15 10 6 42 22];
 '836','840','D','I',[18 9 22 11 0 0];     '862','838','Y','PQ',[0 0 28 14 0 0];
 '842','844','Y','PQ',[9 5 0 0 0 0];       '844','846','Y','PQ',[0 0 25 12 20 11];
 '846','848','Y','PQ',[0 0 23 11 0 0]};
src.distributed = struct('from', D(:, 1), 'to', D(:, 2), 'conn', D(:, 3), 'model', D(:, 4), 'pq', D(:, 5));
src.feeder_b = struct('bus', {'B02', 'B03', 'B04', 'B05'}, 'conn', 'Y', 'model', 'Z', ...
    'pq', {[50 22 50 22 50 22], [40 18 40 18 40 18], [35 15 35 15 35 15], [30 13 30 13 30 13]});
src.capacitors = struct('id', {'C844', 'C848'}, 'bus', {'844', '848'}, 'kvar', {[100 100 100], [150 150 150]});

% ------------------------------------------------------------------ protection points (SimRELAY)
src.ieds = struct( ...
    'id',      {'A1', 'A2', 'A3', 'L1', 'B1'}, ...
    'name',    {'CB-A (Feeder A Head)', 'REC-A2 (Midline Recloser)', 'REC-A3 (Downstream Recloser)', ...
                'REC-L1 (Lateral 818)', 'CB-B (Feeder B Head)'}, ...
    'kind',    {'CB', 'REC', 'REC', 'REC', 'CB'}, ...
    'from',    {'800', '828', '858', '816', '800'}, ...
    'to',      {'802', '830', '834', '818', 'B01'}, ...
    'feeder',  {'A', 'A', 'A', 'A', 'B'}, ...
    'partner', {'A2', 'A3', '', '', ''});
src.load_levels = struct('min_siang', 0.40, 'menengah', 0.70, 'puncak_malam', 1.00);
end

function Z = sym3(z11, z12, z13, z22, z23, z33)
Z = [z11 z12 z13; z12 z22 z23; z13 z23 z33];
end
