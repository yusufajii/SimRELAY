function sc = poc_scenario(c, S, tier, opt)
%POC_SCENARIO SimRELAY 2 scenario of one PoC case (poc/cases.json) with OCR relays of settings S.
%   The operating state is the one of the PoU case: one DER sized as a percentage of the Feeder A
%   peak load (1,769 kW) at the candidate bus, SG or GFL behind a YgD transformer; the islanded
%   fleet ISL@bus is a GFM at 824 (60 %) plus a GFL at the bus (40 %, DYg) from t = 0. The fault of
%   the case (SLG as LG on phase a, 3PH as LLL) starts at t = 0.2 s and the run ends at 1.5 s:
%   static case, the network is in this state long before the fault (warm start of the tier).
%   S: settings from poc_settings, one per protection point. tier: I, II, III or ORACLE.
%   opt.t_on, opt.T override the timing.
if nargin < 4, opt = struct(); end
t_on = 0.2; T = 1.5;
if isfield(opt, 't_on'), t_on = opt.t_on; end
if isfield(opt, 'T'), T = opt.T; end
sc = sr2_scenario('name', c.poc_id, 'T', T, 'load_level', c.load);
sc.ders = der_units(c.fleet, c.pen);
if startsWith(c.fleet, 'ISL'), sc.t_island = 0; end
ty = 'LG'; ph = 'a';
if strcmp(c.ftype, '3PH'), ty = 'LLL'; ph = 'abc'; end
sc.faults = struct('bus', c.bus, 'type', ty, 'phases', ph, 'rf', c.rf, 't_on', t_on, 't_off', inf);
sc.comm.tier = upper(tier);
duts = struct('id', {}, 'fcn', {}, 'ied', {}, 'params', {});
for j = 1:numel(S)
    p = rmfield(S(j), 'id');
    duts(end + 1) = struct('id', ['OCR-' S(j).id], 'fcn', 'sr2_dut_ocr', 'ied', S(j).id, 'params', p); %#ok<AGROW>
end
sc.duts = duts;
end

function u = der_units(place, pen)
u = struct('id', {}, 'bus', {}, 'type', {}, 'kva', {}, 'xfmr', {});
if pen <= 0 || strcmp(place, 'none'), return; end
kva = 1769 * pen / 100;
p = split(place, '@'); tech = p{1}; bus = p{2};
if strcmp(tech, 'ISL')
    u(1) = struct('id', 'DER1', 'bus', '824', 'type', 'GFM', 'kva', round(kva * 0.6), 'xfmr', 'YgD');
    u(2) = struct('id', 'DER2', 'bus', bus, 'type', 'GFL', 'kva', round(kva * 0.4), 'xfmr', 'DYg');
    return
end
T = struct('SG', 'SG', 'IBR_GFL', 'GFL');
u(1) = struct('id', 'DER1', 'bus', bus, 'type', T.(strrep(tech, '-', '_')), 'kva', round(kva), 'xfmr', 'YgD');
end
