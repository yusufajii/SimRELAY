function root = sr2_setup()
%SR2_SETUP Put every SimRELAY 2 MATLAB folder on the path and return the project root.
here = fileparts(mfilename('fullpath'));
addpath(here, fullfile(here, 'network'), fullfile(here, 'plant'), fullfile(here, 'env'), ...
    fullfile(here, 'lib'), fullfile(here, 'dut'), fullfile(here, 'poc'));
root = fileparts(fileparts(here));
end
