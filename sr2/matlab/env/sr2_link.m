function [L, out] = sr2_link(L, cmd, varargin)
%SR2_LINK Communication link model: latency, jitter, loss and outages, deterministic per seed.
%   L = sr2_link([], 'new', id, kind, par, seed) creates link ID of class KIND ('sv', 'goose' or
%   'wan') with the parameters PAR (latency, jitter, loss in seconds and probability).
%   L = sr2_link(L, 'send', msg, t) queues message MSG sent at time t; its arrival time is
%   t + latency + U(0, jitter), and it is dropped with probability loss or when an outage of
%   this link covers t (L.outages: rows [t0 t1]).
%   [L, msgs] = sr2_link(L, 'deliver', t) returns, in arrival order, every queued message whose
%   arrival time is at or before t; each carries .t_send and .t_arr.
%   Counters: L.sent, L.lost, L.delivered.
out = [];
switch cmd
    case 'new'
        [id, kind, par, seed] = varargin{:};
        L = struct('id', id, 'kind', kind, 'latency', par.latency, 'jitter', par.jitter, 'loss', par.loss, ...
            'outages', zeros(0, 2), 'q', {{}}, 'tq', zeros(1, 0), 'sent', 0, 'lost', 0, 'delivered', 0, ...
            'rs', RandStream('mt19937ar', 'Seed', seed));
    case 'send'
        [msg, t] = varargin{:};
        L.sent = L.sent + 1;
        down = any(t >= L.outages(:, 1) & t < L.outages(:, 2));
        if down || (L.loss > 0 && rand(L.rs) < L.loss)
            L.lost = L.lost + 1; return
        end
        ta = t + L.latency + L.jitter * rand(L.rs);
        msg.t_send = t; msg.t_arr = ta;
        L.q{end + 1} = msg; L.tq(end + 1) = ta;
    case 'deliver'
        t = varargin{1};
        k = find(L.tq <= t + 1e-12);
        if isempty(k), out = {}; return; end
        [~, o] = sort(L.tq(k)); k = k(o);
        out = L.q(k);
        L.q(k) = []; L.tq(k) = [];
        L.delivered = L.delivered + numel(k);
end
end
