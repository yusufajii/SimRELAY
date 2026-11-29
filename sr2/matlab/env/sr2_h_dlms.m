function [H, out] = sr2_h_dlms(H, cmd, varargin)
%SR2_H_DLMS DLMS/COSEM handler (IEC 62056) for an AMI meter push to the head end.
%   The meter's push setup sends a DataNotification with the whole capture (aggregate P and V)
%   on a fixed grid of push periods (c.dlms_push, every 5 s in the proposal), starting with the
%   first offer. Each notification carries a long-invoke-id that increases by one; the head end
%   counts missing ids.
%   H = sr2_h_dlms([], 'new', id, n, link, seed, c)
%   [H, n] = sr2_h_dlms(H, 'offer', v, ts, t);  [H, msgs] = sr2_h_dlms(H, 'deliver', t)
%   Message fields: v, ts, mask, t_tx, t_rx, q, info (invokeID).
out = {};
switch cmd
    case 'new'
        [id, n, lp, seed, c] = varargin{:};
        H = struct('proto', 'DLMS', 'id', id, 'n', n, 'L', sr2_link([], 'new', id, 'dlms', lp, seed), ...
            'period', c.dlms_push, 'next', -inf, 'invoke', 0, 'rx_invoke', 0, 'missing', 0, 'q', 0);
    case 'offer'
        [v, ts, t] = varargin{:};
        out = 0;
        if t >= H.next - 1e-12
            if isinf(H.next), H.next = t; end
            H.invoke = H.invoke + 1;
            m = struct('invokeID', H.invoke, 'data', v(:), 'ts', ts(:));
            H.L = sr2_link(H.L, 'send', m, t); out = 1;
            H.next = H.next + H.period;
        end
    case 'deliver'
        t = varargin{1};
        [H.L, got] = sr2_link(H.L, 'deliver', t);
        for k = 1:numel(got)
            m = got{k};
            if m.invokeID > H.rx_invoke + 1 && H.rx_invoke > 0, H.missing = H.missing + (m.invokeID - H.rx_invoke - 1); end
            H.rx_invoke = max(H.rx_invoke, m.invokeID);
            out{end + 1} = struct('v', m.data, 'ts', m.ts, 'mask', true(H.n, 1), 't_tx', m.t_send, 't_rx', m.t_arr, 'q', 0, ...
                'info', struct('invokeID', m.invokeID)); %#ok<AGROW>
        end
end
end
