function [H, out] = sr2_h_rgoose(H, cmd, varargin)
%SR2_H_RGOOSE Routable GOOSE handler (IEC TR 61850-90-5) for one hop between sites.
%   Same publishing pattern as GOOSE (change: stNum + 1 and the burst tmin, 2 tmin, ... up to the
%   heartbeat tmax), carried in session protocol data units over UDP/IP across a routed network
%   (fibre or cellular link of the hop). Each SPDU has a session counter spduNum and a key
%   identifier; the subscriber rejects an SPDU whose spduNum is not newer than the last one
%   accepted (replay protection), then applies the stNum and sqNum rules of GOOSE and the
%   timeAllowedToLive supervision.
%   H = sr2_h_rgoose([], 'new', id, n, link, seed, c); [H, n] = sr2_h_rgoose(H, 'offer', v, ts, t);
%   [H, msgs] = sr2_h_rgoose(H, 'deliver', t). Message fields as sr2_h_goose, plus info.spduNum
%   and info.keyID.
out = {};
switch cmd
    case 'new'
        [id, n, lp, seed, c] = varargin{:};
        H = struct('proto', 'RGOOSE', 'id', id, 'n', n, ...
            'pub', sr2_goose_pub([], 'new', [id '/LLN0$GO$DS'], zeros(n, 1), c.rgoose_tmin, c.rgoose_tmax), ...
            'L', sr2_link([], 'new', id, 'rgoose', lp, seed), 'ts', zeros(n, 1), 'spdu', 0, 'keyID', 1, ...
            'rx_spdu', -1, 'rx_st', 0, 'rx_sq', -1, 'rx_last', -inf, 'rx_tal', inf, 'q', 0, 'replay', 0);
        H.pub.data = nan(n, 1);
    case 'offer'
        [v, ts, t] = varargin{:};
        [H.pub, msgs] = sr2_goose_pub(H.pub, 'step', v(:), t);
        if ~isempty(msgs), H.ts = ts(:); end
        for k = 1:numel(msgs)
            m = msgs{k}; m.ts = H.ts;
            H.spdu = H.spdu + 1; m.spduNum = H.spdu; m.keyID = H.keyID;
            H.L = sr2_link(H.L, 'send', m, m.t_pub);
        end
        out = numel(msgs);
    case 'deliver'
        t = varargin{1};
        [H.L, got] = sr2_link(H.L, 'deliver', t);
        for k = 1:numel(got)
            m = got{k};
            if m.spduNum <= H.rx_spdu || m.keyID ~= H.keyID, H.replay = H.replay + 1; continue; end
            H.rx_spdu = m.spduNum;
            if m.stNum > H.rx_st || (m.stNum == H.rx_st && m.sqNum > H.rx_sq)
                H.rx_st = m.stNum; H.rx_sq = m.sqNum; H.rx_last = m.t_arr; H.rx_tal = m.tal; H.q = 0;
                out{end + 1} = struct('v', m.data, 'ts', m.ts, 'mask', true(H.n, 1), 't_tx', m.t_send, 't_rx', m.t_arr, 'q', 0, ...
                    'info', struct('gocbRef', m.gocbRef, 'stNum', m.stNum, 'sqNum', m.sqNum, 'tal', m.tal, ...
                    'spduNum', m.spduNum, 'keyID', m.keyID)); %#ok<AGROW>
            end
        end
        if isfinite(H.rx_last) && t > H.rx_last + H.rx_tal, H.q = 1; end
end
end
