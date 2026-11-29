function [H, out] = sr2_h_iec104(H, cmd, varargin)
%SR2_H_IEC104 IEC 60870-5-104 handler for one hop between a controlled and a controlling station.
%   Monitoring direction (status and measured values):
%     general interrogation (COT 20) with the whole dataset when the connection starts,
%     spontaneous transmission (COT 3) of every status value that changes,
%     cyclic transmission (COT 1) of the measured values every c.iec104_tcyc seconds.
%   Control direction (set-points, for example the Tier II state vector sent by the DCC):
%     set-point command C_SE_NC_1 activation (COT 6) when a value changes, after the first
%     transmission of the whole dataset.
%   APCI: every I-frame carries the send sequence number N(S); the receiver acknowledges with
%   its receive number N(R) after w I-frames or when it has nothing to send. The sender stops at
%   k unacknowledged I-frames (frames wait in a queue) and closes and reopens the connection,
%   with a new general interrogation, when an I-frame stays unacknowledged for longer than t1
%   (a frame lost on the link, for example during an outage).
%   H = sr2_h_iec104([], 'new', id, n, link, seed, c, isstat, iscmd)
%   [H, n] = sr2_h_iec104(H, 'offer', v, ts, t);  [H, msgs] = sr2_h_iec104(H, 'deliver', t)
%   Message fields: v, ts, mask (values carried by this frame), t_tx, t_rx, q, info (typeID, cot, ns).
out = {};
switch cmd
    case 'new'
        [id, n, lp, seed, c, isstat, iscmd] = varargin{:};
        H = struct('proto', 'IEC104', 'id', id, 'n', n, 'L', sr2_link([], 'new', id, 'iec104', lp, seed), ...
            'isstat', logical(isstat(:)), 'iscmd', logical(iscmd), 'tcyc', c.iec104_tcyc, 'k', c.iec104_k, 'w', c.iec104_w, ...
            't1', c.iec104_t1, 'rtt', 2 * lp.latency, 'ns', 0, 'nr', 0, 'unack', zeros(0, 2), 'queue', {{}}, ...
            'gi', true, 'next_cyc', inf, 'last', nan(n, 1), 'resets', 0, 'rx_ns', -1, 'q', 0);
    case 'offer'
        [v, ts, t] = varargin{:};
        v = v(:); ts = ts(:);
        % acknowledgements of frames that reached the receiver; t1 time-out of the others
        H.unack(H.unack(:, 2) <= t, :) = [];
        if any(t - H.unack(:, 1) > H.t1)
            H.unack = zeros(0, 2); H.queue = {}; H.gi = true; H.resets = H.resets + 1;
        end
        frames = {};
        if H.gi                                          % connection start: whole dataset
            frames{end + 1} = frame(H, ternary(H.iscmd, 'C_SE_NC_1', 'M_ME_NC_1'), ternary(H.iscmd, 6, 20), true(H.n, 1), v, ts);
            H.gi = false; H.next_cyc = t + H.tcyc; H.last = v;
        elseif H.iscmd
            ch = ~(v == H.last);
            if any(ch), frames{end + 1} = frame(H, 'C_SE_NC_1', 6, ch, v, ts); end
            H.last = v;
        else
            ch = H.isstat & ~(v == H.last);
            if any(ch), frames{end + 1} = frame(H, 'M_DP_TB_1', 3, ch, v, ts); end
            if t >= H.next_cyc - 1e-12 && any(~H.isstat)
                frames{end + 1} = frame(H, 'M_ME_NC_1', 1, ~H.isstat, v, ts);
                H.next_cyc = H.next_cyc + H.tcyc;
            end
            H.last = v;
        end
        H.queue = [H.queue frames];
        sent = 0;
        while ~isempty(H.queue) && size(H.unack, 1) < H.k
            m = H.queue{1}; H.queue(1) = [];
            m.ns = H.ns; H.ns = mod(H.ns + 1, 32768);
            lost0 = H.L.lost;
            H.L = sr2_link(H.L, 'send', m, t); sent = sent + 1;
            ack = t + H.rtt; if H.L.lost > lost0, ack = inf; end
            H.unack(end + 1, :) = [t ack];
        end
        out = sent;
    case 'deliver'
        t = varargin{1};
        [H.L, got] = sr2_link(H.L, 'deliver', t);
        for k = 1:numel(got)
            m = got{k};
            H.rx_ns = m.ns; H.nr = mod(m.ns + 1, 32768);
            out{end + 1} = struct('v', m.data, 'ts', m.ts, 'mask', m.mask, 't_tx', m.t_send, 't_rx', m.t_arr, 'q', 0, ...
                'info', struct('typeID', m.typeID, 'cot', m.cot, 'ns', m.ns, 'nr', H.nr)); %#ok<AGROW>
        end
end
end

function m = frame(H, typeID, cot, mask, v, ts)
m = struct('typeID', typeID, 'cot', cot, 'mask', mask, 'data', v, 'ts', ts, 'ns', 0, 'id', H.id);
end
function v = ternary(c, a, b)
if c, v = a; else, v = b; end
end
