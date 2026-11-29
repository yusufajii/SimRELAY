function sc = sr2_scenario(varargin)
%SR2_SCENARIO One SimRELAY 2 scenario with its defaults.
%   sc = sr2_scenario('name', value, ...) sets any field below. Faults, DER and events are
%   struct arrays (see the empty templates); a fault is
%     struct('bus','840','type','LG','phases','a','rf',0,'t_on',0.1,'t_off',inf)
%   with type LG, LL, LLG, LLLG or LLL (the fault types of DP-2).
sc.name = 'scenario';
sc.dt = 1e-3;                 % phasor solver step (s): 20 steps per cycle at 50 Hz
sc.T = 0.6;                   % simulated time after t = 0 (s)
sc.t_init = 0.1;              % settling time before t = 0 (s)
sc.t_cb = 0.06;               % breaker opening time after the trip command is received (s), 3 cycles
sc.load_level = 'puncak_malam';
sc.faults = struct('bus', {}, 'type', {}, 'phases', {}, 'rf', {}, 't_on', {}, 't_off', {});
sc.ders = struct('id', {}, 'bus', {}, 'type', {}, 'kva', {});
sc.events = struct('t', {}, 'type', {}, 'ied', {});
sc.cb_init = struct();
sc.caps_off = {};
sc.t_island = -1;                  % time the substation breaker opens (islanding); -1 never, 0 islanded from the start
sc.mu = sr2_mu_defaults();          % merging units (Sampled Values publishers)
sc.comm = sr2_comm_defaults();      % communication links
sc.duts = struct('id', {}, 'fcn', {}, 'ied', {}, 'params', {});
sc.log_sv = {};                     % merging units whose SV stream is kept in the run output
for k = 1:2:numel(varargin)
    sc.(varargin{k}) = varargin{k + 1};
end
end
