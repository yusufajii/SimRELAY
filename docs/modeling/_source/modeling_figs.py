"""Modeling diagrams for the SimRELAY 2 EMT modeling document (matplotlib, English labels)."""
import json, math, os, sys
import numpy as np
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib.patches import FancyBboxPatch, Circle, Rectangle, FancyArrowPatch, Polygon

OUT = r'C:/Users/Sir Ucup/Downloads/Tugas Akhir/Modeling/Figures'
P = json.load(open(r'C:/Users/SIRUCU~1/AppData/Local/Temp/claude/s/687274113157/scratchpad/params.json'))
plt.rcParams.update({'font.family': 'Arial', 'font.size': 9, 'axes.edgecolor': '#444',
                     'axes.linewidth': 0.8, 'savefig.dpi': 200, 'savefig.bbox': 'tight',
                     'savefig.facecolor': 'white'})
INK = '#222222'; GRID = '#9aa0a6'; ACC = '#1a5fb4'; ACC2 = '#c64600'; OK = '#2e7d32'; MUTE = '#e8eef7'
WARN = '#b00020'


def save(fig, name):
    fig.savefig(os.path.join(OUT, name)); plt.close(fig); print('fig', name)


# ------------------------------------------------------------------ block diagram helpers
def canvas(w, h):
    fig, ax = plt.subplots(figsize=(w, h)); ax.set_xlim(0, w * 10); ax.set_ylim(0, h * 10)
    ax.set_aspect('equal'); ax.axis('off'); return fig, ax


def box(ax, x, y, w, h, text, fc='white', ec=INK, fs=8.5, bold=False, tc=INK, ls='-'):
    ax.add_patch(FancyBboxPatch((x, y), w, h, boxstyle='round,pad=0.02,rounding_size=0.8',
                                fc=fc, ec=ec, lw=1.0, ls=ls))
    ax.text(x + w / 2, y + h / 2, text, ha='center', va='center', fontsize=fs, color=tc,
            fontweight='bold' if bold else 'normal', linespacing=1.25)
    return (x, y, w, h)


def arrow(ax, p, q, text=None, color=INK, ls='-', off=(0, 1.2), fs=7.5, both=False):
    ax.add_patch(FancyArrowPatch(p, q, arrowstyle='<|-|>' if both else '-|>', mutation_scale=9,
                                 color=color, lw=1.0, ls=ls, shrinkA=0, shrinkB=0))
    if text:
        ax.text((p[0] + q[0]) / 2 + off[0], (p[1] + q[1]) / 2 + off[1], text, ha='center',
                va='bottom', fontsize=fs, color=color)


def R(b):  # right middle
    return (b[0] + b[2], b[1] + b[3] / 2)


def L(b):
    return (b[0], b[1] + b[3] / 2)


def T(b):
    return (b[0] + b[2] / 2, b[1] + b[3])


def B(b):
    return (b[0] + b[2] / 2, b[1])


def group(ax, x, y, w, h, label, ec=GRID):
    ax.add_patch(Rectangle((x, y), w, h, fc='none', ec=ec, lw=0.9, ls=(0, (4, 3))))
    ax.text(x + 1, y + h - 1, label, ha='left', va='top', fontsize=8, color='#555', fontweight='bold')


# ------------------------------------------------------------------ network data (same as sr2_ieee34_source)
M, S = 300, 95
BUS = {'800': (130, M), '802': (230, M), '806': (306, M), '808': (382, M), '810': (382, M + S), '812': (458, M),
       '814': (534, M), '850': (646, M), '816': (722, M), '818': (722, M - S), '820': (722, M - 2 * S),
       '822': (798, M - 2 * S), '824': (798, M), '826': (798, M + S), '828': (874, M), '830': (1004, M),
       '854': (1080, M), '856': (1080, M + S), '852': (1156, M), '832': (1268, M), '888': (1268, M + S),
       '890': (1268, M + 2 * S), '858': (1344, M), '864': (1344, M - S), '834': (1509, M), '842': (1509, M - S),
       '844': (1509, M - 2 * S), '846': (1585, M - 2 * S), '848': (1661, M - 2 * S), '860': (1585, M),
       '836': (1661, M), '840': (1737, M), '862': (1661, M + S), '838': (1661, M + 2 * S),
       'B01': (290, M + 215), 'B02': (390, M + 215), 'B03': (490, M + 215), 'B04': (590, M + 215), 'B05': (490, M + 125)}
LINES = [('800', '802'), ('802', '806'), ('806', '808'), ('808', '810'), ('808', '812'), ('812', '814'), ('850', '816'),
         ('816', '818'), ('818', '820'), ('820', '822'), ('816', '824'), ('824', '826'), ('824', '828'), ('828', '830'),
         ('830', '854'), ('854', '856'), ('854', '852'), ('832', '858'), ('858', '864'), ('858', '834'), ('834', '842'),
         ('842', '844'), ('844', '846'), ('846', '848'), ('834', '860'), ('860', '836'), ('836', '840'), ('836', '862'),
         ('862', '838'), ('888', '890'), ('800', 'B01'), ('B01', 'B02'), ('B02', 'B03'), ('B03', 'B04'), ('B03', 'B05')]
REGS = [('REG1', '814', '850'), ('REG2', '852', '832')]
XFM = ('XFM-1', '832', '888')
IEDS = [('A1', '800', '802'), ('A2', '828', '830'), ('A3', '858', '834'), ('L1', '816', '818'), ('B1', '800', 'B01')]
CAPS = [('C844', '844'), ('C848', '848')]
DERB = ['806', '828', '840', '848', 'B03']
FAULTB = ['812', '830', '834', '848', 'B04', '822']
PARENT = {}
for a, b in LINES + [(r[1], r[2]) for r in REGS] + [(XFM[1], XFM[2])]:
    PARENT[b] = a


def xy(b):
    x, y = BUS[b]; return x, -y


def sld(ax, color_fn=None, show_ied=True, show_der=False, show_fault=False, path=None, labels=True, lw=1.6):
    color_fn = color_fn or (lambda a, b: INK)
    for a, b in LINES:
        (x1, y1), (x2, y2) = xy(a), xy(b)
        if y1 != y2 and x1 != x2:
            ax.plot([x1, x1, x2], [y1, y2, y2], color=color_fn(a, b), lw=lw, solid_capstyle='round')
        else:
            ax.plot([x1, x2], [y1, y2], color=color_fn(a, b), lw=lw, solid_capstyle='round')
    for name, a, b in REGS:
        (x1, y1), (x2, y2) = xy(a), xy(b)
        ax.plot([x1, x2], [y1, y2], color=color_fn(a, b), lw=lw)
        xm = (x1 + x2) / 2
        for dx in (-9, 9):
            ax.add_patch(Circle((xm + dx, y1), 11, fc='white', ec=INK, lw=1.0, zorder=3))
        ax.annotate('', (xm + 18, y1 + 16), (xm - 18, y1 - 16),
                    arrowprops=dict(arrowstyle='-|>', lw=0.8, color=INK), zorder=4)
        ax.text(xm, y1 + 22, name, ha='center', va='bottom', fontsize=7)
    name, a, b = XFM
    (x1, y1), (x2, y2) = xy(a), xy(b)
    ax.plot([x1, x2], [y1, y2], color=color_fn(a, b), lw=lw)
    ym = (y1 + y2) / 2
    for dy in (-8, 8):
        ax.add_patch(Circle((x1, ym + dy), 10, fc='white', ec=INK, lw=1.0, zorder=3))
    ax.text(x1 + 16, ym, name, ha='left', va='center', fontsize=7)
    for bname, (x, y) in BUS.items():
        ax.plot(*xy(bname), 'o', ms=3.2, color=INK, zorder=5)
        if labels:
            ax.text(x + 6, -y + 8, bname, fontsize=6.3, color='#333', zorder=6)
    # substation symbol
    x0, y0 = xy('800')
    ax.plot([x0 - 60, x0], [y0, y0], color=INK, lw=lw)
    for dx in (-48, -32):
        ax.add_patch(Circle((x0 + dx, y0), 11, fc='white', ec=INK, lw=1.0, zorder=3))
    ax.text(x0 - 40, y0 + 18, 'GI 150/20 kV', ha='center', fontsize=7)
    for cname, b in CAPS:
        x, y = xy(b)
        ax.plot([x, x + 26], [y, y], color=INK, lw=1)
        ax.plot([x + 26, x + 26], [y - 8, y + 8], color=INK, lw=1.4)
        ax.plot([x + 31, x + 31], [y - 8, y + 8], color=INK, lw=1.4)
        ax.text(x + 36, y, cname, fontsize=6.5, va='center')
    if show_ied:
        for iid, a, b in IEDS:
            (x1, y1), (x2, y2) = xy(a), xy(b)
            if x1 == x2:
                px, py = x1, y1 + (y2 - y1) * 0.35
            elif y1 == y2:
                px, py = x1 + (x2 - x1) * 0.35, y1
            else:
                px, py = x1, y1 + (y2 - y1) * 0.5
            ax.add_patch(Rectangle((px - 9, py - 9), 18, 18, fc=ACC, ec=ACC, zorder=7))
            ax.text(px, py + 14, iid, ha='center', va='bottom', fontsize=7.5, color=ACC, fontweight='bold', zorder=8)
    if show_der:
        for b in DERB + ['824']:
            x, y = xy(b)
            ax.add_patch(Circle((x, y - 26), 10, fc='white', ec=OK, lw=1.4, zorder=7))
            ax.plot([x, x], [y, y - 16], color=OK, lw=1)
            ax.text(x, y - 26, '~', ha='center', va='center', fontsize=8, color=OK, zorder=8)
    if show_fault:
        for b in FAULTB:
            x, y = xy(b)
            ax.plot([x], [y], marker=(3, 0, 180), ms=9, color=ACC2, zorder=9)
    if path:
        for a, b in path:
            (x1, y1), (x2, y2) = xy(a), xy(b)
            ax.plot([x1, x2], [y1, y2], color=ACC2, lw=4, alpha=0.35, zorder=1)
    ax.set_aspect('equal'); ax.axis('off')


def fig_sld():
    fig, ax = plt.subplots(figsize=(12, 5)); sld(ax, show_der=True, show_fault=True)
    from matplotlib.lines import Line2D
    h = [Line2D([], [], marker='s', ls='', color=ACC, label='IED (protection point)'),
         Line2D([], [], marker='o', ls='', mfc='white', mec=OK, label='DER location (candidate)'),
         Line2D([], [], marker=(3, 0, 180), ls='', color=ACC2, label='Fault bus (campaign)')]
    ax.legend(handles=h, loc='upper center', bbox_to_anchor=(0.5, 0.0), ncol=3, frameon=False, fontsize=8)
    save(fig, 'F01_sld_ieee34_20kV.png')


def fig_zones():
    def col(a, b):
        if a in ('888', '890') or b in ('888', '890'): return '#8e24aa'
        if a.startswith('B') or b.startswith('B'): return OK
        if b in ('810', '818', '820', '822', '826', '856', '864', '838', '862'): return ACC2
        return ACC
    fig, ax = plt.subplots(figsize=(11, 4.2)); sld(ax, color_fn=col, show_ied=False)
    from matplotlib.lines import Line2D
    h = [Line2D([], [], color=ACC, lw=2, label='Feeder A main, 20 kV'),
         Line2D([], [], color=ACC2, lw=2, label='Lateral (three-phase three-wire), 20 kV'),
         Line2D([], [], color='#8e24aa', lw=2, label='4.16 kV section behind XFM-1'),
         Line2D([], [], color=OK, lw=2, label='Feeder B equivalent, 20 kV')]
    ax.legend(handles=h, loc='upper center', bbox_to_anchor=(0.5, 0.0), ncol=4, frameon=False, fontsize=8)
    save(fig, 'F03_topology_zones.png')


def fig_feederB():
    fig, ax = plt.subplots(figsize=(6, 3))
    keep = {'800', 'B01', 'B02', 'B03', 'B04', 'B05', '802'}
    for a, b in LINES:
        if a in keep and b in keep:
            (x1, y1), (x2, y2) = xy(a), xy(b)
            if y1 != y2 and x1 != x2:
                ax.plot([x1, x1, x2], [y1, y2, y2], color=OK if 'B' in a + b else INK, lw=1.8)
            else:
                ax.plot([x1, x2], [y1, y2], color=OK if 'B' in a + b else INK, lw=1.8)
    loads = {'B02': 150, 'B03': 120, 'B04': 105, 'B05': 90}
    for b in keep:
        x, y = xy(b); ax.plot(x, y, 'o', color=INK, ms=4); ax.text(x + 5, y + 7, b, fontsize=8)
        if b in loads:
            ax.annotate('', (x, y - 30), (x, y), arrowprops=dict(arrowstyle='-|>', color=INK, lw=0.9))
            ax.text(x + 4, y - 30, f'{loads[b]} kW', fontsize=7, va='top')
    x, y = xy('800'); ax.plot([x, x], [y, -(M + 215)], color=OK, lw=1.8)
    x1, y1 = xy('B01'); ax.add_patch(Rectangle((x - 9 + 0, y1 - 9), 18, 18, fc=ACC, ec=ACC))
    ax.text(x + 14, y1 + 10, 'B1', color=ACC, fontweight='bold', fontsize=8)
    x, y = xy('B03'); ax.add_patch(Circle((x, y - 62), 10, fc='white', ec=OK, lw=1.4)); ax.text(x, y - 62, '~', ha='center', va='center', color=OK)
    ax.text(x + 14, y - 62, 'DER at B03', fontsize=7, va='center', color=OK)
    x, y = xy('B04'); ax.plot([x], [y], marker=(3, 0, 180), ms=9, color=ACC2)
    ax.set_aspect('equal'); ax.axis('off')
    save(fig, 'F05_feeder_B.png')


def fig_source():
    fig, ax = canvas(9, 2.6)
    b0 = box(ax, 2, 8, 14, 10, '150 kV grid\n40 kA, 10.4 GVA\nX/R 10')
    b1 = box(ax, 24, 8, 12, 10, 'Zgrid\nR + jX')
    b2 = box(ax, 44, 8, 16, 10, 'Transformer 30 MVA\n150/22/10 kV, tap 5\nYNyn0+d, uk 12.5 %')
    b3 = box(ax, 68, 8, 10, 10, 'Bus 800\n1.05 pu')
    arrow(ax, R(b0), L(b1)); arrow(ax, R(b1), L(b2)); arrow(ax, R(b2), L(b3))
    b4 = box(ax, 46, 0.5, 12, 5, 'NGR 40 ohm', fc=MUTE)
    ax.plot([52, 52], [5.5, 8], color=INK, lw=1)
    ax.text(80, 13, 'Z1 = 0.040 + j2.058 ohm\nIsc3 = 5.88 kA\nIslg = 302 A', fontsize=8, va='center')
    save(fig, 'F02_source_thevenin.png')


def fig_line():
    fig, (a1, a2) = plt.subplots(1, 2, figsize=(9, 3.2), gridspec_kw={'width_ratios': [1, 1.5]})
    xs, ys = [0, 2.5, 7.0], [28, 28, 28]
    a1.plot([-0.5, 7.5], [28.3, 28.3], color='#8d6e63', lw=6)
    a1.plot([3.5, 3.5], [0, 28.3], color='#8d6e63', lw=5)
    for x, y, p in zip(xs, ys, 'BAC'):
        a1.plot(x, y + 0.8, 'o', ms=8, color=ACC); a1.text(x, y + 2.2, p, ha='center', fontsize=9)
    a1.annotate('', (0, 26), (2.5, 26), arrowprops=dict(arrowstyle='<->', lw=0.8)); a1.text(1.25, 24.6, '2.5 ft', ha='center', fontsize=7)
    a1.annotate('', (2.5, 26), (7.0, 26), arrowprops=dict(arrowstyle='<->', lw=0.8)); a1.text(5.6, 24.6, '4.5 ft', ha='center', fontsize=7)
    a1.text(4.2, 14, 'Spacing 500\nthree wire\nno neutral', ha='left', fontsize=8)
    a1.set_xlim(-2, 9); a1.set_ylim(0, 34); a1.set_aspect('equal'); a1.axis('off')
    a2.set_xlim(0, 100); a2.set_ylim(0, 50); a2.axis('off')
    a2.plot([5, 25], [30, 30], color=INK, lw=1.2); a2.plot([75, 95], [30, 30], color=INK, lw=1.2)
    a2.add_patch(Rectangle((25, 24), 50, 12, fc='white', ec=INK)); a2.text(50, 30, 'Zabc  (3x3, Carson)', ha='center', va='center', fontsize=9)
    for x in (18, 82):
        a2.plot([x, x], [30, 22], color=INK, lw=1); a2.plot([x - 4, x + 4], [22, 22], color=INK, lw=1.4); a2.plot([x - 4, x + 4], [19.5, 19.5], color=INK, lw=1.4)
        a2.plot([x, x], [19.5, 12], color=INK, lw=1); a2.text(x, 8, 'Yabc / 2', ha='center', fontsize=8, color=GRID)
    a2.text(50, 44, 'Three-Phase PI Section per segment', ha='center', fontsize=9, fontweight='bold')
    a2.text(50, 2, 'Shunt admittance neglected in the phasor model; included in the EMT model', ha='center', fontsize=7.5, color='#555')
    save(fig, 'F04_line_model.png')


def fig_regcap():
    fig, ax = canvas(9, 2.8)
    b0 = box(ax, 2, 10, 12, 8, 'Bus 814\nor 852')
    b1 = box(ax, 22, 8, 20, 12, 'Step regulator\nper phase, 32 steps\n0.625 % per step')
    b2 = box(ax, 50, 10, 12, 8, 'Bus 850\nor 832')
    arrow(ax, R(b0), L(b1)); arrow(ax, R(b1), L(b2))
    b3 = box(ax, 22, 0.5, 20, 5, 'Taps fixed per run', fc=MUTE, fs=8)
    b4 = box(ax, 70, 8, 18, 12, 'Shunt capacitor\ndelta, ungrounded\nC844 300 kvar\nC848 450 kvar')
    save(fig, 'F06_regulator_capacitor.png')


def fig_ied_chain():
    fig, ax = canvas(11, 3.6)
    group(ax, 1, 2, 20, 32, 'Primary')
    c1 = box(ax, 3, 20, 16, 8, 'CT\nsaturable core')
    c2 = box(ax, 3, 7, 16, 8, 'VT\nsaturable core')
    group(ax, 24, 2, 17, 32, 'Merging unit')
    m = box(ax, 26, 11, 13, 14, 'A/D 80 spc\n9-2 LE\nPTP sync')
    group(ax, 45, 2, 39, 32, 'IED (device under test)')
    d = box(ax, 47, 13, 11, 10, 'DFT\none cycle')
    r1 = box(ax, 62, 21, 12, 7, '67P')
    r2 = box(ax, 62, 8, 12, 7, '51N')
    lg = box(ax, 76.5, 13, 6, 10, 'OR')
    group(ax, 88, 2, 21, 32, 'Breaker')
    ci = box(ax, 90, 19, 17, 9, 'CB interface\nGOOSE sub')
    cb = box(ax, 90, 5, 17, 9, 'Three-Phase\nBreaker')
    arrow(ax, R(c1), (26, 20)); arrow(ax, R(c2), (26, 16))
    arrow(ax, R(m), L(d))
    ax.text(42.5, 19.5, 'SV', ha='center', fontsize=7.5)
    arrow(ax, (58, 20), L(r1)); arrow(ax, (58, 16), L(r2))
    arrow(ax, R(r1), (76.5, 20)); arrow(ax, R(r2), (76.5, 16))
    arrow(ax, R(lg), L(ci)); ax.text(86, 24.5, 'GOOSE', ha='center', fontsize=7.5)
    arrow(ax, B(ci), T(cb)); ax.text(99.5 + 4.5, 16.2, 't_cb', ha='center', fontsize=7.5)
    save(fig, 'F08_ied_signal_chain.png')


def fig_ct():
    fig, axs = plt.subplots(1, 3, figsize=(11, 3.1), gridspec_kw={'width_ratios': [1.1, 1, 1.4]})
    a = axs[0]; a.set_xlim(0, 100); a.set_ylim(0, 60); a.axis('off')
    a.text(50, 56, 'CT equivalent (secondary side)', ha='center', fontweight='bold', fontsize=8.5)
    a.plot([5, 25], [40, 40], color=INK); a.add_patch(Circle((15, 40), 6, fc='white', ec=INK)); a.text(15, 40, 'Is/N', ha='center', va='center', fontsize=7)
    a.plot([25, 45], [40, 40], color=INK); a.add_patch(Rectangle((45, 36), 18, 8, fc='white', ec=INK)); a.text(54, 40, 'Rct', ha='center', va='center', fontsize=7.5)
    a.plot([63, 90], [40, 40], color=INK); a.add_patch(Rectangle((84, 20), 10, 14, fc='white', ec=INK)); a.text(89, 27, 'Rb', ha='center', va='center', fontsize=7.5)
    a.plot([89, 89], [40, 34], color=INK); a.plot([89, 89], [20, 10], color=INK)
    a.plot([35, 35], [40, 32], color=INK); a.add_patch(Rectangle((29, 18), 12, 14, fc=MUTE, ec=INK)); a.text(35, 25, 'Lm(i)\nsat.', ha='center', va='center', fontsize=7)
    a.plot([35, 35], [18, 10], color=INK); a.plot([5, 89], [10, 10], color=INK); a.plot([5, 5], [10, 40], color=INK)
    b = axs[1]
    i = np.logspace(-3, 1, 200); vk = 110
    v = np.where(i < 0.02, vk * i / 0.02 * 0.9, vk * (0.9 + 0.1 * np.log10(i / 0.02) / 2.7))
    b.loglog(i, v, color=ACC, lw=1.6); b.axhline(vk, color=GRID, ls='--', lw=0.8); b.text(1.3e-3, vk * 1.08, 'knee Vk', fontsize=7, color='#555')
    b.set_xlabel('Iexc (A)'); b.set_ylabel('Vexc (V)'); b.set_title('Excitation curve', fontsize=8.5); b.grid(True, which='both', lw=0.3, color='#ddd')
    c = axs[2]
    f = 50; dt = 1 / 20000; t = np.arange(0, 0.08, dt); tau = 0.03
    ip = 20 * (np.sin(2 * np.pi * f * t - np.pi / 2) + np.exp(-t / tau))
    lam = 0.0; lam_s = 0.35; Rb = 2.0; isec = []
    for k in range(len(t)):
        im = 0.002 * lam / lam_s if abs(lam) < lam_s else np.sign(lam) * (0.002 + (abs(lam) - lam_s) * 400)
        ise = ip[k] - im; lam += Rb * ise * dt; isec.append(ise)
    c.plot(t * 1e3, ip, color=GRID, lw=1.1, label='Ideal Ip/N')
    c.plot(t * 1e3, isec, color=ACC2, lw=1.3, label='Secondary with saturation')
    c.set_xlabel('t (ms)'); c.set_ylabel('i (A secondary)'); c.set_title('Illustration: DC offset drives the core into saturation', fontsize=8.5)
    c.legend(frameon=False, fontsize=7); c.grid(True, lw=0.3, color='#ddd')
    fig.tight_layout(); save(fig, 'F09_ct_vt_saturation.png')


def iec_si(M, tms):
    return tms * 0.14 / (M ** 0.02 - 1)


def fig_docr():
    fig, (a, b) = plt.subplots(1, 2, figsize=(10, 3.6), gridspec_kw={'width_ratios': [1.4, 1]})
    M_ = np.logspace(np.log10(1.05), np.log10(30), 200)
    for tms in (0.05, 0.1, 0.2, 0.5, 1.0):
        a.loglog(M_, iec_si(M_, tms), lw=1.3, label=f'TMS {tms}')
    a.set_xlabel('M = I / Ip'); a.set_ylabel('t (s)'); a.set_title('IEC standard inverse, t = TMS 0.14 / (M^0.02 - 1)', fontsize=8.5)
    a.grid(True, which='both', lw=0.3, color='#ddd'); a.legend(frameon=False, fontsize=7); a.set_ylim(0.02, 100)
    b = fig.add_subplot(1, 2, 2, projection='polar'); fig.delaxes(fig.axes[1])
    b.set_theta_zero_location('E'); mta = math.radians(45)
    th = np.linspace(mta - math.pi / 2, mta + math.pi / 2, 100)
    b.fill_between(th, 0, 1, color=ACC, alpha=0.15); b.plot([mta, mta], [0, 1], color=ACC, lw=1.5)
    b.plot([0, 0], [0, 1], color=INK, lw=1.2); b.text(0.0, 1.18, 'Vpol', fontsize=7.5, ha='center')
    b.text(mta, 1.2, 'MTA 45 deg', fontsize=7.5, color=ACC, ha='center')
    b.text(mta + math.pi, 0.6, 'Reverse\nblock', fontsize=7, ha='center', color='#555')
    b.text(mta, 0.55, 'Forward\ntrip', fontsize=7, ha='center', color=ACC)
    b.set_xticklabels([]); b.set_rticks([]); b.set_title('67P directional element', fontsize=8.5, pad=12)
    fig.tight_layout(); save(fig, 'F10_docr_characteristic.png')


def fig_cb():
    fig, ax = plt.subplots(figsize=(10, 2.4))
    ev = [(0, 'Fault inception t_on'), (6, 'Pickup'), (40, 'Trip decision'), (41, 'GOOSE received'), (101, 'Contacts part (t_cb 60 ms)'), (108, 'Arc extinguished at current zero')]
    ax.plot([-5, 115], [0, 0], color=INK, lw=1)
    for k, (t, s) in enumerate(ev):
        ax.plot(t, 0, 'o', color=ACC if k < 4 else ACC2, ms=6)
        ax.text(t, 0.35 if k % 2 == 0 else -0.35, s, ha='center', va='bottom' if k % 2 == 0 else 'top', fontsize=7.5, rotation=0)
    ax.annotate('', (41, -0.9), (101, -0.9), arrowprops=dict(arrowstyle='<->', lw=0.8)); ax.text(71, -1.0, 'Breaker opening time', ha='center', va='top', fontsize=7.5)
    ax.set_xlim(-8, 120); ax.set_ylim(-1.6, 1.2); ax.set_yticks([]); ax.set_xlabel('time after fault (ms, example for a 51N trip at 40 ms)')
    for s in ('left', 'right', 'top'): ax.spines[s].set_visible(False)
    save(fig, 'F11_cb_timing.png')


def fig_comm():
    fig, ax = canvas(11, 5)
    group(ax, 1, 24, 40, 24, 'Substation GI: LAN on fibre')
    a1 = box(ax, 3, 36, 10, 7, 'A1'); b1 = box(ax, 16, 36, 10, 7, 'B1'); gw = box(ax, 29, 36, 10, 7, 'GW')
    mu = box(ax, 3, 26, 23, 6, 'MU (SV, process bus)', fc=MUTE)
    arrow(ax, T(mu), B(a1), None); arrow(ax, (20, 32), B(b1))
    arrow(ax, R(a1), L(b1), 'GOOSE 4 ms', both=True, off=(0, 3.5))
    arrow(ax, R(b1), L(gw), 'MMS 0.1 s', both=True, off=(0, 3.5))
    group(ax, 60, 24, 49, 24, 'Control centre')
    p = box(ax, 70, 32, 30, 10, 'Central unit P\nadaptive algorithm', bold=True)
    arrow(ax, R(gw), L(p), 'MMS 0.1 s, fibre', both=True, off=(0, 0.8))
    group(ax, 1, 1, 108, 19, 'Field sites: wireless WAN (private 5G / 4G APN + VPN)')
    xs = [3, 16, 29, 42, 55, 70, 85]
    nm = ['A2', 'A3', 'L1', 'DER', 'REG1, REG2', 'C844, C848', 'AMI']
    for x, n in zip(xs, nm):
        bb = box(ax, x, 5, 12 if n not in ('REG1, REG2', 'C844, C848') else 13, 7, n)
    ax.annotate('', (85, 32), (60, 13), arrowprops=dict(arrowstyle='<|-|>', lw=1.0, color=ACC))
    ax.text(74, 22, 'MMS 0.2 s (report, setting group)', fontsize=7.5, color=ACC, rotation=0)
    ax.annotate('', (9, 12), (22, 12), arrowprops=dict(arrowstyle='<|-|>', lw=0.9, color=ACC2))
    ax.text(15.5, 13, 'R-GOOSE 10 ms', fontsize=7, color=ACC2, ha='center')
    ax.annotate('', (48, 12), (35, 12), arrowprops=dict(arrowstyle='<|-|>', lw=0.9, color=ACC2))
    ax.text(41.5, 13, 'TT 50 ms', fontsize=7, color=ACC2, ha='center')
    save(fig, 'F12_comm_tier3.png')


def fig_gfm():
    fig, ax = canvas(11, 3)
    a = box(ax, 2, 12, 13, 9, 'P-f droop\nQ-V droop')
    b = box(ax, 20, 12, 15, 9, 'Voltage reference\nE, theta')
    c = box(ax, 40, 12, 15, 9, 'Virtual impedance\nRv + jXv')
    d = box(ax, 60, 12, 15, 9, 'Current limiter\nImax 1.3 pu')
    e = box(ax, 80, 12, 16, 9, 'Average VSC\n+ LC filter')
    f = box(ax, 100, 12, 8, 9, 'Grid')
    for p_, q_ in ((a, b), (b, c), (c, d), (d, e), (e, f)): arrow(ax, R(p_), L(q_))
    ax.annotate('', (9, 12), (104, 12), arrowprops=dict(arrowstyle='-|>', lw=0.8, color=GRID, connectionstyle='bar,fraction=-0.08'))
    ax.text(56, 1, 'Measured P, Q, V feedback', fontsize=7.5, color='#555', ha='center')
    save(fig, 'F13_der_gfm.png')


def fig_gfl():
    fig, ax = canvas(11, 3)
    a = box(ax, 2, 12, 12, 9, 'SRF-PLL\non V1')
    b = box(ax, 18, 12, 15, 9, 'P, Q reference\nFRT: reactive\npriority kq 2')
    c = box(ax, 38, 12, 15, 9, 'Current limiter\nImax 1.2 pu')
    d = box(ax, 58, 12, 16, 9, 'dq current\ncontroller')
    e = box(ax, 79, 12, 16, 9, 'Average VSC\n+ L filter')
    f = box(ax, 100, 12, 8, 9, 'Grid')
    for p_, q_ in ((a, b), (b, c), (c, d), (d, e), (e, f)): arrow(ax, R(p_), L(q_))
    ax.text(56, 4, 'Ride-through and anti-islanding: IEEE 1547-2018 category III (UV1 0.88 pu 21 s, UV2 0.50 pu 2 s)', fontsize=7.5, color='#555', ha='center')
    save(fig, 'F14_der_gfl.png')


def fig_sg():
    fig, (a, b) = plt.subplots(1, 2, figsize=(10, 2.9), gridspec_kw={'width_ratios': [1, 1.3]})
    a.set_xlim(0, 100); a.set_ylim(0, 50); a.axis('off')
    a.add_patch(Circle((18, 25), 9, fc='white', ec=INK)); a.text(18, 25, "E''", ha='center', va='center')
    a.plot([27, 40], [25, 25], color=INK); a.add_patch(Rectangle((40, 20), 22, 10, fc='white', ec=INK)); a.text(51, 25, "jX(t)", ha='center', va='center')
    a.plot([62, 90], [25, 25], color=INK); a.text(91, 25, 'Bus', va='center', fontsize=8)
    a.text(50, 42, 'Synchronous Machine pu Standard', ha='center', fontsize=8.5, fontweight='bold')
    a.text(50, 8, "X'' 0.15, X' 0.25, Xd 1.0 pu; T'' 0.03 s, T' 0.6 s; H 1.0 s", ha='center', fontsize=7.5)
    t = np.linspace(0, 1.5, 400)
    x = 1 / (1 / 1.0 + (1 / 0.25 - 1 / 1.0) * np.exp(-t / 0.6) + (1 / 0.15 - 1 / 0.25) * np.exp(-t / 0.03))
    b.plot(t, 1 / x, color=ACC, lw=1.6)
    b.set_xlabel('t after fault (s)'); b.set_ylabel('Fault current (pu of rating)'); b.grid(True, lw=0.3, color='#ddd')
    b.set_title('Decay of the SG fault contribution (terminal short circuit)', fontsize=8.5)
    fig.tight_layout(); save(fig, 'F15_der_sg.png')


def fig_dertx():
    fig, ax = canvas(10, 2.8)
    a = box(ax, 2, 9, 14, 9, 'DER\n(SG, GFL, GFM)')
    t = box(ax, 24, 7, 18, 13, 'Interface\ntransformer\nD side: DER\nYg side: 20 kV')
    g = box(ax, 50, 9, 14, 9, 'Bus 20 kV')
    arrow(ax, R(a), L(t)); arrow(ax, R(t), L(g))
    ax.text(70, 18, 'YgD: grounded star on the 20 kV side', fontsize=8)
    ax.text(70, 13, 'adds a zero-sequence source at the DER bus', fontsize=8)
    ax.text(70, 8, 'changes 3I0 seen by 51N (ground fault sharing)', fontsize=8)
    save(fig, 'F16_der_interface_tx.png')


def fig_latin():
    pl = ['SG806', 'SG828', 'SG840', 'SG848', 'SGB03', 'GFL806', 'GFL828', 'GFL840', 'GFL848', 'GFLB03']
    pen = [20, 40, 60, 80, 100, 120]; lv = [40, 70, 100]
    fig, ax = plt.subplots(figsize=(9, 3.6))
    for k in range(10):
        for m in range(3):
            s = 3 * k + m; i = s % 6; l = (s + s // 6) % 3
            ax.scatter(k + (m - 1) * 0.18, pen[i], s=60, marker='os^'[l], color=[ACC, OK, ACC2][l], zorder=3)
    from matplotlib.lines import Line2D
    ax.legend(handles=[Line2D([], [], marker='os^'[l], ls='', color=[ACC, OK, ACC2][l], label=f'Load {lv[l]} %') for l in range(3)],
              frameon=False, fontsize=7.5, loc='upper left', bbox_to_anchor=(1, 1))
    ax.set_xticks(range(10)); ax.set_xticklabels(pl, rotation=0, fontsize=7.5)
    ax.set_yticks(pen); ax.set_ylabel('Penetration (% of 1,769 kW)'); ax.grid(True, axis='y', lw=0.3, color='#ddd')
    ax.set_title('C1a Latin square: 10 placements x 3 states (i = s mod 6, l = (s + floor(s/6)) mod 3)', fontsize=8.5)
    save(fig, 'F17_der_penetration_location.png')


def fig_faults():
    fig, axs = plt.subplots(1, 4, figsize=(10, 2.5))
    names = ['SLG (a-g)', 'LLG (ab-g)', 'LLLG (abc-g)', 'LLL (abc)']
    conn = [([0], True), ([0, 1], True), ([0, 1, 2], True), ([0, 1, 2], False)]
    for ax, n, (ph, gnd) in zip(axs, names, conn):
        ax.set_xlim(0, 10); ax.set_ylim(0, 10); ax.axis('off'); ax.set_title(n, fontsize=8.5)
        for k, y in enumerate((8.5, 7, 5.5)):
            ax.plot([0.5, 9.5], [y, y], color=INK, lw=1.2); ax.text(0.1, y, 'abc'[k], va='center', fontsize=8)
        xs = [3 + 2 * j for j in range(len(ph))]
        for x, k in zip(xs, ph):
            y = (8.5, 7, 5.5)[k]; ax.plot([x, x], [y, 3.8], color=ACC2, lw=1.1); ax.plot(x, y, 'o', ms=3, color=ACC2)
            ax.add_patch(Rectangle((x - 0.35, 3.0), 0.7, 0.8, fc='white', ec=ACC2)); ax.plot([x, x], [3.0, 2.4], color=ACC2)
        if len(xs) > 1: ax.plot([xs[0], xs[-1]], [2.4, 2.4], color=ACC2)
        if gnd:
            x0 = xs[len(xs) // 2] if len(xs) > 1 else xs[0]
            ax.plot([x0, x0], [2.4, 1.6], color=ACC2); ax.add_patch(Rectangle((x0 - 0.4, 0.8), 0.8, 0.8, fc=MUTE, ec=ACC2))
            ax.text(x0 + 0.7, 1.2, 'Rg', fontsize=7); ax.plot([x0 - 0.8, x0 + 0.8], [0.6, 0.6], color=INK)
        ax.text(xs[-1] + 0.6, 3.4, 'Ron', fontsize=7)
    save(fig, 'F18_fault_types.png')


def fig_faultloc():
    fig, ax = plt.subplots(figsize=(11, 4.2)); sld(ax, show_fault=True)
    for b in FAULTB:
        x, y = xy(b); ax.text(x, y - 24, b, ha='center', fontsize=7.5, color=ACC2, fontweight='bold')
    save(fig, 'F19_fault_locations.png')


def fig_load():
    fig, (a, b) = plt.subplots(1, 2, figsize=(10, 2.8), gridspec_kw={'width_ratios': [1, 1.3]})
    a.set_xlim(0, 100); a.set_ylim(0, 60); a.axis('off')
    pts = {'a': (20, 50), 'b': (80, 50), 'c': (50, 10)}
    for (p, q) in (('a', 'b'), ('b', 'c'), ('c', 'a')):
        (x1, y1), (x2, y2) = pts[p], pts[q]
        a.plot([x1, x2], [y1, y2], color=INK); xm, ym = (x1 + x2) / 2, (y1 + y2) / 2
        a.add_patch(Rectangle((xm - 6, ym - 4), 12, 8, fc='white', ec=INK, zorder=3)); a.text(xm, ym, 'R+jX', ha='center', va='center', fontsize=7, zorder=4)
    for k, (x, y) in pts.items(): a.text(x, y + 4, k, ha='center', fontsize=8)
    a.set_title('Constant impedance, delta', fontsize=8.5)
    lv = [40, 55, 70, 85, 100]; col = [ACC, GRID, ACC, GRID, ACC]
    b.bar([str(v) for v in lv], [1769 * v / 100 for v in lv], color=col)
    b.set_xlabel('Load level (%)'); b.set_ylabel('Feeder A load (kW)'); b.set_title('Design levels (blue) and in-between levels (grey)', fontsize=8.5)
    b.grid(True, axis='y', lw=0.3, color='#ddd')
    fig.tight_layout(); save(fig, 'F20_load_model.png')


def fig_outer():
    fig, ax = canvas(11, 3.6)
    a = box(ax, 2, 20, 15, 9, 'Condition change\nDER in or out\nload step')
    b = box(ax, 22, 20, 16, 9, 'Status report\nMMS RPT 0.2 s')
    c = box(ax, 43, 20, 18, 9, 'Central unit P\nscheme computes\nsetting group', bold=True)
    d = box(ax, 66, 20, 17, 9, 'SG command\nMMS Operate 0.2 s')
    e = box(ax, 88, 20, 20, 9, 'Relay activates group\n51 progress kept')
    for p_, q_ in ((a, b), (b, c), (c, d), (d, e)): arrow(ax, R(p_), L(q_))
    ax.plot([9.5, 9.5], [20, 12], color=GRID, lw=0.8); ax.plot([98, 98], [20, 12], color=GRID, lw=0.8)
    ax.annotate('', (9.5, 12), (98, 12), arrowprops=dict(arrowstyle='<->', lw=0.9, color=ACC2))
    ax.text(54, 13, 't_adapt = t_a - t_c', ha='center', fontsize=8.5, color=ACC2)
    ax.text(9.5, 9, 't_c', ha='center', fontsize=8); ax.text(98, 9, 't_a', ha='center', fontsize=8)
    f = box(ax, 43, 1, 18, 6, 'Fallback: hold last group\nfor T_hold, then default', fc=MUTE, fs=7.5)
    arrow(ax, B(c), T(f), None, ls='--', color=GRID)
    save(fig, 'F21_adaptive_outer_loop.png')


def fig_lut():
    fig, (a, b) = plt.subplots(1, 2, figsize=(10, 3.2))
    rng = np.random.default_rng(3)
    cent = np.array([[0.2, 0.3], [0.7, 0.4], [0.4, 0.8], [0.85, 0.85]])
    for k, c in enumerate(cent):
        pts = c + 0.07 * rng.standard_normal((40, 2)); a.scatter(pts[:, 0], pts[:, 1], s=8, color=['#90caf9', '#a5d6a7', '#ffcc80', '#ce93d8'][k])
        a.scatter(*c, s=70, marker='*', color=INK, zorder=3)
    a.scatter([0.55], [0.6], s=50, marker='x', color=ACC2, zorder=4); a.text(0.57, 0.62, 'state x', fontsize=7.5, color=ACC2)
    a.set_title('LUT-1: k-means groups per IED (K = 4), medoid = group', fontsize=8.5)
    a.set_xlabel('feature 1 (e.g. DER output, pu)'); a.set_ylabel('feature 2 (e.g. load level)'); a.grid(True, lw=0.3, color='#ddd')
    X, Y = np.meshgrid([40, 100], [0, 50, 100, 150])
    b.scatter(X, Y, s=40, color=ACC, zorder=3)
    for x in (40, 100): b.plot([x, x], [0, 150], color=GRID, lw=0.7)
    for y in (0, 50, 100, 150): b.plot([40, 100], [y, y], color=GRID, lw=0.7)
    b.scatter([70], [80], s=50, marker='x', color=ACC2, zorder=4); b.text(72, 84, 's(x, y) bilinear', fontsize=7.5, color=ACC2)
    b.set_xlabel('Load (%)'); b.set_ylabel('Penetration (%)'); b.set_title('LUT-2: grid of DS-1 settings, bilinear interpolation', fontsize=8.5)
    fig.tight_layout(); save(fig, 'F22_lut_design.png')


def fig_ds():
    fig, ax = canvas(11, 3.6)
    group(ax, 1, 1, 60, 34, 'DS-1: central study at P')
    a = box(ax, 3, 22, 17, 9, 'State x\nDER, load, island')
    b = box(ax, 23, 22, 17, 9, 'Short-circuit study\nLLL, SLG Rf 0 and 20')
    c = box(ax, 43, 22, 16, 9, 'Pickups\n(load, backfeed)')
    d = box(ax, 23, 6, 17, 10, 'TMS fixed-point\niteration, CTI 0.3 s\npriority rules')
    e = box(ax, 43, 6, 16, 10, 'Setting group\nto relays (MMS)')
    arrow(ax, R(a), L(b)); arrow(ax, R(b), L(c)); arrow(ax, B(c), (40, 13)); arrow(ax, R(d), L(e))
    group(ax, 64, 1, 45, 34, 'DS-2: local adaptation in the relay')
    f = box(ax, 66, 22, 19, 9, 'Measure load\nevery 1 s')
    g = box(ax, 88, 22, 19, 9, 'p51 = 1.5 I_load\nn51 = 2 I0')
    h = box(ax, 66, 6, 19, 10, '50 element\n40 ms delay\nblocked by BLK')
    i = box(ax, 88, 6, 19, 10, 'R-GOOSE BLK\nfrom downstream')
    arrow(ax, R(f), L(g)); arrow(ax, L(i), R(h))
    save(fig, 'F23_ds_design.png')


def fig_base_tcc():
    base = {s['id']: s for s in P['base']}
    fig, ax = plt.subplots(figsize=(8, 4))
    I = np.logspace(1, 4, 300)
    for k, (iid, c) in enumerate([('A1', ACC), ('A2', OK), ('A3', ACC2), ('L1', '#8e24aa'), ('B1', '#6d4c41')]):
        s = base[iid]; M_ = I / s['p51']; t = np.where(M_ > 1.03, iec_si(np.maximum(M_, 1.03), s['tms_p']), np.nan)
        if s['p50'] > 0: t = np.where(I > s['p50'], 0.02, t)
        ax.loglog(I, t, color=c, lw=1.6, label=f"{iid}  Ip {s['p51']} A  TMS {s['tms_p']}" + (f"  50P {s['p50']} A" if s['p50'] else ''))
    ax.set_xlabel('Primary current (A)'); ax.set_ylabel('Operating time (s)'); ax.set_ylim(0.01, 100)
    ax.grid(True, which='both', lw=0.3, color='#ddd'); ax.legend(frameon=False, fontsize=7.5)
    ax.set_title('BASE frozen setting, phase elements (peak load, no DER)', fontsize=8.5)
    save(fig, 'F24_base_tcc.png')


def fig_timeline():
    fig, axs = plt.subplots(2, 1, figsize=(10, 3.4), sharex=True)
    for ax, (tf, lab) in zip(axs, ((3.2, 'Fault after the communication delay window'), (1.2, 'Fault within the communication delay window'))):
        ax.plot([0, 6], [0, 0], color=INK, lw=1)
        ax.axvspan(0.5, 2.6, color=MUTE); ax.text(1.55, 0.55, 'Adaptation in progress\nt_c to t_a', ha='center', fontsize=7.5)
        for t, s, c in ((0, 't = 0', INK), (0.5, 't_c event', ACC), (2.6, 't_a new group', ACC), (tf, 't_f fault', ACC2), (tf + 3, 'T end', INK)):
            ax.plot(t, 0, 'o', color=c, ms=6); ax.text(t, -0.35, s, ha='center', va='top', fontsize=7.5, color=c)
        ax.set_ylim(-1, 1.2); ax.set_yticks([]); ax.set_title(lab, fontsize=8.5, loc='left')
        for s in ('left', 'right', 'top'): ax.spines[s].set_visible(False)
    axs[1].set_xlabel('time (s), illustrative; delta = t_f - t_c in {0.05, 0.2, 0.5, 1, 2, 5, 10, 20} s')
    fig.tight_layout(); save(fig, 'F25_event_timeline.png')


def fig_datafault():
    fig, ax = plt.subplots(figsize=(10, 2.6))
    rows = [('Nominal', [0.2, 1.2, 2.2, 3.2], []), ('D1 latency x3', [0.6, 1.6, 2.6, 3.6], []),
            ('D2 / D3 loss 10 / 30 %', [0.2, 2.2, 3.2], [1.2]), ('D4 noise', [0.2, 1.2, 2.2, 3.2], [])]
    for k, (n, ok, lost) in enumerate(rows):
        y = -k
        ax.plot([0, 4], [y, y], color=GRID, lw=0.8); ax.text(-0.1, y, n, ha='right', va='center', fontsize=8)
        for t in ok: ax.plot(t, y, marker='>', color=ACC, ms=7)
        for t in lost: ax.plot(t, y, marker='x', color=WARN, ms=8)
        if n.startswith('D4'):
            tt = np.linspace(0, 4, 300); ax.plot(tt, y + 0.15 * np.sin(2 * np.pi * 2 * tt) + 0.05 * np.random.default_rng(1).standard_normal(300), color=ACC2, lw=0.7)
    ax.set_xlim(-1.8, 4.2); ax.set_ylim(-3.6, 0.6); ax.set_yticks([]); ax.set_xlabel('message time (s, illustrative)')
    for s in ('left', 'right', 'top'): ax.spines[s].set_visible(False)
    save(fig, 'F26_data_loss_bad_data.png')


def fig_ood():
    fig, ax = plt.subplots(figsize=(8, 3.2))
    ax.add_patch(Rectangle((20, 40), 100, 60, fc=MUTE, ec=ACC)); ax.text(70, 70, 'Design domain\nplacements 806, 828, 840, 848, B03', ha='center', fontsize=8, color=ACC)
    ax.scatter([150] * 3, [40, 70, 100], marker='D', color=ACC2, s=30, label='Penetration 150 %')
    ax.scatter([60, 120], [100, 100], marker='s', color=WARN, s=30, label='Placement 824 or 890')
    ax.set_xlim(0, 170); ax.set_ylim(30, 110); ax.set_xlabel('Penetration (%)'); ax.set_ylabel('Load (%)')
    ax.legend(frameon=False, fontsize=7.5, loc='upper left'); ax.grid(True, lw=0.3, color='#ddd')
    save(fig, 'F27_out_of_domain.png')


def fig_runs():
    g = ['C1a', 'C1b', 'C1c', 'C1d', 'C2', 'C3a', 'C3b', 'C3c', 'C4']; r = [4800, 630, 96, 960, 720, 576, 192, 576, 480]
    fig, ax = plt.subplots(figsize=(8, 2.8)); bars = ax.bar(g, r, color=[GRID, GRID, INK, GRID, ACC, ACC, ACC, ACC, ACC2])
    for b_, v in zip(bars, r): ax.text(b_.get_x() + b_.get_width() / 2, v + 60, f'{v:,}', ha='center', fontsize=7.5)
    ax.set_ylabel('Runs'); ax.set_title('Campaign runs per group (total 9,030)', fontsize=8.5); ax.grid(True, axis='y', lw=0.3, color='#ddd')
    save(fig, 'F28_campaign_runs.png')


def fig_pipeline():
    fig, ax = canvas(11, 2.4)
    names = ['Run record\nSOE, trips, waves', 'Behavior\nreference', 'Fault\nidentifier', 'Spreadsheet\nrecap', 'Scoring\nDP-2', 'Figures and\nsummary']
    bx = []
    for k, n in enumerate(names):
        bx.append(box(ax, 2 + k * 18, 6, 15, 11, n, bold=(k == 2)))
    for p_, q_ in zip(bx[:-1], bx[1:]): arrow(ax, R(p_), L(q_))
    save(fig, 'F29_postprocessing_pipeline.png')


def fig_identifier():
    fig, ax = canvas(11, 4.4)
    items = [('NT', 'Relay outside the path trips on 51 that\npicked up before t_on (load or backfeed)'),
             ('F-1A', 'Primary never picks up (blinding)'),
             ('F-1B', 'Primary picks up, nothing clears the fault'),
             ('F-1C', 'Primary trips later than max(2 t_ref, t_ref + 0.2 s)'),
             ('F-2', 'Relay outside the path trips, its zone stays energised'),
             ('F-3', 'Upstream relay trips before primary, or margin < CTI'),
             ('F-4', 'Directional element operates for a reverse fault'),
             ('F-6', 'Fault still fed by DER 0.1 s after the path breaker opens')]
    for k, (c, d) in enumerate(items):
        y = 38 - k * 5
        box(ax, 2, y, 10, 4, c, fc=MUTE if c != 'F-4' else '#fff3e0', bold=True, fs=8)
        ax.text(14, y + 2, d, va='center', fontsize=8)
    ax.text(70, 30, 'Evaluated in this order per run\nF-2D (downstream of primary) is information only\nF-6 reported, not counted in G-1', fontsize=8, color='#555', va='center')
    save(fig, 'F30_fault_identifier_codes.png')


def fig_behavior():
    fig, ax = plt.subplots(figsize=(11, 4.2))
    path = []
    b = '848'
    while b in PARENT:
        path.append((PARENT[b], b)); b = PARENT[b]
    sld(ax, path=path)
    x, y = xy('848'); ax.plot([x], [y], marker=(3, 0, 180), ms=11, color=ACC2)
    ax.text(x, y + 40, 'Fault at 848', ha='center', fontsize=8, color=ACC2)
    ax.text(150, -560, 'Fault path 848 to 800: primary A3, backup A2, then A1. L1 and B1 must not trip.', fontsize=8.5)
    save(fig, 'F31_behavior_reference_path.png')


def fig_platform():
    fig, ax = canvas(11, 3.0)
    a = box(ax, 2, 10, 20, 12, 'Simscape Electrical\nSpecialized Power Systems\ndiscrete EMT, Ts 50 us')
    b = box(ax, 28, 10, 18, 12, 'Instrument\ntransformers\nCT, VT saturable')
    c = box(ax, 52, 10, 16, 12, 'Merging units\nSV 80 spc')
    d = box(ax, 74, 10, 16, 12, 'IED DUT\n67P, 51N\nsetting groups')
    e = box(ax, 96, 10, 12, 12, 'Comm\nTier III')
    for p_, q_ in ((a, b), (b, c), (c, d), (d, e)): arrow(ax, R(p_), L(q_))
    ax.annotate('', (12, 10), (102, 10), arrowprops=dict(arrowstyle='-|>', lw=0.9, color=ACC2, connectionstyle='bar,fraction=-0.12'))
    ax.text(57, 1.5, 'Trip and control back to the plant (Unit Delay, one step)', ha='center', fontsize=7.5, color=ACC2)
    save(fig, 'F07_simulation_platform.png')


if __name__ == '__main__':
    for f in [fig_sld, fig_zones, fig_feederB, fig_source, fig_line, fig_regcap, fig_platform, fig_ied_chain, fig_ct, fig_docr, fig_cb,
              fig_comm, fig_gfm, fig_gfl, fig_sg, fig_dertx, fig_latin, fig_faults, fig_faultloc, fig_load, fig_outer, fig_lut,
              fig_ds, fig_base_tcc, fig_timeline, fig_datafault, fig_ood, fig_runs, fig_pipeline, fig_identifier, fig_behavior]:
        f()
