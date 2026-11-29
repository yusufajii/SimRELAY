function [K, out] = sr2_comm_step(K, cmd, varargin)
%SR2_COMM_STEP Communication network of the tier: one protocol handler per hop of every dataset.
%   K = sr2_comm_step([], 'new', cfg) builds, for every flow of cfg.cm (sr2_comm_model), one
%   handler per hop, chosen by the protocol of the hop's link:
%     GOOSE sr2_h_goose, RGOOSE sr2_h_rgoose, MMS sr2_h_mms, IEC104 sr2_h_iec104,
%     DLMS sr2_h_dlms, ORACLE sr2_h_oracle
%   (Sampled Values stay with the merging units and the process bus links of sr2_step). Every hop
%   has its own channel (sr2_link: latency, jitter, loss, outages).
%   [K, inbox] = sr2_comm_step(K, 'deliver', t) collects the messages that arrive up to time t.
%   A message that completes an intermediate hop (gateway GW or site RTU) is handed at once to
%   the handler of the next hop (protocol conversion, for example MMS to IEC 104). A message that
%   completes the last hop updates what the destination node knows (value, source time, arrival
%   time per signal) and is logged; inbox{node} groups it by protocol for the device under test
%   of that node: inbox{node}.goose, .rgoose, .mms, .iec104, .oracle (cell arrays of messages
%   with ds, src, sigs, v, ts, mask, q, info).
%   K = sr2_comm_step(K, 'offer', t, cur) offers the dataset of every flow to the handler of its
%   first hop: signals owned by the flow's source take their current value CUR (source time t),
%   signals the source forwards (a hub composing the Tier II state vector) take what the source
%   knows, with their original source times.
%   Warm start: the network is taken to be in steady state before the run, so at the first offer
%   every destination already holds the initial values, aged by the nominal latency of the path.
out = [];
switch cmd
    case 'new'
        cfg = varargin{1}; CM = cfg.cm; c = cfg.comm;
        K.cm = CM; K.nodes = CM.nodes; K.signames = {CM.sigs.n};
        nN = numel(K.nodes); nS = numel(CM.sigs);
        K.val = nan(nN, nS); K.ts = nan(nN, nS); K.trx = nan(nN, nS);
        K.flows = struct('f', {}, 'si', {}, 'dst', {}, 'src', {}, 'hop', {}, 'own', {}, 'lat', {}, 'rx_t', {}, 'rx_ts', {}, 'rx_q', {}, 'cont', {});
        seed = c.seed + 1000;
        for f = 1:numel(CM.flows)
            fl = CM.flows(f);
            if any(strcmp({CM.links(fl.hops).proto}, 'SV')), continue; end
            si = cellfun(@(n) find(strcmp(K.signames, n), 1), fl.sigs);
            isstat = arrayfun(@(k) CM.sigs(k).t ~= 'a', si);
            % commands and the Tier II state vector travel as set-points or writes: sent on change
            iscmd = all(arrayfun(@(k) CM.sigs(k).t == 'c', si)) || strcmp(fl.ds, 'XV');
            hop = cell(1, numel(fl.hops));
            lat = fl.extra;
            for h = 1:numel(fl.hops)
                Ln = CM.links(fl.hops(h));
                lp = struct('latency', Ln.lat + (h == 1) * fl.extra, 'jitter', Ln.jitter, 'loss', Ln.loss);
                lat = lat + Ln.lat;
                id = sprintf('%s %s %s %s-%s', Ln.code, Ln.proto, fl.ds, fl.nodes{h}, fl.nodes{h + 1});
                seed = seed + 1;
                switch Ln.proto
                    case 'GOOSE', H = sr2_h_goose([], 'new', id, numel(si), lp, seed, c);
                    case 'RGOOSE', H = sr2_h_rgoose([], 'new', id, numel(si), lp, seed, c);
                    case 'MMS', H = sr2_h_mms([], 'new', id, numel(si), lp, seed, c, isstat, iscmd);
                    case 'IEC104', H = sr2_h_iec104([], 'new', id, numel(si), lp, seed, c, isstat, iscmd);
                    case 'DLMS', H = sr2_h_dlms([], 'new', id, numel(si), lp, seed, c);
                    case 'ORACLE', H = sr2_h_oracle([], 'new', id, numel(si));
                end
                H.fcn = ['sr2_h_' lower(Ln.proto)];
                for o = 1:numel(c.outages)          % outages addressed by link code and ends, e.g. 'III-4 A3-P'
                    if strcmp(c.outages(o).link, sprintf('%s %s-%s', Ln.code, Ln.from, Ln.to)), H.L.outages(end + 1, :) = [c.outages(o).t0 c.outages(o).t1]; end
                end
                hop{h} = H;
            end
            own = arrayfun(@(k) strcmp(CM.sigs(k).owner, fl.src), si);
            K.flows(end + 1) = struct('f', f, 'si', si, 'dst', find(strcmp(K.nodes, fl.dst), 1), 'src', find(strcmp(K.nodes, fl.src), 1), ...
                'hop', {hop}, 'own', own, 'lat', lat, 'rx_t', zeros(1, 0), 'rx_ts', zeros(numel(si), 0), 'rx_q', zeros(1, 0), ...
                'cont', strcmp(CM.links(fl.hops(1)).proto, 'ORACLE'));
        end
        K.started = false;
    case 'deliver'
        t = varargin{1};
        out = cell(1, numel(K.nodes));
        for q = 1:numel(K.flows)
            F = K.flows(q);
            for h = 1:numel(F.hop)
                if F.cont, continue; end
                [F.hop{h}, got] = feval(F.hop{h}.fcn, F.hop{h}, 'deliver', t);
                for m = 1:numel(got)
                    g = got{m};
                    if h < numel(F.hop)                     % gateway: protocol conversion to the next hop
                        [F.hop{h + 1}, ~] = feval(F.hop{h + 1}.fcn, F.hop{h + 1}, 'offer', g.v, g.ts, t);
                    else
                        [K, out] = arrive(K, out, F, g, F.f);
                        F.rx_t(end + 1) = g.t_rx; F.rx_ts(:, end + 1) = ternary_mask(g); F.rx_q(end + 1) = g.q;
                    end
                end
            end
            K.flows(q) = F;
        end
    case 'offer'
        [t, cur] = varargin{:};
        if ~K.started, K = warm(K, t, cur); K.started = true; end
        for q = 1:numel(K.flows)
            F = K.flows(q);
            v = cur(F.si); ts = repmat(t, numel(F.si), 1);
            fw = ~F.own;
            if any(fw)
                v(fw) = K.val(F.src, F.si(fw)); ts(fw) = K.ts(F.src, F.si(fw));
            end
            [F.hop{1}, ~] = feval(F.hop{1}.fcn, F.hop{1}, 'offer', v(:), ts(:), t);
            if F.cont                                   % Oracle: same step, zero latency
                K.val(F.dst, F.si) = v; K.ts(F.dst, F.si) = t; K.trx(F.dst, F.si) = t;
                F.hop{1}.L.delivered = F.hop{1}.L.delivered + 1;
            end
            K.flows(q) = F;
        end
    case 'oracle_inbox'
        % inbox entries of the Oracle bus for the devices under test (true values of the step)
        [t, cur] = varargin{:};
        out = cell(1, numel(K.nodes));
        for q = 1:numel(K.flows)
            F = K.flows(q); if ~F.cont, continue; end
            fl = K.cm.flows(F.f);
            g = struct('ds', fl.ds, 'src', fl.src, 'sigs', {K.signames(F.si)}, 'v', cur(F.si(:)), 'ts', repmat(t, numel(F.si), 1), ...
                'mask', true(numel(F.si), 1), 'q', 0, 'info', struct());
            if isempty(out{F.dst}), out{F.dst} = struct('goose', {{}}, 'rgoose', {{}}, 'mms', {{}}, 'iec104', {{}}, 'dlms', {{}}, 'oracle', {{}}); end
            out{F.dst}.oracle{end + 1} = g;
        end
end
end

function [K, out] = arrive(K, out, F, g, f)
% f: flow of the tier (index in cfg.cm.flows), so the stage blocks can place the message in the
% inbox vector of its destination (sr2_io_layout)
fl = K.cm.flows(F.f);
mk = logical(g.mask(:)); si = F.si(mk);
K.val(F.dst, si) = g.v(mk); K.ts(F.dst, si) = g.ts(mk); K.trx(F.dst, si) = g.t_rx;
msg = struct('ds', fl.ds, 'src', fl.src, 'sigs', {K.signames(F.si)}, 'v', g.v, 'ts', g.ts, 'mask', g.mask, 'q', g.q, 'info', g.info, 'f', f);
p = lower(F.hop{end}.proto);
if isempty(out{F.dst}), out{F.dst} = struct('goose', {{}}, 'rgoose', {{}}, 'mms', {{}}, 'iec104', {{}}, 'dlms', {{}}, 'oracle', {{}}); end
out{F.dst}.(p){end + 1} = msg;
end
function x = ternary_mask(g)
x = g.ts(:); x(~logical(g.mask(:))) = NaN;
end
function K = warm(K, t, cur)
% steady state before the run: every destination holds the initial values, aged by the nominal path latency
for q = 1:numel(K.flows)
    F = K.flows(q);
    v = cur(F.si); fw = ~F.own;
    if any(fw), v(fw) = cur(F.si(fw)); end
    age = F.lat; if F.cont, age = 0; end
    K.val(F.dst, F.si) = v; K.ts(F.dst, F.si) = t - age; K.trx(F.dst, F.si) = t;
    F.rx_t(end + 1) = t; F.rx_ts(:, end + 1) = t - age; F.rx_q(end + 1) = 0;
    K.flows(q) = F;
end
end
