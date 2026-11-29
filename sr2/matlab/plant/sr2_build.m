function info = sr2_build(cfg, mdl)
%SR2_BUILD Build a Simscape Electrical (Specialized Power Systems) phasor model from a SimRELAY 2 netlist.
%   info = sr2_build(cfg, mdl) creates the Simulink model MDL from the netlist of sr2_netlist. Derived from
%   matlab/sr34_build.m of SimRELAY 1.0 with the layout code unchanged. Changes: nominal frequency of the
%   transformer blocks from cfg.f0, transformer windings with their own return nodes (a2, b2) for delta
%   windings, environment block sr2_step (plant, merging units, links, devices under test).
%
%   Diagram: the top level follows the single-line diagram of the web app. Every bus is a black
%   busbar subsystem at its SLD position (it holds the bus voltage measurements). Every line,
%   regulator and transformer is a subsystem between its two buses (with the breaker and current
%   transformers of a protection point), and loads, capacitors, DER, faults and the substation
%   source are subsystems attached to their bus. Measurement and command signals travel through
%   global Goto/From tags to the "Measurements and control" subsystem: V<n> bus node voltages,
%   I<ch> measured currents, B<ch> breaker commands, U<ch> and J<ch> source commands.
%   The grouping changes only the drawing; the electrical circuit is the same netlist.
%
%   Node convention: 0 = ground, 1..cfg.N = bus node-phases, above that = internal nodes.
%
%   Top level (protection layer, one block per component, sr2_step stages): the Plant subsystem
%   holds the circuit above with its Sensors (V, I) and Actuators (breakers, sources). Each
%   protection point has a row MU (merging unit) > device under test > CB (breaker interface);
%   the DER controllers, the communication network of the tier and the Breakers and faults block
%   close the loop through Unit Delays. See sr2_step for what each block computes.
%   sr2_build('describe', dut) returns the mask text of a device under test (settings).

if ischar(cfg) && strcmp(cfg, 'describe'), info = describe(mdl); return; end
if bdIsLoaded(mdl), close_system(mdl, 0); end
new_system(mdl);
load_system('spspowerguiLib'); load_system('spsGroundLib');
libs = {'spsMutualInductanceLib','spsSeriesRLCBranchLib','spsLinearTransformerLib','spsBreakerLib', ...
        'spsVoltageMeasurementLib','spsCurrentMeasurementLib','spsControlledCurrentSourceLib','spsControlledVoltageSourceLib'};
for i = 1:numel(libs), load_system(libs{i}); end
load_system('simulink');

dt = cfg.dt; T = cfg.T + cfg.t_init; w = 2*pi*cfg.f0;
set_param(mdl, 'SolverType','Fixed-step', 'Solver','FixedStepDiscrete', 'FixedStep', num2str(dt, 17), ...
    'StopTime', num2str(T, 17), 'SaveOutput','off', 'SaveTime','off', 'SignalLogging','off', ...
    'ReturnWorkspaceOutputs','on', 'AlgebraicLoopMsg','error');
add_block('spspowerguiLib/powergui', [mdl '/powergui'], 'SimulationMode','Phasor', 'frequency', num2str(cfg.f0), 'Position',[20 20 90 60]);
root = mdl;
mdl = [root '/Plant'];                 % the circuit below is built inside the Plant subsystem
add_block('built-in/Subsystem', mdl, 'Position', [200 140 380 400]);

N = cfg.N;
G = cfg.groups; nG = numel(G);
els = cfg.elements;
P = sr2_paths(cfg, mdl);
PHN = 'abc';

% ---------------------------------------------------------------- bus of every bus node
busOf = zeros(1, N); phOf = zeros(1, N);
for bi = 1:cfg.n_bus
    for p = 1:3
        n = cfg.bus_nodes(bi, p);
        if n > 0, busOf(n) = bi; phOf(n) = p; end
    end
end
if any(busOf == 0), error('sr2_build:nodes', 'Some bus nodes belong to no bus.'); end

% ---------------------------------------------------------------- members and ports of every group
mem = cell(1, nG); gL = cell(1, nG); gR = cell(1, nG);
for k = 1:numel(els)
    e = els{k};
    mem{e.g}(end + 1) = k;
    nd = [e.a(:); e.b(:)]';
    for n = nd(nd >= 1 & nd <= N)
        b = cfg.bus_ids{busOf(n)};
        if strcmp(b, G{e.g}.left)
            gL{e.g}(end + 1) = n;
        elseif strcmp(b, G{e.g}.right)
            gR{e.g}(end + 1) = n;
        else
            error('sr2_build:group', 'Element %d of group %s touches bus %s.', k, G{e.g}.name, b);
        end
    end
end
byPhase = @(v) sortby(unique(v), phOf);

% ---------------------------------------------------------------- busbar ports and bus tree
% Every bus is a busbar with one port per phase on each side it needs: the left side for the
% group that feeds it, the right side for everything it supplies (lines, loads, DER, faults).
% Several groups on the same busbar port branch outside the busbar, like taps on a busbar.
nb = cfg.n_bus;
bidx = containers.Map(cfg.bus_ids, num2cell(1:nb));
busL = cell(1, nb); busR = cell(1, nb);
upg = zeros(1, nb); par = zeros(1, nb);
for g = 1:nG
    if ~isempty(G{g}.right)
        bi = bidx(G{g}.right); busL{bi} = [busL{bi} gR{g}];
        if ~isempty(G{g}.left), upg(bi) = g; par(bi) = bidx(G{g}.left); end
    end
    if ~isempty(G{g}.left)
        bi = bidx(G{g}.left); busR{bi} = [busR{bi} gL{g}];
    end
end
for bi = 1:nb, busL{bi} = byPhase(busL{bi}); busR{bi} = byPhase(busR{bi}); end

% ---------------------------------------------------------------- layout
% Rows and order come from the web single-line diagram. A branch on the same row as its parent
% bus is drawn as a straight run (busbar ports, branch block and next busbar aligned port to
% port). A lateral sits on its own row with its branch block just left of the child busbar.
% Loads, capacitors, DER and faults hang below their busbar, facing down.
PS = 20; BW = 8;   % PS: port pitch, a multiple of 5 px because Simulink snaps port spacing
 GW = 64; GAP = 150; SX = 3; SY = 2.4;
SH0 = 56;                              % first load/DER block starts this far right of its busbar (clear of the phase columns)
shuntw = @(g) PS * max(numel(unique(gL{g})), 1) + 8 + ceil(6.5 * numel(G{g}.name)) + 8;   % block plus its name on the right
xy = cfg.bus_xy;
X = zeros(1, nb); Yt = zeros(1, nb); H = zeros(1, nb);
for bi = 1:nb, H(bi) = PS * max([numel(busL{bi}), numel(busR{bi}), 1]); end
gpos = zeros(nG, 4); grot = false(1, nG);
gkind = zeros(1, nG);                  % 1 straight run, 2 lateral up, 3 lateral down, 4 shunt, 0 source
SHW = zeros(1, nb);                    % width taken below each busbar by its loads, DER, faults
for g = 1:nG
    if ~isempty(G{g}.left) && isempty(G{g}.right)
        bi = bidx(G{g}.left);
        SHW(bi) = SHW(bi) + shuntw(g) + 20;
    end
end
order = find(par == 0); q = 1;
while q <= numel(order)
    order = [order find(par == order(q))]; %#ok<AGROW>
    q = q + 1;
end
occ = zeros(0, 4);                     % rectangles already taken (blocks with their names)
for bi = order
    if par(bi) == 0
        X(bi) = xy(bi, 1) * SX; Yt(bi) = xy(bi, 2) * SY - H(bi) / 2;
        occ = [occ; footprint(bi, 0)]; %#ok<AGROW>
        continue
    end
    p = par(bi); g = upg(bi);
    X(bi) = max(xy(bi, 1) * SX, X(p) + max(GAP, SH0 + SHW(p) + 30));
    Lg = byPhase(gL{g}); Rg = byPhase(gR{g});
    hg = PS * max(numel(Lg), numel(Rg));
    same = abs(xy(bi, 2) - xy(p, 2)) < 1;
    for tries = 1:400
        if same
            gt = pY(p, busR{p}, Lg(1)) - PS / 2;
            Yt(bi) = gt + PS / 2 - (find(busL{bi} == Rg(1), 1) - 0.5) * H(bi) / numel(busL{bi});
            gx = (X(p) + X(bi)) / 2;
            gkind(g) = 1;
        else
            Yt(bi) = xy(bi, 2) * SY - H(bi) / 2;
            gt = pY(bi, busL{bi}, Rg(1)) - PS / 2;
            gx = X(bi) - BW / 2 - 34 - GW / 2;
            gkind(g) = 2 + (xy(bi, 2) > xy(p, 2));
        end
        gpos(g, :) = [gx - GW / 2, gt, gx + GW / 2, gt + hg];
        fp = footprint(bi, g);
        if ~any(overlaps(fp, occ)), break; end
        X(bi) = X(bi) + 20;               % blocked by a block of another row: move this bus right
    end
    occ = [occ; fp]; %#ok<AGROW>
end
nsh = zeros(1, nb); shx = zeros(1, nb);
for g = 1:nG
    if isempty(G{g}.left) && ~isempty(G{g}.right)            % substation source, left of its bus
        bi = bidx(G{g}.right); Rg = byPhase(gR{g});
        gt = pY(bi, busL{bi}, Rg(1)) - PS / 2;
        gx = X(bi) - BW / 2 - 50 - GW / 2;
        gpos(g, :) = [gx - GW / 2, gt, gx + GW / 2, gt + PS * numel(Rg)];
    elseif ~isempty(G{g}.left) && isempty(G{g}.right)        % shunt group, below its bus, facing down
        bi = bidx(G{g}.left); Lg = byPhase(gL{g});
        wd = PS * max(numel(Lg), 1) + 8;
        if nsh(bi) == 0, shx(bi) = X(bi) + SH0; end
        gpos(g, :) = [shx(bi), Yt(bi) + H(bi) + 34, shx(bi) + wd, Yt(bi) + H(bi) + 34 + 40];
        shx(bi) = shx(bi) + shuntw(g) + 20; nsh(bi) = nsh(bi) + 1;
        grot(g) = true; gkind(g) = 4;
    end
end
bx = [X - BW / 2, gpos(:, 1)']; by = [Yt, gpos(:, 2)'];
dx = 120 - min(bx); dy = 110 - min(by);
X = round(X + dx); Yt = round(Yt + dy);
gpos = round(gpos + [dx dy dx dy]);
ymax = max([Yt + H, gpos(:, 4)']);

% ---------------------------------------------------------------- busbars
% Inside a busbar: one row per phase, left port, voltage measurement (to tag V<n>), right port.
portLh = zeros(1, N); portRh = zeros(1, N);
sys = ''; anchor = {}; isport = []; nblk = 0; cur = []; nside = 0;
for bi = 1:nb
    nodes = cfg.bus_nodes(bi, :); nodes = byPhase(nodes(nodes > 0));
    sp = [mdl '/Bus ' cfg.bus_ids{bi}];
    bh = add_block('built-in/Subsystem', sp, 'Position', [X(bi) - BW / 2, Yt(bi), X(bi) + BW / 2, Yt(bi) + H(bi)], ...
        'BackgroundColor', 'black', 'ShowPortLabels', 'none', 'NamePlacement', 'alternate');
    sys = sp; anchor = cell(1, max(cfg.n_nodes, N)); isport = false(1, max(cfg.n_nodes, N)); nblk = 0;
    for n = nodes
        yc = 60 + (phOf(n) - 1) * 110;
        cur = [200, yc - 20, 240, yc + 20]; nside = 0;
        h = add_block('spsVoltageMeasurementLib/Voltage Measurement', sprintf('%s/Vm%d', sp, n), ...
            'OutputType', 'Complex', 'Position', cur);
        p = get_param(h, 'PortHandles');
        connect(p.LConn(1), n); connect(p.LConn(2), 0);
        t = add_block('simulink/Signal Routing/Goto', sprintf('%s/V%d', sp, n), 'GotoTag', sprintf('V%d', n), ...
            'TagVisibility', 'global', 'Position', [300, yc - 10, 350, yc + 10]);
        tp = get_param(t, 'PortHandles');
        add_line(sp, p.Outport(1), tp.Inport(1), 'autorouting', 'on');
        if any(busL{bi} == n)
            h = add_block('built-in/PMIOPort', sprintf('%s/in_%s', sp, PHN(phOf(n))), 'Side', 'Left', 'Position', [40, yc - 7, 70, yc + 7]);
            connect(cport(h), n);
        end
        if any(busR{bi} == n)
            h = add_block('built-in/PMIOPort', sprintf('%s/out_%s', sp, PHN(phOf(n))), 'Side', 'Right', 'Position', [430, yc - 7, 460, yc + 7]);
            connect(cport(h), n);
        end
    end
    % Simulink grows a subsystem while ports are added: restore the planned size so the port
    % pitch matches the composites (port order follows the order of creation, phase order)
    set_param(bh, 'Position', [X(bi) - BW / 2, Yt(bi), X(bi) + BW / 2, Yt(bi) + H(bi)]);
    ph = get_param(bh, 'PortHandles');
    for j = 1:numel(busL{bi}), portLh(busL{bi}(j)) = ph.LConn(j); end
    for j = 1:numel(busR{bi}), portRh(busR{bi}(j)) = ph.RConn(j); end
    if iscell(cfg.nodes), vb = cfg.nodes{nodes(1)}.vbase; else, vb = cfg.nodes(nodes(1)).vbase; end
    kv = sqrt(3) * vb / 1e3;
    set_param(bh, 'Mask', 'on', 'MaskType', 'SimRELAY Busbar', 'MaskIconOpaque', 'transparent', ...
        'MaskDescription', sprintf(['Bus %s, phases %s, %.2f kV nominal (line to line).\n' ...
        'Holds the voltage measurement of every phase (Goto tags %s), read by the Measurements and control block.'], ...
        cfg.bus_ids{bi}, PHN(phOf(nodes)), kv, strjoin(arrayfun(@(n) sprintf('V%d', n), nodes, 'UniformOutput', false), ', ')));
end

% ---------------------------------------------------------------- composites (lines, loads, DER, ...)
for g = 1:nG
    L = byPhase(gL{g}); R = byPhase(gR{g});
    sp = [mdl '/' G{g}.name];
    gh = add_block('built-in/Subsystem', sp, 'Position', gpos(g, :));
    sys = sp; anchor = cell(1, max(cfg.n_nodes, N)); isport = false(1, max(cfg.n_nodes, N)); nblk = 0;
    [EP, rowY, xR, ord] = glayout(g);
    for n = L
        y = rowY(phOf(n));
        h = add_block('built-in/PMIOPort', sprintf('%s/%s%s', sp, cfg.bus_ids{busOf(n)}, PHN(phOf(n))), 'Side', 'Left', 'Position', [20, y - 7, 50, y + 7]);
        anchor{n} = cport(h); isport(n) = true;
    end
    for n = R
        y = rowY(phOf(n));
        h = add_block('built-in/PMIOPort', sprintf('%s/%s%s', sp, cfg.bus_ids{busOf(n)}, PHN(phOf(n))), 'Side', 'Right', 'Position', [xR, y - 7, xR + 30, y + 7]);
        anchor{n} = cport(h); isport(n) = true;
    end
    for k = ord
        cur = EP(k, :); nside = 0;
        add_element(k);
    end
    composite_mask(gh, G{g});
    if grot(g)
        set_param(gh, 'Orientation', 'down', 'Position', gpos(g, :));
    else
        set_param(gh, 'NamePlacement', 'alternate', 'Position', gpos(g, :));   % name above; planned size restored
    end
    ph = get_param(gh, 'PortHandles');
    % the composite port is new, so it goes first; the busbar port may already carry other taps
    for j = 1:numel(L)
        lh = add_line(mdl, ph.LConn(j), portRh(L(j)), 'autorouting', 'off');
        route(lh, ph.LConn(j), portRh(L(j)), gkind(g), phOf(L(j)), bidx(G{g}.left));
    end
    for j = 1:numel(R), add_line(mdl, ph.RConn(j), portLh(R(j)), 'autorouting', 'off'); end
end

% ---------------------------------------------------------------- title block with the logo
scen = 'custom scenario';
if isfield(cfg, 'name') && ~isempty(cfg.name), scen = char(string(cfg.name)); end
logo = fullfile(fileparts(fileparts(fileparts(fileparts(mfilename('fullpath'))))), 'web', 'img', 'simrelay-icon.png');
tb = add_block('built-in/Subsystem', [root '/SimRELAY'], 'Position', [110 14 680 74], 'ShowName', 'off');
set_param(tb, 'Mask', 'on', 'MaskType', 'SimRELAY', 'MaskIconUnits', 'normalized', 'MaskIconOpaque', 'opaque', ...
    'MaskInitialization', sprintf('try, logo = imread(''%s''); catch, logo = uint8(255 * ones(8, 8, 3)); end', logo), ...
    'MaskDisplay', strjoin({ ...
        'image(logo, [0.01 0.06 0.13 0.88]);', ...
        'patch([0.16 0.26 0.26 0.16], [0.12 0.12 0.88 0.88], [0.15 0.39 0.92]);', ...
        'patch([0.225 0.185 0.212 0.195 0.24 0.212], [0.80 0.47 0.47 0.20 0.55 0.55], [1 1 1]);', ...
        'text(0.30, 0.62, ''\bf\fontsize{15}SimRELAY'', ''texmode'', ''on'');', ...
        'text(0.30, 0.25, ''\fontsize{9}SimRELAY 2, IEEE 34 at 20 kV 50 Hz, Simscape Electrical phasor model'', ''texmode'', ''on'');'}, newline), ...
    'MaskDescription', sprintf(['SimRELAY 2: Software-in-the-Loop test bench for adaptive protection, IEEE 34 at 20 kV 50 Hz.\n' ...
        'Built by the SimRELAY app from the scenario "%s". Every composite block contains standard Simscape Electrical ' ...
        '(Specialized Power Systems) blocks; double-click a block to see its parameters and Look Under Mask to see its circuit.'], ...
        scen));

% ---------------------------------------------------------------- plant interface and protection layer
plant_io(cfg, mdl, ymax);
LY = sr2_io_layout(cfg);
build_layer(cfg, root, LY);
info = struct('groups', nG, 'layout', LY);

% ================================================================ helpers (share sys, anchor, nblk)
    function route(lh, gp, bp, kind, k, bi)
        % Orthogonal route from a group port GP to busbar port BP (phase K of bus BI). Each phase
        % has its own vertical column beside the busbar and its own horizontal row below it, ordered
        % so that different phases never overlap; equal phases of one bus share them (same node).
        if kind < 2, return; end            % straight runs need no bends
        s = get_param(gp, 'Position'); d = get_param(bp, 'Position');
        if kind == 2                        % lateral above: phase a column closest to the busbar
            xc = d(1) + 28 + 5 * k;
            pts = [s; xc s(2); xc d(2); d];
        elseif kind == 3                    % lateral below: phase a column farthest out
            xc = d(1) + 6 + 5 * (4 - k);
            pts = [s; xc s(2); xc d(2); d];
        else                                % load, DER, fault below the busbar
            xc = d(1) + 6 + 5 * (4 - k);
            yr = Yt(bi) + H(bi) + 6 + 5 * k;
            pts = [s; s(1) yr; xc yr; xc d(2); d];
        end
        try
            set_param(lh, 'Points', pts);
        catch
        end
    end
    function [EP, rowY, xR, ord] = glayout(g)
        % Layout inside composite G: one row per phase (a, b, c, then a neutral row), elements
        % left to right in the order the current passes through them (breaker, CT, impedance, ...).
        % EP(k, :) = [x, centre y of first row, centre y of last row] of element k.
        ks = mem{g}; nn = max(cfg.n_nodes, N);
        RH = 110; X0 = 110; CW = 150; SW = 74;
        rowY = 60 + (0:3) * RH;
        phn = zeros(1, nn); fixed = false(1, nn);
        bn = unique([gL{g} gR{g}]); phn(bn) = phOf(bn); fixed(bn) = true;
        prs = zeros(0, 3);                                    % [element, node u, node v]
        for kk = ks
            ee = els{kk}; A = ee.a(:)'; B = ee.b(:)';
            for jj = 1:numel(A), prs(end + 1, :) = [kk A(jj) B(jj)]; end %#ok<AGROW>
        end
        for it = 1:40                                         % phase of internal nodes
            chg = false;
            for i = 1:size(prs, 1)
                u = prs(i, 2); v = prs(i, 3);
                if u == 0 || v == 0, continue; end
                for uv = [u v; v u]'
                    a1 = uv(1); b1 = uv(2);
                    if phn(a1) >= 1 && phn(a1) <= 3 && ~fixed(b1)
                        if phn(b1) == 0, phn(b1) = phn(a1); chg = true;
                        elseif phn(b1) ~= phn(a1) && phn(b1) ~= 4, phn(b1) = 4; chg = true; end
                    end
                end
            end
            if ~chg, break; end
        end
        seeds = byPhase(gL{g}); mirror = isempty(seeds);
        if mirror, seeds = byPhase(gR{g}); end
        dep = inf(1, nn); dep(seeds) = 0;
        for it = 1:60                                         % hops from the entry ports
            chg = false;
            for i = 1:size(prs, 1)
                u = prs(i, 2); v = prs(i, 3);
                if u == 0 || v == 0, continue; end
                if dep(u) + 1 < dep(v), dep(v) = dep(u) + 1; chg = true; end
                if dep(v) + 1 < dep(u), dep(u) = dep(v) + 1; chg = true; end
            end
            if ~chg, break; end
        end
        ecol = zeros(1, numel(els)); er1 = ecol; er2 = ecol; eo = ecol; dl = false(1, numel(els));
        for kk = ks
            ee = els{kk}; nd = [ee.a(:); ee.b(:)]'; nd = nd(nd > 0);
            dd = dep(nd); dd = dd(isfinite(dd));
            if ~isempty(dd), ecol(kk) = min(dd); end
            A = ee.a(:)'; B = ee.b(:)'; rws = zeros(1, numel(A));
            for jj = 1:numel(A)
                cand = [A(jj) B(min(jj, numel(B)))]; cand = cand(cand > 0);
                pr = phn(cand); pr = pr(pr >= 1 & pr <= 3);
                if isempty(pr), rws(jj) = 4; else, rws(jj) = pr(1); end
            end
            er1(kk) = min(rws); er2(kk) = max(rws);
            if numel(A) == 1 && A(1) > 0 && B(1) > 0
                pa = phn(A(1)); pb = phn(B(1));
                if pa >= 1 && pa <= 3 && pb >= 1 && pb <= 3 && pa ~= pb      % delta branch
                    dl(kk) = true; er1(kk) = min(pa, pb); er2(kk) = max(pa, pb);
                    eo(kk) = 1 + (pa > pb);       % 1: terminal a on top (down), 2: terminal a below (up)
                end
            end
        end
        ks = [ks(dl(ks)) ks(~dl(ks))];
        ord = ks;
        if mirror, ecol(ks) = max(ecol(ks)) - ecol(ks); end
        used = zeros(max(ecol(ks)) + 1, 4); sl = zeros(1, numel(els));
        for kk = ks
            cc = ecol(kk) + 1; rr = er1(kk):er2(kk);
            s0 = max(used(cc, rr)); sl(kk) = s0; used(cc, rr) = s0 + 1;
        end
        wcol = max(max(used, [], 2)', 1);
        xs = X0 + [0 cumsum(wcol * SW + (CW - SW))];
        EP = zeros(numel(els), 4);
        for kk = ks
            EP(kk, :) = [xs(ecol(kk) + 1) + sl(kk) * SW, rowY(er1(kk)), rowY(er2(kk)), eo(kk)];
        end
        xR = xs(end) + 10;
    end
    function composite_mask(gh, grp)
        % Composite block: SLD symbol as its icon, parameters in its dialog, circuit under the mask.
        tok = regexp(grp.name, 'CB (\w+)', 'tokens', 'once');
        [dsp, fg, label] = icon(grp.kind, tok);
        inf_ = grp.info;
        if isempty(inf_), inf_ = {}; elseif ischar(inf_), inf_ = {inf_}; end
        set_param(gh, 'BackgroundColor', 'white', 'ForegroundColor', fg, 'Mask', 'on', ...
            'MaskType', ['SimRELAY ' label], ...
            'MaskDescription', strjoin([inf_(:)', {'Look Under Mask to see the circuit: standard Simscape Electrical (Specialized Power Systems) blocks, one row per phase.'}], newline), ...
            'MaskIconUnits', 'normalized', 'MaskIconOpaque', 'opaque', 'MaskIconRotate', 'none', ...
            'MaskInitialization', 't = linspace(0, 2*pi, 60);', 'MaskDisplay', dsp);
    end
    function r = footprint(bi, g)
        % rectangles taken by busbar BI (with its name above), the loads below it and branch block G
        r = [X(bi) - 32, Yt(bi) - 20, X(bi) + 32, Yt(bi) + H(bi) + 4];
        if SHW(bi) > 0
            r(end + 1, :) = [X(bi) + SH0 - 6, Yt(bi) + H(bi) + 28, X(bi) + SH0 + SHW(bi), Yt(bi) + H(bi) + 80];
        end
        if g > 0
            r(end + 1, :) = gpos(g, :) + [-6 -20 6 4];
        end
    end
    function y = pY(bi, list, n)
        % vertical centre of the busbar port of node N among the ports LIST of bus BI
        y = Yt(bi) + (find(list == n, 1) - 0.5) * H(bi) / numel(list);
    end
    function p = slot(col)
        nblk = nblk + 1;
        y = 30 + (nblk - 1) * 70;
        p = [col + 40, y, col + 90, y + 40];
    end
    function connect(ph, node)
        if node == 0
            if isempty(cur)
                gpz = slot(300);
            else
                gpz = [cur(1) + 6 + 26 * nside, cur(4) + 14, cur(1) + 26 + 26 * nside, cur(4) + 30];
                nside = nside + 1;
            end
            nblk = nblk + 1;
            gnd = add_block('spsGroundLib/Ground', sprintf('%s/G%d', sys, nblk), 'Position', gpz);
            gp = get_param(gnd, 'PortHandles');
            add_line(sys, ph, gp.LConn(1), 'autorouting', 'off');
        elseif isempty(anchor{node})
            anchor{node} = ph;
        elseif isport(node)
            % a Connection Port takes exactly one line: join it to this element terminal and let
            % the terminal (which may branch) carry the node from now on
            add_line(sys, ph, anchor{node}, 'autorouting', 'off');
            anchor{node} = ph; isport(node) = false;
        else
            add_line(sys, anchor{node}, ph, 'autorouting', 'off');
        end
    end
    function tag_out(h, tag)
        % measured signal of block H to a global Goto tag
        p = get_param(h, 'PortHandles');
        t = add_block('simulink/Signal Routing/Goto', [sys '/' tag], 'GotoTag', tag, 'TagVisibility', 'global', ...
            'Position', [cur(3) + 14, cur(2) - 32, cur(3) + 54, cur(2) - 16]);
        tp = get_param(t, 'PortHandles');
        add_line(sys, p.Outport(1), tp.Inport(1), 'autorouting', 'on');
    end
    function tag_in(h, tag, side)
        % command signal of block H from a global Goto tag (above the block, left or right)
        p = get_param(h, 'PortHandles');
        if nargin > 2 && strcmp(side, 'right')
            fpos = [cur(3) + 10, cur(2) - 32, cur(3) + 50, cur(2) - 16];
        else
            fpos = [cur(1) - 50, cur(2) - 32, cur(1) - 10, cur(2) - 16];
        end
        f = add_block('simulink/Signal Routing/From', [sys '/' tag], 'GotoTag', tag, 'Position', fpos);
        fp = get_param(f, 'PortHandles');
        add_line(sys, fp.Outport(1), p.Inport(1), 'autorouting', 'on');
    end
    function add_element(k)
        e = els{k};
        bp = P{k};
        orient = '';                       % cur = [x, first row centre, last row centre, delta] from glayout
        switch e.type
            case 'mutual', pos = [cur(1), cur(2) - 55, cur(1) + 50, cur(3) + 55];   % one winding per row
            case 'xf',     pos = [cur(1), cur(2) - 10, cur(1) + 46, cur(2) + 30];   % terminal 1 on the row
            case {'vsrc', 'isrc'}                                                   % terminals left and right
                orient = 'left'; pos = [cur(1), cur(2) - 23, cur(1) + 50, cur(2) + 13];   % + terminal (RConn) on the left, on the row
            otherwise
                if numel(cur) > 3 && cur(4) > 0                                     % delta branch, vertical
                    orient = 'down'; if cur(4) == 2, orient = 'up'; end
                    pos = [cur(1), cur(2), cur(1) + 30, cur(3)];
                else
                    pos = [cur(1), cur(2) - 16, cur(1) + 44, cur(2) + 16];
                end
        end
        cur = pos;
        switch e.type
            case 'imeas'
                h = add_block('spsCurrentMeasurementLib/Current Measurement', bp, 'OutputType','Complex', 'Position', pos);
                reorient(h, orient, pos); p = get_param(h, 'PortHandles');
                connect(p.LConn(1), e.a); connect(p.RConn(1), e.b);
                tag_out(h, sprintf('I%d', e.ch));
            case 'brk'
                h = add_block('spsBreakerLib/Breaker', bp, 'External','on', 'InitialState', num2str(e.init), ...
                    'BreakerResistance', num2str(e.ron, 17), 'SnubberResistance','1e6', 'SnubberCapacitance','inf', 'Position', pos);
                reorient(h, orient, pos); p = get_param(h, 'PortHandles');
                connect(p.LConn(1), e.a); connect(p.RConn(1), e.b);
                tag_in(h, sprintf('B%d', e.ch));
            case 'rl'
                if e.x == 0
                    h = add_block('spsSeriesRLCBranchLib/Series RLC Branch', bp, 'BranchType', 'R', ...
                        'Resistance', num2str(max(e.r, 1e-6), 17), 'Position', pos);
                elseif e.x > 0
                    if e.r > 0, bt = 'RL'; else, bt = 'L'; end
                    h = add_block('spsSeriesRLCBranchLib/Series RLC Branch', bp, 'BranchType', bt, ...
                        'Resistance', num2str(e.r, 17), 'Inductance', num2str(max(e.x, 1e-9) / w, 17), 'Position', pos);
                else
                    if e.r > 0, bt = 'RC'; else, bt = 'C'; end
                    h = add_block('spsSeriesRLCBranchLib/Series RLC Branch', bp, 'BranchType', bt, ...
                        'Resistance', num2str(e.r, 17), 'Capacitance', num2str(-1 / (w * e.x), 17), 'Position', pos);
                end
                reorient(h, orient, pos); p = get_param(h, 'PortHandles');
                connect(p.LConn(1), e.a); connect(p.RConn(1), e.b);
            case 'cap'
                h = add_block('spsSeriesRLCBranchLib/Series RLC Branch', bp, 'BranchType','C', 'Capacitance', num2str(e.c, 17), 'Position', pos);
                reorient(h, orient, pos); p = get_param(h, 'PortHandles');
                connect(p.LConn(1), e.a); connect(p.RConn(1), e.b);
            case 'mutual'
                n = numel(e.a);
                Rm = reshape(e.R, n, n); Lm = reshape(e.L, n, n);
                h = add_block('spsMutualInductanceLib/Mutual Inductance', bp, 'TypeOfMutual','Generalized mutual inductance', ...
                    'NumberOfWindings', num2str(n), 'ResistanceMatrix', mat2str(Rm, 17), 'InductanceMatrix', mat2str(Lm, 17), ...
                    'Position', pos);
                reorient(h, orient, pos); p = get_param(h, 'PortHandles');
                for j = 1:n
                    connect(p.LConn(j), e.a(j)); connect(p.RConn(j), e.b(j));
                end
            case 'xf'
                v1 = e.v1; v2 = e.v2;
                h = add_block('spsLinearTransformerLib/Linear Transformer', bp, 'UNITS','pu', 'NominalPower', sprintf('[1e6 %g]', cfg.f0), ...
                    'winding1', sprintf('[%.17g 1e-6 1e-6]', v1), 'winding2', sprintf('[%.17g 1e-6 1e-6]', v2), ...
                    'ThreeWindings','off', 'RmLm','[1e6 1e6]', 'Position', pos);
                reorient(h, orient, pos); p = get_param(h, 'PortHandles');
                connect(p.LConn(1), e.a); connect(p.LConn(2), e.a2);
                connect(p.RConn(1), e.b); connect(p.RConn(2), e.b2);
            case 'vsrc'
                % SPS sources have their positive terminal on the RConn side (see sr34_polarity_test):
                % RConn goes to node a so that V(a) - V(b) equals the commanded phasor.
                h = add_block('spsControlledVoltageSourceLib/Controlled Voltage Source', bp, 'Initialize','off', 'Position', pos);
                reorient(h, orient, pos); p = get_param(h, 'PortHandles');
                connect(p.RConn(1), e.a); connect(p.LConn(1), e.b);
                tag_in(h, sprintf('U%d', e.ch), 'right');
            case 'isrc'
                % positive command injects current into node a (RConn side), returning through node b
                h = add_block('spsControlledCurrentSourceLib/Controlled Current Source', bp, 'Initialize','off', 'Position', pos);
                reorient(h, orient, pos); p = get_param(h, 'PortHandles');
                connect(p.RConn(1), e.a); connect(p.LConn(1), e.b);
                tag_in(h, sprintf('J%d', e.ch), 'right');
        end
    end
end

function reorient(h, o, pos)
% turn a block (sources: terminals left and right; delta branches: vertical between two phase rows)
if ~isempty(o), set_param(h, 'Orientation', o, 'Position', pos); end
end

function v = sortby(v, phOf)
% bus nodes ordered by phase, always a row (a 0x1 empty would run a for loop once)
v = reshape(v, 1, []);
[~, i] = sort(phOf(v));
v = v(i);
end

function [d, fg, label] = icon(kind, cb)
% Mask icon (single-line diagram symbol), icon colour and type label of a composite block.
% Coordinates are normalised to the block (0..1); t = linspace(0, 2*pi, 60) comes from the mask
% initialisation.
gnd = 'plot([0.34 0.66], [0.16 0.16]); plot([0.41 0.59], [0.10 0.10]); plot([0.47 0.53], [0.04 0.04]);';
switch kind
    case {'line', 'line_cb'}
        fg = 'black'; label = 'Line';
        d = ['plot([0 0.30], [0.5 0.5]); plot([0.30 0.72 0.72 0.30 0.30], [0.36 0.36 0.64 0.64 0.36]); ' ...
             'plot([0.72 1], [0.5 0.5]); plot([0.36 0.66], [0.5 0.5]);'];
        if strcmp(kind, 'line_cb')
            label = 'Line with protection point';
            d = ['plot([0 0.08], [0.5 0.5]); patch([0.08 0.22 0.22 0.08], [0.38 0.38 0.62 0.62], [0.85 0.12 0.12]); ' ...
                 'plot([0.22 0.34], [0.5 0.5]); plot([0.34 0.74 0.74 0.34 0.34], [0.36 0.36 0.64 0.64 0.36]); ' ...
                 'plot([0.74 1], [0.5 0.5]); plot([0.40 0.68], [0.5 0.5]);'];
            if ~isempty(cb), d = [d sprintf(' text(0.54, 0.10, ''CB %s'', ''horizontalAlignment'', ''center'');', cb{1})]; end
        end
    case 'reg'
        fg = 'blue'; label = 'Voltage regulator';
        d = ['plot([0 0.22], [0.5 0.5]); plot(0.40 + 0.17*cos(t), 0.5 + 0.30*sin(t)); ' ...
             'plot(0.60 + 0.17*cos(t), 0.5 + 0.30*sin(t)); plot([0.78 1], [0.5 0.5]); ' ...
             'plot([0.26 0.74], [0.10 0.90]); patch([0.74 0.66 0.71], [0.90 0.85 0.78], [0 0 1]);'];
    case 'xfmr'
        fg = 'blue'; label = 'Transformer';
        d = ['plot([0 0.22], [0.5 0.5]); plot(0.40 + 0.17*cos(t), 0.5 + 0.30*sin(t)); ' ...
             'plot(0.60 + 0.17*cos(t), 0.5 + 0.30*sin(t)); plot([0.78 1], [0.5 0.5]);'];
    case 'load'
        fg = 'black'; label = 'Load';
        d = 'plot([0.5 0.5], [1 0.55]); patch([0.28 0.72 0.5], [0.55 0.55 0.12], [0.35 0.35 0.35]);';
    case 'cap'
        fg = 'blue'; label = 'Capacitor bank';
        d = ['plot([0.5 0.5], [1 0.60]); plot([0.24 0.76], [0.60 0.60]); plot([0.24 0.76], [0.46 0.46]); ' ...
             'plot([0.5 0.5], [0.46 0.16]); ' gnd];
    case 'der_sg'
        fg = 'darkGreen'; label = 'DER (synchronous generator)';
        d = ['plot([0.5 0.5], [1 0.74]); plot(0.5 + 0.30*cos(t), 0.42 + 0.30*sin(t)); ' ...
             'text(0.5, 0.42, ''G'', ''horizontalAlignment'', ''center'');'];
    case {'der_gfl', 'der_gfm'}
        fg = 'darkGreen';
        if strcmp(kind, 'der_gfl'), label = 'DER (grid-following inverter)';
        else, label = 'DER (grid-forming inverter)'; end
        d = ['plot([0.5 0.5], [1 0.80]); plot([0.18 0.82 0.82 0.18 0.18], [0.14 0.14 0.80 0.80 0.14]); ' ...
             'plot([0.18 0.82], [0.14 0.80]); text(0.36, 0.60, ''~'', ''horizontalAlignment'', ''center''); ' ...
             'text(0.64, 0.30, ''='', ''horizontalAlignment'', ''center'');'];
    case 'fault'
        fg = 'red'; label = 'Fault';
        d = ['plot([0.5 0.5], [1 0.80]); plot([0.5 0.36 0.62 0.48], [0.80 0.50 0.50 0.22]); ' ...
             'patch([0.42 0.54 0.47], [0.28 0.26 0.16], [0.85 0.1 0.1]); ' gnd];
    case 'source'
        fg = 'black'; label = 'Substation source';
        d = ['plot(0.42 + 0.30*cos(t), 0.5 + 0.38*sin(t)); ' ...
             'plot(linspace(0.22, 0.62, 40), 0.5 + 0.14*sin(linspace(0, 2*pi, 40))); ' ...
             'plot([0.72 1], [0.5 0.5]);'];
    otherwise
        fg = 'black'; label = 'Component';
        d = 'disp(''Component'');';
end
end

function hit = overlaps(a, b)
% true for every rectangle of A ([l t r b] rows) that intersects any rectangle of B
hit = false(size(a, 1), 1);
for i = 1:size(a, 1)
    hit(i) = any(a(i, 1) < b(:, 3) & a(i, 3) > b(:, 1) & a(i, 2) < b(:, 4) & a(i, 4) > b(:, 2));
end
end

function h = cport(blk)
% the single connection port of a Connection Port (PMIOPort) block
p = get_param(blk, 'PortHandles');
h = [p.LConn p.RConn];
h = h(1);
end

% ======================================================================== plant interface
function plant_io(cfg, pl, ymax)
% Sensors: every bus node voltage (tags V<n>) and measured current (tags I<ch>) to the Plant
% outports V and I (peak phasors), logged as simV and simI for the app.
% Actuators: the Plant inports to the breaker tags B<ch> and the source tags U<ch>, J<ch>.
dt = num2str(cfg.dt, 17); N = cfg.N; M = cfg.n_meas; PT = 24;
FROM = 'simulink/Signal Routing/From'; GOTO = 'simulink/Signal Routing/Goto';
RI2C = sprintf('simulink/Math\nOperations/Real-Imag to\nComplex');
y0 = ymax + 140;
% ---- Sensors
ss = [pl '/Sensors'];
add_block('built-in/Subsystem', ss, 'Position', [200 y0 320 y0 + 90], 'BackgroundColor', '[0.92 0.95 1]');
add_block('simulink/Signal Routing/Mux', [ss '/Vbus'], 'Inputs', num2str(N), 'DisplayOption', 'bar', 'Position', [260 30 266 30 + PT * N]);
for i = 1:N
    add_block(FROM, sprintf('%s/V%d', ss, i), 'GotoTag', sprintf('V%d', i), 'ShowName', 'off', 'Position', [150 30 + PT * (i - 1) + 5 210 30 + PT * (i - 1) + 19]);
    add_line(ss, sprintf('V%d/1', i), sprintf('Vbus/%d', i));
end
yI = 30 + PT * N + 80; nm = max(M, 1);
add_block('simulink/Signal Routing/Mux', [ss '/Imeas'], 'Inputs', num2str(nm), 'DisplayOption', 'bar', 'Position', [260 yI 266 yI + PT * nm]);
for i = 1:M
    add_block(FROM, sprintf('%s/I%d', ss, i), 'GotoTag', sprintf('I%d', i), 'ShowName', 'off', 'Position', [150 yI + PT * (i - 1) + 5 210 yI + PT * (i - 1) + 19]);
    add_line(ss, sprintf('I%d/1', i), sprintf('Imeas/%d', i));
end
yv = 30 + PT * N / 2; yi = yI + PT * nm / 2;
add_block('built-in/Outport', [ss '/V'], 'Position', [420 yv - 7 450 yv + 7]);
add_block('built-in/Outport', [ss '/I'], 'Position', [420 yi - 7 450 yi + 7]);
add_block('simulink/Sinks/To Workspace', [ss '/simV'], 'VariableName', 'simV', 'SaveFormat', 'Array', 'SampleTime', dt, 'Position', [400 yv + 40 470 yv + 70]);
add_block('simulink/Sinks/To Workspace', [ss '/simI'], 'VariableName', 'simI', 'SaveFormat', 'Array', 'SampleTime', dt, 'Position', [400 yi + 40 470 yi + 70]);
add_line(ss, 'Vbus/1', 'V/1'); add_line(ss, 'Vbus/1', 'simV/1', 'autorouting', 'on');
add_line(ss, 'Imeas/1', 'I/1'); add_line(ss, 'Imeas/1', 'simI/1', 'autorouting', 'on');
% ---- Actuators
as = [pl '/Actuators'];
nD = numel(cfg.ders); nF = numel(cfg.faults); nI = numel(cfg.ieds);
ports = {'CB', 'SUB'}; if nF > 0, ports{end + 1} = 'Fault'; end
ports{end + 1} = 'Source';
for k = 1:nD, ports{end + 1} = cfg.ders{k}.id; end %#ok<AGROW>
add_block('built-in/Subsystem', as, 'Position', [200 y0 + 150 320 y0 + 160 + 40 * numel(ports)], 'BackgroundColor', '[0.92 0.95 1]');
usedB = false(1, cfg.n_brk); usedU = false(1, cfg.n_v); usedJ = false(1, cfg.n_i);
y = 30;
for p = 1:numel(ports)
    nmp = ports{p}; y1 = y;
    switch nmp
        case 'CB', n = nI; h = 78 * nI;
        case 'SUB', n = 0; h = 78;
        case 'Fault', n = nF; h = 78 * nF;
        case 'Source', n = 6; h = 138;
        otherwise, n = 7; h = 216;
    end
    add_block('built-in/Inport', [as '/' nmp], 'Position', [30 y1 + h / 2 - 7 60 y1 + h / 2 + 7]);
    dm = ['Demux' nmp];
    if n > 0
        add_block('simulink/Signal Routing/Demux', [as '/' dm], 'Outputs', num2str(n), 'DisplayOption', 'bar', 'ShowName', 'off', ...
            'Position', [120 y1 126 y1 + h]);
        add_line(as, [nmp '/1'], [dm '/1']);
    end
    switch nmp
        case 'CB'
            for j = 1:nI, goto_b(sprintf('%s/%d', dm, j), cfg.ieds{j}.cb); end
        case 'SUB'
            goto_b('SUB/1', cfg.sub.brk);
        case 'Fault'
            for f = 1:nF, goto_b(sprintf('%s/%d', dm, f), cfg.faults{f}.brk); end
        case 'Source'
            goto_src(dm, 0, cfg.sub.src, 'U');
        otherwise                                   % DER: interface breaker and source command
            d = cfg.ders{p - (numel(ports) - nD)};
            goto_b([dm '/1'], d.brk);
            if d.code == 2, goto_src(dm, 1, d.isrc, 'J'); else, goto_src(dm, 1, d.vsrc, 'U'); end
    end
    y = max(y, y1 + h) + 40;
end
for c = find(~usedB)                                % breakers no stage drives stay open
    add_block('simulink/Sources/Constant', sprintf('%s/zB%d', as, c), 'Value', '0', 'Position', [260 y 290 y + 16]);
    add_block(GOTO, sprintf('%s/B%d', as, c), 'GotoTag', sprintf('B%d', c), 'TagVisibility', 'global', 'ShowName', 'off', 'Position', [330 y 380 y + 16]);
    add_line(as, sprintf('zB%d/1', c), sprintf('B%d/1', c)); y = y + 26;
end
for c = [find(~usedU), -find(~usedJ)]
    if c > 0, tg = sprintf('U%d', c); else, tg = sprintf('J%d', -c); end
    add_block('simulink/Sources/Constant', sprintf('%s/z%s', as, tg), 'Value', 'complex(0, 0)', 'Position', [260 y 290 y + 16]);
    add_block(GOTO, sprintf('%s/%s', as, tg), 'GotoTag', tg, 'TagVisibility', 'global', 'ShowName', 'off', 'Position', [330 y 380 y + 16]);
    add_line(as, sprintf('z%s/1', tg), sprintf('%s/1', tg)); y = y + 26;
end
% ---- Plant ports
for p = 1:numel(ports)
    yp = y0 + 160 + 40 * (p - 1) + 20;
    add_block('built-in/Inport', [pl '/' ports{p}], 'Position', [60 yp - 7 90 yp + 7]);
    add_line(pl, [ports{p} '/1'], sprintf('Actuators/%d', p), 'autorouting', 'on');
end
add_block('built-in/Outport', [pl '/V'], 'Position', [420 y0 + 20 450 y0 + 34]);
add_block('built-in/Outport', [pl '/I'], 'Position', [420 y0 + 60 450 y0 + 74]);
add_line(pl, 'Sensors/1', 'V/1', 'autorouting', 'on'); add_line(pl, 'Sensors/2', 'I/1', 'autorouting', 'on');

    function goto_b(src, chans)
        for c = chans(:)'
            add_block(GOTO, sprintf('%s/B%d', as, c), 'GotoTag', sprintf('B%d', c), 'TagVisibility', 'global', 'ShowName', 'off', ...
                'Position', [330 y 380 y + 16]);
            add_line(as, src, sprintf('B%d/1', c), 'autorouting', 'on'); usedB(c) = true; y = y + 26;
        end
    end
    function goto_src(dm, k0, chans, tag)
        for q = 1:3
            c = chans(q); nmq = sprintf('%s%d', tag, c);
            add_block(RI2C, sprintf('%s/C%s', as, nmq), 'Position', [260 y 290 y + 30]);
            add_line(as, sprintf('%s/%d', dm, k0 + q), sprintf('C%s/1', nmq), 'autorouting', 'on');
            add_line(as, sprintf('%s/%d', dm, k0 + q + 3), sprintf('C%s/2', nmq), 'autorouting', 'on');
            add_block(GOTO, sprintf('%s/%s', as, nmq), 'GotoTag', nmq, 'TagVisibility', 'global', 'ShowName', 'off', ...
                'Position', [330 y + 7 380 y + 23]);
            add_line(as, sprintf('C%s/1', nmq), sprintf('%s/1', nmq));
            if tag == 'U', usedU(c) = true; else, usedJ(c) = true; end
            y = y + 46;
        end
    end
end

% ======================================================================== protection layer
function build_layer(cfg, mdl, LY)
% Top level of the model: Plant, one row per protection point (MU, device under test, CB),
% DER controllers, communication network of the tier, Breakers and faults, Unit Delays.
dt = num2str(cfg.dt, 17);
nI = LY.nI; nD = LY.nD; nU = LY.nU; nF = numel(cfg.faults);
FROM = 'simulink/Signal Routing/From'; GOTO = 'simulink/Signal Routing/Goto';
ids = cellfun(@(x) x.id, cfg.ieds, 'UniformOutput', false);
tagP = @(k) matlab.lang.makeValidName(cfg.duts(k).id);
Y0 = 170; RH = 130;
xMU = 640; wMU = 90; xD = 840; wD = 140; xCB = 1090; wCB = 100; xMX = 1260; xPE = 1330; wPE = 150;
yc = Y0 + (0:nI - 1) * RH;
ybot = Y0 + nI * RH;
% ---- Plant
nIn = 3 + (nF > 0) + nD;
hP = max(yc(end) - yc(1) + 60, 50 * nIn);
pl = [mdl '/Plant'];
set_param(pl, 'Position', [250 yc(1) - 30 430 yc(1) - 30 + hP], 'BackgroundColor', '[0.93 0.93 0.93]');
lbl = {};
lbl{end + 1} = 'port_label(''input'', 1, ''CB''); port_label(''input'', 2, ''SUB'');';
q = 3;
if nF > 0, lbl{end + 1} = sprintf('port_label(''input'', %d, ''Fault'');', q); q = q + 1; end
lbl{end + 1} = sprintf('port_label(''input'', %d, ''Source'');', q); q = q + 1;
for k = 1:nD, lbl{end + 1} = sprintf('port_label(''input'', %d, ''%s'');', q, cfg.ders{k}.id); q = q + 1; end %#ok<AGROW>
lbl{end + 1} = 'port_label(''output'', 1, ''V''); port_label(''output'', 2, ''I'');';
mask(pl, [strjoin(lbl, ' ') ' text(0.5, 0.58, ''\bfIEEE 34'', ''horizontalAlignment'', ''center'', ''texmode'', ''on''); ' ...
    'text(0.5, 0.42, ''20 kV  50 Hz'', ''horizontalAlignment'', ''center'');'], ...
    sprintf(['Simscape Electrical (Specialized Power Systems) phasor model of the IEEE 34 feeder at 20 kV, 50 Hz: busbars, ' ...
    'lines, regulators, loads, capacitors, DER and faults as in the single-line diagram. Sensors gives every bus voltage (V) ' ...
    'and measured current (I); Actuators drives the breakers and sources.']), '[0.93 0.93 0.93]');
php = get_param(pl, 'PortHandles');
tag_out(mdl, php.Outport(1), 'V'); tag_out(mdl, php.Outport(2), 'I');
% plant inputs: Breakers and faults, DER commands, through Unit Delays
sz = [nI 1]; if nF > 0, sz(end + 1) = nF; end
sz(end + 1) = 6;
ptop = yc(1) - 30; pitch = hP / nIn;            % Simulink spreads the ports evenly over the block height
dh = numel(sz) * pitch; ymid = ptop + dh / 2;
add_block('simulink/Signal Routing/Demux', [mdl '/Demux Breakers'], 'Outputs', mat2str(sz), 'DisplayOption', 'bar', ...
    'ShowName', 'off', 'Position', [195 ptop 201 ptop + dh]);
add_block('simulink/Discrete/Unit Delay', [mdl '/Delay Breakers'], 'SampleTime', dt, ...
    'InitialCondition', 'sr2_step_init(''plant'')', 'ShowName', 'off', 'Position', [130 ymid - 15 160 ymid + 15]);
from(mdl, 'Breakers', [40 ymid - 10 100 ymid + 10]);
add_line(mdl, 'Breakers/1', 'Delay Breakers/1');
add_line(mdl, 'Delay Breakers/1', 'Demux Breakers/1');
for q = 1:numel(sz), add_line(mdl, sprintf('Demux Breakers/%d', q), sprintf('Plant/%d', q)); end
for k = 1:nD
    pp = get_param(php.Inport(numel(sz) + k), 'Position'); id = cfg.ders{k}.id;
    from(mdl, matlab.lang.makeValidName(id), [40 pp(2) - 10 100 pp(2) + 10], ['From ' id]);
    add_block('simulink/Discrete/Unit Delay', [mdl '/Delay ' id], 'SampleTime', dt, 'ShowName', 'off', ...
        'InitialCondition', sprintf('sr2_step_init(''der'', %d)', k), 'Position', [130 pp(2) - 15 160 pp(2) + 15]);
    add_line(mdl, ['From ' id '/1'], ['Delay ' id '/1']);
    add_line(mdl, ['Delay ' id '/1'], sprintf('Plant/%d', numel(sz) + k));
end
% ---- rows of the protection points
hasO = LY.oracle_len > 0;
HD = 70;                                        % height of a device under test block
nin = 1 + 1 + hasO;                             % its inputs: SV, Inbox (, Oracle)
cy = yc - HD / (2 * nin) + HD / 2;              % centre line of the devices and breakers of each row
for j = 1:nI
    y = yc(j); id = ids{j}; ied = cfg.ieds{j};
    stage(mdl, ['MU-' id], [xMU y - 30 xMU + wMU y + 30], ...
        {'I', cfg.n_meas, max(ied.meas, 1), true; 'V', cfg.N, max(ied.vnodes, 1), true}, LY.sv_len, {'SV', []}, ...
        sprintf('sr2_step(u, ''mu'', %d)', j), 'sr2_mu', 20, 'MU', ...
        sprintf('Merging unit of protection point %s: Sampled Values (IEC 61850-9-2 LE, %d samples per cycle) synthesised from the phasors of its CT and VT (sr2_mu).', id, cfg.mu.spc), ...
        '[0.88 0.94 1]');
    feed(mdl, ['MU-' id], 1, 'I', 40); feed(mdl, ['MU-' id], 2, 'V', 40);
    % CB interface of this point: driven by the devices whose first target is this breaker
    ins = cell(0, 4);
    for k = LY.cb(j).duts, ins(end + 1, :) = {cfg.duts(k).id, LY.pub_len, [], false}; end %#ok<AGROW>
    hc = max(50, 30 * size(ins, 1));
    stage(mdl, ['CB-' id], [xCB cy(j) - hc / 2 xCB + wCB cy(j) + hc / 2], ins, 1, {'Open', []}, ...
        sprintf('sr2_step(u, ''cb'', %d)', j), 'sr2_cb_if', 40, 'CB', ...
        sprintf(['Breaker interface of %s: GOOSE publication of the trip dataset (sr2_goose_pub), GOOSE link (sr2_link) and ' ...
        'GOOSE subscriber of the breaker (sr2_cb_if). Output: time at which the contacts part (-1: no trip).'], id), '[1 0.9 0.9]');
end
% devices under test (normally one per protection point, on its row)
rowcount = zeros(1, nI);
for k = 1:nU
    D = cfg.duts(k); d = LY.dut(k); j = d.row;
    ins = cell(0, 4);
    for m = d.mus, ins(end + 1, :) = {sprintf('SV %s', ids{m}), LY.sv_len, [], false}; end %#ok<AGROW>
    ins(end + 1, :) = {'Inbox', LY.inbox_pad, [], false};
    if hasO, ins(end + 1, :) = {'Oracle', LY.oracle_len, [], false}; end
    top = yc(j) - HD / (2 * size(ins, 1)) + 50 * rowcount(j); rowcount(j) = rowcount(j) + 1;
    nm = regexprep(D.id, '-.*$', '');
    stage(mdl, D.id, [xD top xD + wD top + HD], ins, LY.pub_len, {'Pub', []}, ...
        sprintf('sr2_step(u, ''dut'', %d)', k), D.fcn, 30, nm, describe(D), '[1 0.95 0.85]');
    for q = 1:numel(d.mus)
        lh = add_line(mdl, ['MU-' ids{d.mus(q)} '/1'], sprintf('%s/%d', D.id, q), 'autorouting', 'on');
        set_param(lh, 'Name', 'SV');
    end
    pin = numel(d.mus) + 1;
    feed(mdl, D.id, pin, 'Inbox', 30, ['Inbox ' D.id]);
    if hasO, feed(mdl, D.id, pin + 1, 'Oracle', 30, ['Oracle ' D.id]); end
    jt = d.tg(1); q = find(LY.cb(jt).duts == k);
    lh = add_line(mdl, [D.id '/1'], sprintf('CB-%s/%d', ids{jt}, q), 'autorouting', 'on');
    set_param(lh, 'Name', 'Pub');
    add_block(GOTO, [mdl '/Pub ' D.id], 'GotoTag', tagP(k), 'ShowName', 'off', ...
        'Position', [xD + wD + 40 top + HD + 6 xD + wD + 110 top + HD + 22]);
    add_line(mdl, [D.id '/1'], ['Pub ' D.id '/1'], 'autorouting', 'on');
end
% breaker contacts
mtop = cy(1) - RH / 2;
add_block('simulink/Signal Routing/Mux', [mdl '/Open'], 'Inputs', num2str(nI), 'DisplayOption', 'bar', 'ShowName', 'off', ...
    'Position', [xMX mtop xMX + 6 mtop + nI * RH]);
for j = 1:nI, add_line(mdl, ['CB-' ids{j} '/1'], sprintf('Open/%d', j), 'autorouting', 'on'); end
ym = mtop + nI * RH / 2;
stage(mdl, 'Breakers and faults', [xPE ym - 20 xPE + wPE ym + 60], {'Open', nI, [], false; 'I', cfg.n_meas, [], true}, ...
    nI + 1 + nF + 6, {'Breakers', []}, 'sr2_step(u, ''plant'')', 'sr2_step plant', 60, 'Breakers', ...
    ['Breaker contacts (open when the interface time is reached), scheduled breaker operations, faults (on, off, ' ...
    'extinguished when isolated without a source), islanding of the substation breaker. Output: [CB; SUB; fault switches; source].'], ...
    '[0.93 0.93 0.93]');
add_line(mdl, 'Open/1', 'Breakers and faults/1');
feed(mdl, 'Breakers and faults', 2, 'I', 30, 'I Breakers');
php = get_param([mdl '/Breakers and faults'], 'PortHandles');
tag_out(mdl, php.Outport(1), 'Breakers');
% ---- DER controllers
for k = 1:nD
    d = cfg.ders{k}; id = d.id; y = ybot + 60 + (k - 1) * 120;
    stage(mdl, id, [xMU y - 40 xMU + wMU y + 50], {'V', cfg.N, max(d.vnodes, 1), true; 'I', cfg.n_meas, max(d.meas, 1), true; 'TT', nD, k, false}, ...
        7, {'Cmd', []}, sprintf('sr2_step(u, ''der'', %d)', k), 'DER controller', 10, d.type, ...
        sprintf(['DER %s at bus %s (%s, %.0f kVA, %s): control (fault ride-through, current limit), protection ' ...
        '(undervoltage, anti-islanding) and the interface breaker, which opens t_cb after a transfer trip reaches the ' ...
        'DER gateway. Output: [in service; source command].'], id, d.bus, d.type, d.S / 1e3, d.xfmr), '[0.88 1 0.9]');
    feed(mdl, id, 1, 'V', 40, ['V ' id]); feed(mdl, id, 2, 'I', 40, ['I ' id]); feed(mdl, id, 3, 'TT', 40, ['TT ' id]);
    php = get_param([mdl '/' id], 'PortHandles');
    tag_out(mdl, php.Outport(1), matlab.lang.makeValidName(id));
end
% ---- communication network of the tier
tier = cfg.cm.tier;
yC = ybot + 20; hC = max(120, 30 * (nU + 3));
ins = {'V', cfg.N, [], true; 'I', cfg.n_meas, [], true};
if nU > 0, ins(end + 1, :) = {'Pub', LY.pub_len * nU, [], false}; end
outs = {'Inbox', 1:LY.inbox_pad};
if nD > 0, outs(end + 1, :) = {'TT', LY.inbox_pad + (1:nD)}; end
xC = xD + 90;
stage(mdl, 'Communication network', [xC yC xC + wD yC + hC], ins, LY.comm_len, outs, 'sr2_step(u, ''comm'')', 'sr2_comm_step', 50, ...
    sprintf('Tier %s', tier), sprintf(['Communication network of Tier %s (sr2_comm_model, sr2_comm_step): every dataset travels hop by hop ' ...
    'through its protocol handler (GOOSE, R-GOOSE, MMS, IEC 60870-5-104, DLMS) with the latency, jitter, loss and outages of its link. ' ...
    'Inputs: the true values at their origin (V, I) and the datasets the devices publish (Pub). Outputs: the datasets that reach ' ...
    'each device (Inbox) and the transfer trips that reach the DER gateways (TT), applied at the next step.'], tier), '[0.95 0.9 1]');
feed(mdl, 'Communication network', 1, 'V', 30, 'V comm'); feed(mdl, 'Communication network', 2, 'I', 30, 'I comm');
if nU > 0
    pp = get_param(getfield(get_param([mdl '/Communication network'], 'PortHandles'), 'Inport'), 'Position'); %#ok<GFLD>
    if iscell(pp), pp = cell2mat(pp); end
    py = pp(3, 2); P = 26; t0 = py - P * nU / 2;
    add_block('simulink/Signal Routing/Mux', [mdl '/Pub all'], 'Inputs', num2str(nU), 'DisplayOption', 'bar', 'ShowName', 'off', ...
        'Position', [xC - 40 t0 xC - 34 t0 + P * nU]);
    for k = 1:nU
        yy = t0 + P * (k - 0.5);
        from(mdl, tagP(k), [xC - 150 yy - 8 xC - 80 yy + 8], ['From ' cfg.duts(k).id]);
        add_line(mdl, ['From ' cfg.duts(k).id '/1'], sprintf('Pub all/%d', k));
    end
    add_line(mdl, 'Pub all/1', 'Communication network/3');
end
php = get_param([mdl '/Communication network'], 'PortHandles');
delay_tag(mdl, php.Outport(1), 'Inbox', sprintf('zeros(%d, 1)', LY.inbox_pad), dt);
if nD > 0, delay_tag(mdl, php.Outport(2), 'TT', sprintf('zeros(%d, 1)', nD), dt); end
% ---- Oracle data bus (Oracle tier only)
if hasO
    yO = yC + hC + 60;
    stage(mdl, 'Oracle data bus', [xC yO xC + wD yO + 70], {'V', cfg.N, [], true; 'I', cfg.n_meas, [], true}, LY.oracle_len, {'Oracle', []}, ...
        'sr2_step(u, ''oracle'')', 'sr2_comm_sample', 25, 'Oracle', ...
        'Oracle data bus: the true value of every signal of the step, with no latency, for each device under test.', '[0.95 0.9 1]');
    feed(mdl, 'Oracle data bus', 1, 'V', 30, 'V oracle'); feed(mdl, 'Oracle data bus', 2, 'I', 30, 'I oracle');
    php = get_param([mdl '/Oracle data bus'], 'PortHandles');
    tag_out(mdl, php.Outport(1), 'Oracle');
end
end

function feed(mdl, blk, port, tag, gap, name)
% From block of tag TAG in line with input PORT of block BLK
if nargin < 6, name = sprintf('%s %s', tag, blk); end
ph = get_param([mdl '/' blk], 'PortHandles');
p = get_param(ph.Inport(port), 'Position');
w = max(40, 9 * numel(tag) + 14);
from(mdl, tag, [p(1) - gap - w, p(2) - 8, p(1) - gap, p(2) + 8], name);
add_line(mdl, [name '/1'], sprintf('%s/%d', blk, port));
end

function h = stage(mdl, name, pos, ins, nout, outs, fcn, fname, prio, icon, desc, color)
% One component of the protection layer: an atomic subsystem whose Interpreted MATLAB Function
% calls one stage of sr2_step. ins: {port, width, indices ([] = all), complex}; outs: {port, indices}.
sp = [mdl '/' name];
h = add_block('built-in/Subsystem', sp, 'Position', pos);
set_param(h, 'TreatAsAtomicUnit', 'on', 'Priority', num2str(prio));
ts = get_dt();
C2RI = sprintf('simulink/Math\nOperations/Complex to\nReal-Imag');
IMF = sprintf('simulink/User-Defined\nFunctions/Interpreted MATLAB\nFunction');
add_block('simulink/Sources/Digital Clock', [sp '/t'], 'SampleTime', ts, 'Position', [180 20 220 44]);
srcs = {'t/1'}; y = 80;
for k = 1:size(ins, 1)
    pn = ins{k, 1};
    add_block('built-in/Inport', [sp '/' pn], 'Position', [30 y 60 y + 14]);
    src = [pn '/1'];
    if ~isempty(ins{k, 3})
        sn = ['Select ' pn];
        add_block('simulink/Signal Routing/Selector', [sp '/' sn], 'NumberOfDimensions', '1', 'IndexOptions', 'Index vector (dialog)', ...
            'Indices', mat2str(ins{k, 3}), 'InputPortWidth', num2str(ins{k, 2}), 'Position', [100 y - 5 150 y + 19]);
        add_line(sp, src, [sn '/1']); src = [sn '/1'];
    end
    if ins{k, 4}
        cn = ['ReIm ' pn];
        add_block(C2RI, [sp '/' cn], 'Position', [180 y - 8 220 y + 22]);
        add_line(sp, src, [cn '/1']);
        srcs(end + 1:end + 2) = {[cn '/1'], [cn '/2']};
    else
        srcs{end + 1} = src; %#ok<AGROW>
    end
    y = y + 60;
end
y = max(y, 140);
add_block('simulink/Signal Routing/Mux', [sp '/Mux'], 'Inputs', num2str(numel(srcs)), 'DisplayOption', 'bar', 'Position', [270 20 276 y - 20]);
for q = 1:numel(srcs), add_line(sp, srcs{q}, sprintf('Mux/%d', q), 'autorouting', 'on'); end
ym = (y - 20 + 20) / 2;
add_block(IMF, [sp '/' fname], 'MATLABFcn', fcn, 'OutputDimensions', num2str(nout), 'SampleTime', ts, ...
    'Position', [330 ym - 30 470 ym + 30]);
add_line(sp, 'Mux/1', [fname '/1']);
for o = 1:size(outs, 1)
    on = outs{o, 1}; yo = ym - 30 * (size(outs, 1) - 1) + 60 * (o - 1);
    add_block('built-in/Outport', [sp '/' on], 'Position', [650 yo - 7 680 yo + 7]);
    if isempty(outs{o, 2})
        add_line(sp, [fname '/1'], [on '/1']);
    else
        sn = ['Select ' on];
        add_block('simulink/Signal Routing/Selector', [sp '/' sn], 'NumberOfDimensions', '1', 'IndexOptions', 'Index vector (dialog)', ...
            'Indices', mat2str(outs{o, 2}), 'InputPortWidth', num2str(nout), 'Position', [540 yo - 12 590 yo + 12]);
        add_line(sp, [fname '/1'], [sn '/1'], 'autorouting', 'on'); add_line(sp, [sn '/1'], [on '/1']);
    end
end
lbl = {};
for k = 1:size(ins, 1), lbl{end + 1} = sprintf('port_label(''input'', %d, ''%s'');', k, short(ins{k, 1})); end %#ok<AGROW>
for o = 1:size(outs, 1), lbl{end + 1} = sprintf('port_label(''output'', %d, ''%s'');', o, outs{o, 1}); end %#ok<AGROW>
mask(h, [strjoin(lbl, ' ') sprintf(' text(0.5, 0.5, ''\\bf%s'', ''horizontalAlignment'', ''center'', ''texmode'', ''on'');', icon)], desc, color);
end

function s = short(p)
% port label: SV ports of several merging units keep their point, others the plain name
if startsWith(p, 'SV '), s = 'SV'; elseif startsWith(p, 'OCR') || startsWith(p, 'PROBE'), s = 'Pub'; else, s = p; end
end

function ts = get_dt()
global SR2 %#ok<GVMIS>
ts = num2str(SR2.dt, 17);
end

function mask(h, disp_, desc, color)
set_param(h, 'Mask', 'on', 'MaskIconUnits', 'normalized', 'MaskIconOpaque', 'opaque', 'MaskDisplay', disp_, ...
    'MaskDescription', desc, 'BackgroundColor', color, 'OpenFcn', 'open_system(gcb, ''force'')');
end

function from(mdl, tag, pos, name)
if nargin < 4, name = tag; end
add_block('simulink/Signal Routing/From', [mdl '/' name], 'GotoTag', tag, 'ShowName', 'off', 'Position', pos);
end

function tag_out(mdl, ph, tag)
p = get_param(ph, 'Position');
g = add_block('simulink/Signal Routing/Goto', [mdl '/Goto ' tag], 'GotoTag', tag, 'ShowName', 'off', ...
    'Position', [p(1) + 40, p(2) - 8, p(1) + 100, p(2) + 8]);
gp = get_param(g, 'PortHandles');
add_line(mdl, ph, gp.Inport(1));
end

function delay_tag(mdl, ph, tag, ic, dt)
p = get_param(ph, 'Position');
add_block('simulink/Discrete/Unit Delay', [mdl '/Delay ' tag], 'SampleTime', dt, 'InitialCondition', ic, 'ShowName', 'off', ...
    'Position', [p(1) + 40 p(2) - 15 p(1) + 70 p(2) + 15]);
add_line(mdl, ph, getfield(get_param([mdl '/Delay ' tag], 'PortHandles'), 'Inport')); %#ok<GFLD>
g = add_block('simulink/Signal Routing/Goto', [mdl '/Goto ' tag], 'GotoTag', tag, 'ShowName', 'off', ...
    'Position', [p(1) + 100 p(2) - 8 p(1) + 160 p(2) + 8]);
add_line(mdl, getfield(get_param([mdl '/Delay ' tag], 'PortHandles'), 'Outport'), getfield(get_param(g, 'PortHandles'), 'Inport')); %#ok<GFLD>
end

function s = describe(D)
% mask text of a device under test: code file and settings
p = D.params; f = fieldnames(p); parts = {};
for k = 1:numel(f)
    x = p.(f{k});
    if islogical(x), x = double(x); end
    if isnumeric(x), parts{end + 1} = sprintf('%s %s', f{k}, mat2str(x, 4)); %#ok<AGROW>
    elseif ischar(x), parts{end + 1} = sprintf('%s %s', f{k}, x); end %#ok<AGROW>
end
s = sprintf(['Device under test %s: code sr2/matlab/dut/%s.m, interface [ds, pub] = %s(ds, in, t, par). ' ...
    'Inputs: Sampled Values of its merging unit (SV) and the datasets the tier delivers (Inbox). ' ...
    'Output: published dataset (Pub: trip, transfer trip, pickup).\nSettings: %s'], D.id, D.fcn, D.fcn, strjoin(parts, ', '));
end
