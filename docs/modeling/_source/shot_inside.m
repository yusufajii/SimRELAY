% Render the inside (composite model) of built-in blocks, and powergui in discrete EMT mode.
out = 'C:/Users/Sir Ucup/Downloads/Tugas Akhir/Modeling/Figures/simulink';
load_system('sps_lib');
nl = newline;
mdl = 'shot_tmp';
if bdIsLoaded(mdl), close_system(mdl, 0); end
new_system(mdl); load_system(mdl);
h = add_block('sps_lib/powergui', [mdl '/powergui']);
set_param(h, 'SimulationMode', 'Discrete', 'SampleTime', '50e-6', 'Position', [100 100 260 200]);
print(['-s' mdl], '-dpng', '-r200', fullfile(out, 'powergui.png'));
close_system(mdl, 0);
B = {
 'fault',     'sps_lib/Power Grid Elements/Three-Phase Fault'
 'breaker',   'sps_lib/Power Grid Elements/Three-Phase Breaker'
 'fourier',   'sps_lib/Sensors and Measurements/Fourier'
 'pll',       ['sps_lib/Control/PLL' nl '(3ph)']
 'vi_meas',   ['sps_lib/Sensors and Measurements/Three-Phase' nl 'V-I Measurement']
 'source',    'sps_lib/Sources/Three-Phase Source'
 'pi_line',   ['sps_lib/Power Grid Elements/Three-Phase' nl 'PI Section Line']
 'excitation','sps_lib/Electrical Machines/Synchronous Machine Control/Excitation System'
 'two_levelConverter', 'sps_lib/Power Electronics/Two-Level Converter'
};
for k = 1:size(B, 1)
    if bdIsLoaded(mdl), close_system(mdl, 0); end
    new_system(mdl); load_system(mdl);
    try
        add_block(B{k, 2}, [mdl '/' B{k, 1}]);
        set_param([mdl '/' B{k, 1}], 'LinkStatus', 'none');
        sub = [mdl '/' B{k, 1}];
        open_system(sub, 'force'); % look under mask
        print(['-s' sub], '-dpng', '-r200', fullfile(out, [B{k, 1} '_inside.png']));
        fprintf('ok %s\n', B{k, 1});
    catch e
        fprintf('FAIL %s: %s\n', B{k, 1}, e.message);
    end
    close_system(mdl, 0);
end
