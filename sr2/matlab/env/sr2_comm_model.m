function CM = sr2_comm_model(tier, cfg, net, c)
%SR2_COMM_MODEL Communication network of one tier: nodes, links, datasets (flows) and signals.
%   CM = sr2_comm_model(tier, cfg, net, c) follows the proposal (PROPOSAL_KOMUNIKASI_RESILIEN.md):
%     links   physical channels: code (II-1 ... III-10), protocol, ends, medium, latency
%     flows   datasets carried end to end over one or more links (hops): name (RPT, XV, SG, BLK,
%             ST, DST, TT, CMD, MTR, ORC), source, destination, hops, signals
%     sigs    signals at their origin: name (A3.ST, DER3.P, REG1.TAP, M820.V, ...), type
%             ('s' status, 'a' analogue, 'c' command), how the environment samples them, and the
%             annunciator point they feed (tile)
%   The same rules drive the web app, which reads CM from the run (result.json, field comm).
%   Tier I has no links. Tier ORACLE has one virtual link per node from the Oracle data bus.
nI = numel(cfg.ieds); ieds = cellfun(@(x) x.id, cfg.ieds, 'UniformOutput', false);
ders = cellfun(@(x) x.id, cfg.ders, 'UniformOutput', false); der_bus = cellfun(@(x) x.bus, cfg.ders, 'UniformOutput', false);
caps = {net.caps.id}; cap_bus = {net.caps.bus};
isreg = strcmp({net.branches.kind}, 'reg'); regs = {net.branches(isreg).id}; reg_bus = {net.branches(isreg).to};
AMI = {'820', '844', '860', '890', 'B02'};
GI = {'A1', 'B1'};
PEERS = {'A3', 'A2'; 'A2', 'A1'; 'L1', 'A1'};
RGDER = struct('A1', {{'806'}}, 'A2', {{'828'}}, 'A3', {{'840', '848'}}, 'B1', {{'B03'}});
bus = @(b) find(strcmp(cfg.bus_ids, b), 1);

% ------------------------------------------------------------------ signals at their origin
S = struct('n', {}, 't', {}, 'owner', {}, 'kind', {}, 'ref', {}, 'tile_kind', {}, 'tile_id', {});
    function sig(n, t, owner, kind, ref, tk, ti)
        if nargin < 6, tk = ''; ti = ''; end
        S(end + 1) = struct('n', n, 't', t, 'owner', owner, 'kind', kind, 'ref', ref, 'tile_kind', tk, 'tile_id', ti);
    end
for j = 1:nI
    m = cfg.ieds{j};
    sig([m.id '.ST'], 's', m.id, 'ied_st', j, 'ied', m.id);
    sig([m.id '.I'], 'a', m.id, 'ied_i', j);
    sig([m.id '.V'], 'a', m.id, 'ied_v', j, 'bus', m.from);
end
sig('CB-GI.ST', 's', 'GW', 'sub_st', 0, 'sub', 'SUB');
for j = 1:numel(ders)
    o = ['D-' ders{j}];
    sig([ders{j} '.ST'], 's', o, 'der_st', j, 'der', ders{j});
    sig([ders{j} '.P'], 'a', o, 'der_p', j);
    sig([ders{j} '.Q'], 'a', o, 'der_q', j);
    sig([ders{j} '.V'], 'a', o, 'bus_v', bus(der_bus{j}), 'bus', der_bus{j});
end
for j = 1:numel(regs)
    sig([regs{j} '.TAP'], 'a', regs{j}, 'const', mean(net.branches(strcmp({net.branches.id}, regs{j})).taps));   % taps stay fixed during a run
    sig([regs{j} '.V'], 'a', regs{j}, 'bus_v', bus(reg_bus{j}), 'bus', reg_bus{j});
end
for j = 1:numel(caps)
    sig([caps{j} '.ST'], 's', caps{j}, 'cap_st', j);
    sig([caps{j} '.Q'], 'a', caps{j}, 'cap_q', j);
end
for j = 1:numel(AMI)
    if isempty(bus(AMI{j})), continue; end
    o = ['M' AMI{j}];
    sig([o '.P'], 'a', o, 'ami_p', bus(AMI{j}));
    sig([o '.V'], 'a', o, 'bus_v', bus(AMI{j}), 'bus', AMI{j});
end

% ------------------------------------------------------------------ links and flows
L = struct('code', {}, 'proto', {}, 'from', {}, 'to', {}, 'two', {}, 'media', {}, 'wired', {}, 'lat', {});
F = struct('ds', {}, 'src', {}, 'dst', {}, 'nodes', {}, 'hops', {}, 'sigs', {}, 'extra', {});
WIRED = {'Fibre', 'Substation LAN', 'Site LAN', 'Process bus'};
    function link(proto, from, to, lat, code, two, media)
        L(end + 1) = struct('code', code, 'proto', proto, 'from', from, 'to', to, 'two', two, 'media', media, ...
            'wired', any(strcmp(media, WIRED)), 'lat', lat);
    end
    function k = between(a, b)
        k = find((strcmp({L.from}, a) & strcmp({L.to}, b)) | ([L.two] & strcmp({L.from}, b) & strcmp({L.to}, a)), 1);
    end
    function flow(ds, nodes, sigs, extra)
        if nargin < 4, extra = 0; end
        hops = zeros(1, numel(nodes) - 1);
        for h = 1:numel(hops)
            k = between(nodes{h}, nodes{h + 1}); if isempty(k), return; end
            hops(h) = k;
        end
        F(end + 1) = struct('ds', ds, 'src', nodes{1}, 'dst', nodes{end}, 'nodes', {nodes}, 'hops', hops, 'sigs', {sigs}, 'extra', extra);
    end
    function v = own(node)
        v = {S(strcmp({S.owner}, node)).n};
    end
    function p = up(id)
        if any(strcmp(id, GI)), p = {id, 'GW', 'P'};
        elseif strcmp(tier, 'II'), p = {id, ['RTU-' id], 'P'};
        else, p = {id, 'P'};
        end
    end
switch upper(tier)
    case 'II'
        for j = 1:nI
            id = ieds{j};
            if any(strcmp(id, GI)), link('MMS', id, 'GW', 0.1, 'II-1', true, 'Substation LAN');
            else, link('MMS', id, ['RTU-' id], 0.1, 'II-3', true, 'Site LAN'); link('IEC104', ['RTU-' id], 'P', 6, 'II-4', true, '4G');
            end
        end
        link('IEC104', 'GW', 'P', 6, 'II-2', true, 'Fibre');
        for j = 1:numel(ders), link('IEC104', ['D-' ders{j}], 'P', 6, 'II-5', false, '4G'); end
        for j = 1:numel(regs), link('IEC104', regs{j}, 'P', 6, 'II-6', false, '4G'); end
        for j = 1:numel(caps), link('IEC104', caps{j}, 'P', 6, 'II-7', false, '4G'); end
        XV = [cellfun(@(d) [d '.ST'], ders, 'UniformOutput', false), cellfun(@(d) [d '.P'], ders, 'UniformOutput', false), ...
            cellfun(@(r) [r '.TAP'], regs, 'UniformOutput', false), cellfun(@(x) [x '.ST'], caps, 'UniformOutput', false)];
        for j = 1:nI
            flow('RPT', up(ieds{j}), own(ieds{j}));
            flow('XV', fliplr(up(ieds{j})), XV, c.hub_app);
        end
        flow('RPT', {'GW', 'P'}, own('GW'));
        for j = 1:numel(ders), flow('RPT', {['D-' ders{j}], 'P'}, own(['D-' ders{j}])); end
        for j = 1:numel(regs), flow('RPT', {regs{j}, 'P'}, own(regs{j})); end
        for j = 1:numel(caps), flow('RPT', {caps{j}, 'P'}, own(caps{j})); end
    case 'III'
        for j = 1:nI, link('SV', ['MU-' ieds{j}], ieds{j}, 0.001, 'III-1', false, 'Process bus'); end
        link('GOOSE', 'A1', 'B1', 0.004, 'III-2', true, 'Substation LAN');
        for j = 1:nI
            id = ieds{j};
            if any(strcmp(id, GI)), link('MMS', id, 'GW', 0.1, 'III-3', true, 'Substation LAN');
            else, link('MMS', id, 'P', 0.2, 'III-4', true, 'Private 5G');
            end
        end
        link('MMS', 'GW', 'P', 0.1, 'III-3', true, 'Fibre');
        for q = 1:size(PEERS, 1)
            if all(ismember(PEERS(q, :), ieds)), link('RGOOSE', PEERS{q, 1}, PEERS{q, 2}, 0.01, 'III-5', false, 'Fibre'); end
        end
        rp = fieldnames(RGDER);
        for q = 1:numel(rp)
            for j = find(ismember(der_bus, RGDER.(rp{q})))
                link('RGOOSE', ['D-' ders{j}], rp{q}, 0.05, 'III-6', true, 'Cellular');
            end
        end
        for j = 1:numel(ders), link('MMS', ['D-' ders{j}], 'P', 0.2, 'III-7', true, 'Private 5G'); end
        for j = 1:numel(regs), link('MMS', regs{j}, 'P', 0.2, 'III-8', true, 'Private 5G'); end
        for j = 1:numel(caps), link('MMS', caps{j}, 'P', 0.2, 'III-9', true, 'Private 5G'); end
        for j = 1:numel(AMI), if ~isempty(bus(AMI{j})), link('DLMS', ['M' AMI{j}], 'P', 0.2, 'III-10', false, 'AMI radio'); end, end
        for j = 1:nI
            id = ieds{j};
            sig([id '.SG'], 'c', 'P', 'cmd_sg', j);
            flow('RPT', up(id), own(id));
            flow('SG', fliplr(up(id)), {[id '.SG']});
        end
        flow('ST', {'A1', 'B1'}, {'A1.ST'}); flow('ST', {'B1', 'A1'}, {'B1.ST'});
        flow('RPT', {'GW', 'P'}, own('GW'));
        for q = 1:size(PEERS, 1), flow('BLK', PEERS(q, :), {[PEERS{q, 1} '.ST']}); end
        for q = 1:numel(rp)
            for j = find(ismember(der_bus, RGDER.(rp{q})))
                sig([ders{j} '.TT'], 'c', rp{q}, 'cmd_tt', j);
                flow('DST', {['D-' ders{j}], rp{q}}, {[ders{j} '.ST']});
                flow('TT', {rp{q}, ['D-' ders{j}]}, {[ders{j} '.TT']});
            end
        end
        for x = [cellfun(@(d) ['D-' d], ders, 'UniformOutput', false), regs, caps]
            nd = x{1}; cmd = [strrep(nd, 'D-', '') '.CMD'];
            sig(cmd, 'c', 'P', 'cmd_set', 0);
            flow('RPT', {nd, 'P'}, own(nd)); flow('CMD', {'P', nd}, {cmd});
        end
        for j = 1:numel(AMI), if ~isempty(bus(AMI{j})), flow('MTR', {['M' AMI{j}], 'P'}, own(['M' AMI{j}])); end, end
    case 'ORACLE'
        allsig = {S.n};
        for x = [ieds, {'GW'}, cellfun(@(d) ['D-' d], ders, 'UniformOutput', false), regs, caps]
            link('ORACLE', 'ORACLE', x{1}, 0, 'Oracle', false, 'Virtual');
            flow('ORC', {'ORACLE', x{1}}, allsig);
        end
end
for k = 1:numel(L)
    L(k).jitter = c.jitter_frac * L(k).lat; L(k).loss = c.loss;
end
CM.tier = upper(tier); CM.links = L; CM.flows = F; CM.sigs = S;
CM.nodes = unique([{F.src}, {F.dst}, {L.from}, {L.to}]);
end
