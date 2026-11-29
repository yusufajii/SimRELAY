function poc_figure()
%POC_FIGURE Figure of the PoC results: share of cases with a relay failure, per stratum and scheme.
%   Failure = any Fault Hunter code except F-6 (sustained DER backfeed). Written to
%   <root>/poc/sr2/fig_failures.png. Labels in English (figure rule of the project).
root = fileparts(fileparts(fileparts(fileparts(mfilename('fullpath')))));
SCH = {'BASE', 'DS-1', 'DS-2', 'LUT-1', 'LUT-2'};
COL = {'#2a78d6', '#eb6834', '#1baf7a', '#eda100', '#e87ba4'};
STR = {'F-1', 'F-2', 'F-3', 'NT', 'F-6', 'OK', 'A0'};
share = nan(numel(STR), numel(SCH)); nn = zeros(numel(STR), numel(SCH));
for s = 1:numel(SCH)
    fs = dir(fullfile(root, 'poc', 'sr2', 'runs', SCH{s}, 'PoC-*.json'));
    f = zeros(numel(STR), 1); n = zeros(numel(STR), 1);
    for k = 1:numel(fs)
        r = jsondecode(fileread(fullfile(fs(k).folder, fs(k).name)));
        q = find(strcmp(STR, r.stratum));
        if isempty(q), continue; end
        c = r.codes; if ischar(c), c = {c}; elseif isempty(c), c = {}; else, c = cellstr(c(:)'); end
        n(q) = n(q) + 1; f(q) = f(q) + any(~strcmp(c, 'F-6'));
    end
    share(:, s) = 100 * f ./ max(n, 1); share(n == 0, s) = NaN; nn(:, s) = n;
end
fig = figure('Color', 'w', 'Position', [100 100 760 420], 'Visible', 'off');
ax = axes(fig); hold(ax, 'on');
off = linspace(-0.28, 0.28, numel(SCH));
h = gobjects(1, numel(SCH));
for s = 1:numel(SCH)
    y = (1:numel(STR)) + off(s);
    h(s) = plot(ax, share(:, s), y, 'o', 'MarkerSize', 7, 'MarkerFaceColor', COL{s}, 'MarkerEdgeColor', 'w', 'LineWidth', 1);
end
set(ax, 'YTick', 1:numel(STR), 'YTickLabel', STR, 'YDir', 'reverse', 'XLim', [-4 104], 'XTick', 0:10:100, 'YLim', [0.4 numel(STR) + 0.6], ...
    'XGrid', 'on', 'GridColor', [0.85 0.85 0.85], 'GridAlpha', 1, 'Box', 'off', 'TickLength', [0 0], ...
    'FontName', 'Arial', 'FontSize', 10, 'XColor', [0.32 0.32 0.31], 'YColor', [0.32 0.32 0.31]);
xlabel(ax, 'Cases with a relay failure (%), F-6 excluded');
ylabel(ax, 'Stratum');
legend(ax, h, SCH, 'Location', 'eastoutside', 'Box', 'off');
exportgraphics(fig, fullfile(root, 'poc', 'sr2', 'fig_failures.png'), 'Resolution', 200);
close(fig);
end
