function [H, out] = sr2_h_mms(H, cmd, varargin)
%SR2_H_MMS MMS handler (IEC 61850-8-1 client and server) for one hop of a dataset.
%   Reporting (status and measurements): the server's report control block sends a report
%     on data change (trigger dchg) of any status value of the dataset, and
%     every integrity period (trigger integrity) with the whole dataset.
%   A buffered report control block keeps the reports produced while the link is down (outage)
%   and sends them, oldest first, when the link is back. Each report carries rptID, seqNum and
%   entryID; the client accepts reports in order and counts gaps in seqNum.
%   Control (command datasets such as a setting group change): the client sends an Operate
%   request when the command value changes; the server confirms it with a response that travels
%   back over the same link (H.acked counts the confirmations).
%   H = sr2_h_mms([], 'new', id, n, link, seed, c, isstat, iscmd)
%   [H, n] = sr2_h_mms(H, 'offer', v, ts, t);  [H, msgs] = sr2_h_mms(H, 'deliver', t)
%   Message fields: v, ts, mask, t_tx, t_rx, q, info (rptID, seqNum, entryID, trigger or service).
out = {};
switch cmd
    case 'new'
        [id, n, lp, seed, c, isstat, iscmd] = varargin{:};
        intg = c.mms_intg; if iscmd, intg = 0; end
        H = struct('proto', 'MMS', 'id', id, 'n', n, 'L', sr2_link([], 'new', id, 'mms', lp, seed), ...
            'isstat', logical(isstat(:)), 'iscmd', logical(iscmd), 'intg', intg, 'buffered', c.mms_buffered, ...
            'last', nan(n, 1), 'next_intg', -inf, 'seq', 0, 'entry', 0, 'buf', {{}}, ...
            'rx_seq', -1, 'gaps', 0, 'acked', 0, 'q', 0);
    case 'offer'
        [v, ts, t] = varargin{:};
        v = v(:); trg = '';
        if H.iscmd
            if ~isequaln(v, H.last), trg = 'Operate'; end
        else
            if any(H.isstat & ~(v == H.last)) || all(isnan(H.last)), trg = 'dchg'; end
            if H.intg > 0 && t >= H.next_intg - 1e-12
                if isempty(trg), trg = 'integrity'; end
                H.next_intg = t + H.intg;
            end
        end
        H.last = v;
        sent = 0;
        down = any(t >= H.L.outages(:, 1) & t < H.L.outages(:, 2));
        if ~down && ~isempty(H.buf)                     % link back: flush the buffered reports
            for k = 1:numel(H.buf), H.L = sr2_link(H.L, 'send', H.buf{k}, t); sent = sent + 1; end
            H.buf = {};
        end
        if ~isempty(trg)
            H.seq = H.seq + 1; H.entry = H.entry + 1;
            m = struct('rptID', H.id, 'seqNum', H.seq, 'entryID', H.entry, 'trg', trg, 'data', v, 'ts', ts(:), 't_gen', t);
            if down && H.buffered && ~H.iscmd
                H.buf{end + 1} = m;
            else
                H.L = sr2_link(H.L, 'send', m, t); sent = sent + 1;
            end
        end
        out = sent;
    case 'deliver'
        t = varargin{1};
        [H.L, got] = sr2_link(H.L, 'deliver', t);
        for k = 1:numel(got)
            m = got{k};
            if m.seqNum <= H.rx_seq, continue; end
            if m.seqNum > H.rx_seq + 1 && H.rx_seq >= 0, H.gaps = H.gaps + (m.seqNum - H.rx_seq - 1); end
            H.rx_seq = m.seqNum;
            if H.iscmd, H.acked = H.acked + 1; end      % Operate response (positive) returns to the client
            out{end + 1} = struct('v', m.data, 'ts', m.ts, 'mask', true(H.n, 1), 't_tx', m.t_send, 't_rx', m.t_arr, 'q', 0, ...
                'info', struct('rptID', m.rptID, 'seqNum', m.seqNum, 'entryID', m.entryID, 'trigger', m.trg)); %#ok<AGROW>
        end
end
end
