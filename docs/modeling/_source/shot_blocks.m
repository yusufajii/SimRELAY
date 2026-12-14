% Render built-in Specialized Power Systems blocks to PNG for the modeling document.
out = 'C:/Users/Sir Ucup/Downloads/Tugas Akhir/Modeling/Figures/simulink';
if ~exist(out, 'dir'), mkdir(out); end
load_system('sps_lib');
pe = find_system('sps_lib/Power Electronics', 'SearchDepth', 1, 'Type', 'Block');
fid = fopen('C:/Users/SIRUCU~1/AppData/Local/Temp/claude/s/687274113157/scratchpad/pe.txt', 'w');
fprintf(fid, '%s\n', pe{:}); fclose(fid);
nl = newline;
B = {
 'powergui',            'sps_lib/powergui'
 'source',              'sps_lib/Sources/Three-Phase Source'
 'pi_line',             ['sps_lib/Power Grid Elements/Three-Phase' nl 'PI Section Line']
 'transformer_2w',      ['sps_lib/Power Grid Elements/Three-Phase' nl 'Transformer' nl '(Two Windings)']
 'transformer_12t',     ['sps_lib/Power Grid Elements/Three-Phase Transformer' nl '12 Terminals']
 'saturable_tx',        'sps_lib/Power Grid Elements/Saturable Transformer'
 'vi_meas',             ['sps_lib/Sensors and Measurements/Three-Phase' nl 'V-I Measurement']
 'fourier',             'sps_lib/Sensors and Measurements/Fourier'
 'breaker',             'sps_lib/Power Grid Elements/Three-Phase Breaker'
 'fault',               'sps_lib/Power Grid Elements/Three-Phase Fault'
 'parallel_rlc_load',   ['sps_lib/Passives/Three-Phase' nl 'Parallel RLC Load']
 'series_rlc_load',     ['sps_lib/Passives/Three-Phase' nl 'Series RLC Load']
 'sync_machine',        ['sps_lib/Electrical Machines/Synchronous Machine' nl 'pu Standard']
 'excitation',          'sps_lib/Electrical Machines/Synchronous Machine Control/Excitation System'
 'pll',                 ['sps_lib/Control/PLL' nl '(3ph)']
 'pv_array',            'sps_lib/Sources/PV Array'
};
% add average-model converters found in Power Electronics
for k = 1:numel(pe)
    nm = get_param(pe{k}, 'Name');
    if contains(lower(nm), 'average') || contains(lower(nm), 'two-level') || contains(lower(nm), 'converter')
        B(end + 1, :) = {matlab.lang.makeValidName(lower(strrep(nm, nl, ' '))), pe{k}}; %#ok<AGROW>
    end
end
for k = 1:size(B, 1)
    mdl = 'shot_tmp';
    if bdIsLoaded(mdl), close_system(mdl, 0); end
    new_system(mdl); load_system(mdl);
    try
        h = add_block(B{k, 2}, [mdl '/' B{k, 1}]);
        set_param(h, 'Position', [100 100 260 220]);
        set_param(mdl, 'ZoomFactor', '100');
        print(['-s' mdl], '-dpng', '-r200', fullfile(out, [B{k, 1} '.png']));
        fprintf('ok %s\n', B{k, 1});
    catch e
        fprintf('FAIL %s: %s\n', B{k, 1}, e.message);
    end
    close_system(mdl, 0);
end
