function [H, out] = sr2_h_oracle(H, cmd, varargin)
%SR2_H_ORACLE Oracle data bus: the true value of every signal, zero latency, no noise, no loss.
%   Upper bound of the decision logic (proposal, section 4.4). The values offered in a step are
%   delivered in the same step with the source time of the step.
%   H = sr2_h_oracle([], 'new', id, n); [H, n] = sr2_h_oracle(H, 'offer', v, ts, t);
%   [H, msgs] = sr2_h_oracle(H, 'deliver', t)
out = {};
switch cmd
    case 'new'
        [id, n] = varargin{1:2};
        H = struct('proto', 'ORACLE', 'id', id, 'n', n, 'v', [], 'ts', [], 't', NaN, 'continuous', true, 'q', 0, ...
            'L', struct('sent', 0, 'lost', 0, 'delivered', 0, 'outages', zeros(0, 2)));
    case 'offer'
        [v, ts, t] = varargin{:};
        H.v = v(:); H.ts = ts(:); H.t = t; H.L.sent = H.L.sent + 1; out = 1;
    case 'deliver'
        t = varargin{1};
        if isempty(H.v), return; end
        H.L.delivered = H.L.delivered + 1;
        out = {struct('v', H.v, 'ts', H.ts, 'mask', true(H.n, 1), 't_tx', H.t, 't_rx', t, 'q', 0, 'info', struct())};
end
end
