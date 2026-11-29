function [P, msgs] = sr2_goose_pub(P, cmd, varargin)
%SR2_GOOSE_PUB GOOSE publisher with the IEC 61850-8-1 retransmission pattern.
%   P = sr2_goose_pub([], 'new', gocbRef, data0, tmin, tmax) creates a publisher whose dataset
%   starts at DATA0 (struct, for example struct('trip', false)).
%   [P, msgs] = sr2_goose_pub(P, 'step', data, t) publishes at time t: when DATA differs from
%   the last published dataset, stNum increases, sqNum restarts at 0 and a message leaves at
%   once; afterwards the message repeats with sqNum + 1 after tmin, 2 tmin, 4 tmin, ... up to the
%   heartbeat tmax. Each message carries timeAllowedToLive = 2 x the interval to the next one.
%   Message fields: gocbRef, stNum, sqNum, tal, data, t_pub.
msgs = {};
switch cmd
    case 'new'
        [ref, data0, tmin, tmax] = varargin{:};
        P = struct('gocbRef', ref, 'data', data0, 'stNum', 1, 'sqNum', 0, 'tmin', tmin, 'tmax', tmax, ...
            'next', 0, 'interval', tmax);
    case 'step'
        [data, t] = varargin{:};
        if ~isequal(data, P.data)
            P.data = data; P.stNum = P.stNum + 1; P.sqNum = 0; P.interval = P.tmin; P.next = t;
        end
        while t >= P.next - 1e-12
            nxt = min(P.interval, P.tmax);
            msgs{end + 1} = struct('gocbRef', P.gocbRef, 'stNum', P.stNum, 'sqNum', P.sqNum, ...
                'tal', 2 * nxt, 'data', P.data, 't_pub', P.next); %#ok<AGROW>
            P.sqNum = P.sqNum + 1;
            P.next = P.next + nxt;
            P.interval = min(2 * P.interval, P.tmax);
        end
end
end
