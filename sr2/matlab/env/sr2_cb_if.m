function [C, ev] = sr2_cb_if(C, cmd, varargin)
%SR2_CB_IF Breaker interface: GOOSE subscriber that drives one circuit breaker of the plant.
%   C = sr2_cb_if([], 'new', ied, gocbRefs, t_cb) creates the interface of the breaker at
%   protection point IED, subscribed to the GOOSE control blocks GOCBREFS (cell array).
%   [C, ev] = sr2_cb_if(C, 'receive', msg, closed) handles one delivered GOOSE message. A
%   message is new when its stNum is higher than the last one seen from that publisher. A new
%   message with data.trip true starts the opening of a closed breaker: the contacts part t_cb
%   after the arrival of the message. Repeated messages (same stNum) refresh the supervision.
%   [C, ev] = sr2_cb_if(C, 'supervise', t) raises a supervision alarm once when a subscribed
%   publisher has been silent for longer than the timeAllowedToLive of its last message.
%   ev is a struct array of interface events (kind, t, text) for the sequence of events.
ev = struct('kind', {}, 't', {}, 'ied', {}, 'text', {});
switch cmd
    case 'new'
        [ied, refs, tcb] = varargin{:};
        C = struct('ied', ied, 'refs', {refs}, 'tcb', tcb, 'st', zeros(1, numel(refs)), ...
            'last', -inf(1, numel(refs)), 'tal', inf(1, numel(refs)), 'alarm', false(1, numel(refs)), ...
            'open_at', inf, 'trip_by', '', 'n_rx', 0);
    case 'receive'
        [m, closed] = varargin{:};
        k = find(strcmp(C.refs, m.gocbRef), 1);
        if isempty(k), return; end
        C.n_rx = C.n_rx + 1;
        C.last(k) = m.t_arr; C.tal(k) = m.tal;
        if C.alarm(k)
            C.alarm(k) = false;
            ev(end + 1) = struct('kind', 'GOOSE_OK', 't', m.t_arr, 'ied', C.ied, ...
                'text', sprintf('GOOSE from %s received again', m.gocbRef));
        end
        if m.stNum > C.st(k)
            C.st(k) = m.stNum;
            if isfield(m.data, 'trip') && m.data.trip && closed && isinf(C.open_at)
                C.open_at = m.t_arr + C.tcb; C.trip_by = m.gocbRef;
                ev(end + 1) = struct('kind', 'TRIP_RX', 't', m.t_arr, 'ied', C.ied, ...
                    'text', sprintf('Trip command from %s received (stNum %d, sent %.4f s); contacts part at %.4f s', ...
                    m.gocbRef, m.stNum, m.t_send, C.open_at));
            end
        end
    case 'supervise'
        t = varargin{1};
        for k = 1:numel(C.refs)
            if ~C.alarm(k) && isfinite(C.last(k)) && t > C.last(k) + C.tal(k)
                C.alarm(k) = true;
                ev(end + 1) = struct('kind', 'GOOSE_LOST', 't', t, 'ied', C.ied, ...
                    'text', sprintf('GOOSE supervision: %s silent for longer than its time allowed to live', C.refs{k})); %#ok<AGROW>
            end
        end
end
end
