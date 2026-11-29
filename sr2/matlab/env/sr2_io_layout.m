function LY = sr2_io_layout(cfg)
%SR2_IO_LAYOUT Signals between the stage blocks of the Simulink model (sr2_build and sr2_step).
%   LY = sr2_io_layout(cfg) fixes, for the netlist and tier of cfg, the length and the order of
%   every vector that travels between the blocks of the protection layer:
%     SV       one merging unit: per sample [t; smpCnt; I(4); V(4); q], LY.nsmp samples per step
%     Inbox    datasets the communication network delivers to each device under test in one step:
%              per dataset (flow) [count; LY.S slots of (v(ns); ts(ns); mask(ns); q)], in the order of
%              the flows of the tier, so the device receives the messages in the same order
%     Oracle   true values of the Oracle data bus per device: v(ns) of every Oracle flow
%     Pub      dataset a device publishes in one step: [trip; hasTT; TT; pickup; prog]
%   and which devices drive which breaker interface. LY.key changes whenever any of these change,
%   so a model is rebuilt instead of reused (part of cfg.structure_key).
nI = numel(cfg.ieds); nD = numel(cfg.ders); nU = numel(cfg.duts);
ids = cellfun(@(x) x.id, cfg.ieds, 'UniformOutput', false);
CM = cfg.cm;
LY.S = 3;                                        % message slots per dataset and step
LY.nsmp = round(cfg.mu.spc * cfg.f0 * cfg.dt);   % SV samples per solver step
LY.sv_len = 11 * LY.nsmp;
LY.pub_len = 5;
LY.nI = nI; LY.nD = nD; LY.nU = nU;
LY.dut = struct('mus', {}, 'tg', {}, 'row', {}, 'fl', {}, 'ns', {}, 'proto', {}, 'ds', {}, 'src', {}, 'sigs', {}, ...
    'ilen', {}, 'ioff', {}, 'ofl', {}, 'ons', {}, 'ods', {}, 'osrc', {}, 'osigs', {}, 'olen', {}, 'ooff', {});
LY.fmap = zeros(numel(CM.flows), 3);             % flow of the tier: device, position in its inbox, offset of its segment
off = 0; ooff = 0;
for u = 1:nU
    D = cfg.duts(u);
    mus = find(ismember(ids, cellstr(D.ied)));
    tg = D.ied; if isfield(D.params, 'targets'), tg = D.params.targets; end
    tgi = find(ismember(ids, cellstr(tg)));
    host = ids{mus(1)};
    d = struct('mus', mus, 'tg', tgi, 'row', mus(1), 'fl', zeros(1, 0), 'ns', zeros(1, 0), 'proto', {{}}, 'ds', {{}}, 'src', {{}}, 'sigs', {{}}, ...
        'ilen', 0, 'ioff', off, 'ofl', zeros(1, 0), 'ons', zeros(1, 0), 'ods', {{}}, 'osrc', {{}}, 'osigs', {{}}, 'olen', 0, 'ooff', ooff);
    for f = 1:numel(CM.flows)
        F = CM.flows(f);
        if ~strcmp(F.dst, host) || any(strcmp({CM.links(F.hops).proto}, 'SV')), continue; end
        sg = cellstr(F.sigs); sg = sg(:)';
        if strcmp(CM.links(F.hops(1)).proto, 'ORACLE')
            d.ofl(end + 1) = f; d.ons(end + 1) = numel(sg); d.ods{end + 1} = F.ds; d.osrc{end + 1} = F.src; d.osigs{end + 1} = sg;
        else
            LY.fmap(f, :) = [u, numel(d.fl) + 1, off + d.ilen];
            d.fl(end + 1) = f; d.ns(end + 1) = numel(sg); d.proto{end + 1} = lower(CM.links(F.hops(end)).proto);
            d.ds{end + 1} = F.ds; d.src{end + 1} = F.src; d.sigs{end + 1} = sg;
            d.ilen = d.ilen + 1 + LY.S * (3 * numel(sg) + 1);
        end
    end
    d.olen = sum(d.ons);
    LY.dut(u) = d;
    off = off + d.ilen; ooff = ooff + d.olen;
end
LY.inbox_len = off; LY.inbox_pad = max(off, 1);
LY.comm_len = LY.inbox_pad + nD;                 % [inbox; transfer trip received at each DER gateway]
LY.oracle_len = ooff;
LY.cb = struct('duts', cell(1, nI));
for u = 1:nU
    j = LY.dut(u).tg(1);
    LY.cb(j).duts(end + 1) = u;
end
k = sprintf('n%d s%d d%d i%d;', LY.nsmp, LY.S, nD, nI);
for u = 1:nU
    d = LY.dut(u);
    k = [k sprintf('%s:%s>%s|%s|%s|%s;', cfg.duts(u).id, mat2str(d.mus), mat2str(d.tg), mat2str(d.fl), mat2str(d.ns), mat2str(d.ofl))]; %#ok<AGROW>
end
LY.key = k;
end
