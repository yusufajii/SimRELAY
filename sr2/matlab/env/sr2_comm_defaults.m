function c = sr2_comm_defaults()
%SR2_COMM_DEFAULTS Communication settings: stage 1 links and the protocol handlers of the tiers.
%   Every message gets an arrival time t_arrival = t_send + latency + jitter (jitter uniform in
%   [0, jitter]) and is lost with probability loss or during an outage of its link (sr2_link).
%   Delivery happens at the first solver step at or after the arrival time (the arrival time
%   itself is logged exactly).
%
%   Stage 1 links (always present): Sampled Values to the device under test, GOOSE trip to the
%   breaker interface. IEC 61850-5 transfer class TT6 asks for trip messages within 3 ms.
c.sv = struct('latency', 0.25e-3, 'jitter', 0.05e-3, 'loss', 0);      % process bus, merging unit to IED
c.goose = struct('latency', 1.0e-3, 'jitter', 0.2e-3, 'loss', 0);     % IED to breaker interface
c.wan = struct('latency', 5.0e-3, 'jitter', 1.0e-3, 'loss', 0);       % (stage 1, unused by the tiers)
c.goose_tmin = 2e-3;          % first retransmission interval after a change (IEC 61850-8-1 pattern)
c.goose_tmax = 1.0;           % heartbeat interval in the steady state
c.seed = 7;                   % random seed of jitter and loss
c.outages = struct('link', {}, 't0', {}, 't1', {});   % link outages for resilience tests (G-3)

% Communication tier of the scenario (docs/handover/PROPOSAL_KOMUNIKASI_RESILIEN.md): I, II, III or
% ORACLE. The links and datasets of the tier come from sr2_comm_model; latencies are the design
% limits of the proposal and are applied without jitter or loss unless set below.
c.tier = 'ORACLE';
c.jitter_frac = 0;            % jitter as a fraction of the link latency (proposal sweep: 0, 0.1, 0.5)
c.loss = 0;                   % message loss probability on every tier link (proposal sweep: 0 to 0.2)
% Protocol handlers (values not given by the proposal are marked "chosen")
c.rgoose_tmin = 2e-3;         % R-GOOSE retransmission, same pattern as GOOSE (IEC TR 61850-90-5)
c.rgoose_tmax = 1.0;
c.mms_intg = 1.0;             % MMS report integrity period (s), chosen
c.mms_buffered = true;        % buffered report control block: reports held during an outage are sent afterwards
c.iec104_tcyc = 4.0;          % IEC 104 cyclic transmission of measured values (s), chosen so that
                              % telemetering reaches the DCC within 10 s (6 s link + 4 s cycle)
c.iec104_k = 12;              % IEC 104 window of unacknowledged I-frames
c.iec104_w = 8;               % IEC 104 acknowledgement after w I-frames
c.iec104_t1 = 15;             % IEC 104 time-out of a sent APDU (s)
c.dlms_push = 5.0;            % DLMS/COSEM push period of the AMI meters (s), proposal
c.hub_app = 6.0;              % DCC application time to compose the Tier II state vector (s), chosen so
                              % that the state vector reaches the relays within 12 s (proposal II-8)
end
