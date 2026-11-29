function [H, out] = sr2_h_goose(H, cmd, varargin)
%SR2_H_GOOSE GOOSE handler (IEC 61850-8-1) for one hop of a dataset on a substation LAN.
%   H = sr2_h_goose([], 'new', id, n, link, seed, c) creates the publisher and subscriber of a
%   dataset with N values carried over the channel LINK (latency, jitter, loss; sr2_link).
%   [H, n] = sr2_h_goose(H, 'offer', v, ts, t) gives the publisher the current dataset V (source
%   times TS) at time t. A change raises stNum and starts the retransmission burst tmin, 2 tmin,
%   4 tmin, ... up to the heartbeat tmax (sr2_goose_pub); every message carries
%   timeAllowedToLive = 2 x the interval to the next one.
%   [H, msgs] = sr2_h_goose(H, 'deliver', t) returns the messages accepted by the subscriber up to
%   time t: a message is accepted when its stNum or sqNum is new. After a silence longer than the
%   timeAllowedToLive of the last message the dataset is questionable (H.q = 1) until a message
%   arrives again.
%   Accepted message: v, ts, mask (all true), t_tx, t_rx, q, info (gocbRef, stNum, sqNum, tal).
out = {};
switch cmd
    case 'new'
        [id, n, lp, seed, c] = varargin{:};
        H = struct('proto', 'GOOSE', 'id', id, 'n', n, ...
            'pub', sr2_goose_pub([], 'new', [id '/LLN0$GO$DS'], zeros(n, 1), c.goose_tmin, c.goose_tmax), ...
            'L', sr2_link([], 'new', id, 'goose', lp, seed), 'ts', zeros(n, 1), ...
            'rx_st', 0, 'rx_sq', -1, 'rx_last', -inf, 'rx_tal', inf, 'q', 0);
        H.pub.data = nan(n, 1);                 % the first offer always publishes
    case 'offer'
        [v, ts, t] = varargin{:};
        [H.pub, msgs] = sr2_goose_pub(H.pub, 'step', v(:), t);
        if ~isempty(msgs), H.ts = ts(:); end
        for k = 1:numel(msgs)
            m = msgs{k}; m.ts = H.ts;
            H.L = sr2_link(H.L, 'send', m, m.t_pub);
        end
        out = numel(msgs);
    case 'deliver'
        t = varargin{1};
        [H.L, got] = sr2_link(H.L, 'deliver', t);
        for k = 1:numel(got)
            m = got{k};
            if m.stNum > H.rx_st || (m.stNum == H.rx_st && m.sqNum > H.rx_sq)
                H.rx_st = m.stNum; H.rx_sq = m.sqNum; H.rx_last = m.t_arr; H.rx_tal = m.tal; H.q = 0;
                out{end + 1} = struct('v', m.data, 'ts', m.ts, 'mask', true(H.n, 1), 't_tx', m.t_send, 't_rx', m.t_arr, 'q', 0, ...
                    'info', struct('gocbRef', m.gocbRef, 'stNum', m.stNum, 'sqNum', m.sqNum, 'tal', m.tal)); %#ok<AGROW>
            end
        end
        if isfinite(H.rx_last) && t > H.rx_last + H.rx_tal, H.q = 1; end
end
end
