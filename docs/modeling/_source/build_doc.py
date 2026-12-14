"""Build the modeling document v1.3 (python-docx)."""
import json, os, re, sys
from docx import Document
from docx.shared import Pt, Cm, Inches, RGBColor
from docx.enum.text import WD_ALIGN_PARAGRAPH, WD_BREAK
from docx.enum.table import WD_TABLE_ALIGNMENT
from docx.enum.section import WD_SECTION
from docx.oxml.ns import qn
from docx.oxml import OxmlElement
from docx.opc.constants import RELATIONSHIP_TYPE as RT

sys.path.insert(0, os.path.dirname(__file__))
from content import SECTIONS, PH

BASE = r'C:/Users/Sir Ucup/Downloads/Tugas Akhir/Modeling'
FIG = BASE + '/Figures'
OUT = BASE + '/System Architecture and Modeling Adaptive Protection for System with DER v1.3.docx'
REF = BASE + '/References'
ACC = RGBColor(0x1A, 0x5F, 0xB4)
GREY = RGBColor(0x5F, 0x63, 0x68)

# ------------------------------------------------------------------ references metadata
META = {}
for m in ('A', 'B', 'C', 'D'):
    p = f'{REF}/manifest_{m}.json'
    if os.path.exists(p):
        for e in json.load(open(p, encoding='utf8')):
            META.setdefault(e['file'], e)
META.setdefault('07_Project/Numerical_Study_Protection_Failure_IEEE34.pdf',
                {'title': 'Numerical Study of Conventional Protection Failure on the IEEE 34 Node Test Feeder with DER (project paper)', 'authors_or_org': 'Project team', 'year': '2026'})
META.setdefault('07_Project/DP2_Kelompok_15_revisi3.1.pdf',
                {'title': 'DP-2 Design Document, revision 3.1 (selection criteria and alternatives)', 'authors_or_org': 'Kelompok 15', 'year': '2026'})
META.setdefault('07_Project/FKPTA1_DP-1_18023047_Yusuf Aji Nugraha.pdf',
                {'title': 'DP-1 Design Document', 'authors_or_org': 'Project team', 'year': '2026'})
REFNUM = {}


def refno(f):
    if f not in REFNUM:
        REFNUM[f] = len(REFNUM) + 1
    return REFNUM[f]


# ------------------------------------------------------------------ docx helpers
def shade(cell, hexcolor):
    tcPr = cell._tc.get_or_add_tcPr()
    sh = OxmlElement('w:shd'); sh.set(qn('w:val'), 'clear'); sh.set(qn('w:color'), 'auto'); sh.set(qn('w:fill'), hexcolor)
    tcPr.append(sh)


def para_shade(p, hexcolor):
    pPr = p._p.get_or_add_pPr()
    sh = OxmlElement('w:shd'); sh.set(qn('w:val'), 'clear'); sh.set(qn('w:color'), 'auto'); sh.set(qn('w:fill'), hexcolor)
    pPr.append(sh)


def add_hyperlink(p, text, url, color='1A5FB4'):
    rid = p.part.relate_to(url, RT.HYPERLINK, is_external=True)
    h = OxmlElement('w:hyperlink'); h.set(qn('r:id'), rid)
    r = OxmlElement('w:r'); rpr = OxmlElement('w:rPr')
    c = OxmlElement('w:color'); c.set(qn('w:val'), color); rpr.append(c)
    u = OxmlElement('w:u'); u.set(qn('w:val'), 'single'); rpr.append(u)
    r.append(rpr); t = OxmlElement('w:t'); t.text = text; t.set(qn('xml:space'), 'preserve'); r.append(t)
    h.append(r); p._p.append(h)


def field(p, instr):
    r = p.add_run()
    b = OxmlElement('w:fldChar'); b.set(qn('w:fldCharType'), 'begin'); r._r.append(b)
    r2 = p.add_run(); it = OxmlElement('w:instrText'); it.set(qn('xml:space'), 'preserve'); it.text = instr; r2._r.append(it)
    r3 = p.add_run(); s = OxmlElement('w:fldChar'); s.set(qn('w:fldCharType'), 'separate'); r3._r.append(s)
    p.add_run('Right-click and choose Update Field to build the table of contents.' if 'TOC' in instr else '1')
    r5 = p.add_run(); e = OxmlElement('w:fldChar'); e.set(qn('w:fldCharType'), 'end'); r5._r.append(e)


def table(doc, rows, widths=None, fs=8.5, header=True):
    nc = max(len(r) for r in rows)
    t = doc.add_table(rows=len(rows), cols=nc)
    t.style = 'Table Grid'; t.alignment = WD_TABLE_ALIGNMENT.CENTER
    for i, r in enumerate(rows):
        for j in range(nc):
            cell = t.cell(i, j); cell.text = ''
            p = cell.paragraphs[0]; p.paragraph_format.space_after = Pt(0); p.paragraph_format.space_before = Pt(0)
            run = p.add_run(str(r[j]) if j < len(r) else ''); run.font.size = Pt(fs)
            if header and i == 0:
                run.bold = True; shade(cell, 'DCE6F2')
    if widths:
        for row in t.rows:
            for j, w in enumerate(widths):
                row.cells[j].width = Cm(w)
    doc.add_paragraph().paragraph_format.space_after = Pt(2)
    return t


FIGNO = {}
WID = {'F05_feeder_B.png': 3.8, 'F06_regulator_capacitor.png': 5.6, 'F02_source_thevenin.png': 5.8, 'F16_der_interface_tx.png': 5.6, 'F11_cb_timing.png': 5.8}


def caption(doc, text, chap):
    FIGNO[chap] = FIGNO.get(chap, 0) + 1
    p = doc.add_paragraph(); p.alignment = WD_ALIGN_PARAGRAPH.CENTER
    r = p.add_run(f'Figure {chap}.{FIGNO[chap]}. '); r.bold = True; r.font.size = Pt(9)
    r = p.add_run(text); r.italic = True; r.font.size = Pt(9)
    p.paragraph_format.space_after = Pt(8)


def picture(doc, path, width, cap, chap):
    p = doc.add_paragraph(); p.alignment = WD_ALIGN_PARAGRAPH.CENTER
    p.paragraph_format.keep_with_next = True
    p.add_run().add_picture(path, width=Inches(width))
    caption(doc, cap, chap)


def block_row(doc, items, chap):
    t = doc.add_table(rows=1, cols=len(items)); t.alignment = WD_TABLE_ALIGNMENT.CENTER
    for j, (png, cap) in enumerate(items):
        c = t.cell(0, j); p = c.paragraphs[0]; p.alignment = WD_ALIGN_PARAGRAPH.CENTER
        p.add_run().add_picture(f'{FIG}/simulink/{png}', width=Inches(1.45))
        q = c.add_paragraph(); q.alignment = WD_ALIGN_PARAGRAPH.CENTER
        r = q.add_run(cap); r.font.size = Pt(8); r.italic = True
    FIGNO[chap] = FIGNO.get(chap, 0) + 1
    p = doc.add_paragraph(); p.alignment = WD_ALIGN_PARAGRAPH.CENTER
    r = p.add_run(f'Figure {chap}.{FIGNO[chap]}. '); r.bold = True; r.font.size = Pt(9)
    r = p.add_run('Built-in Simulink blocks (Specialized Power Systems, R2024b)'); r.italic = True; r.font.size = Pt(9)


def placeholder(doc):
    t = doc.add_table(rows=1, cols=1); t.style = 'Table Grid'; t.alignment = WD_TABLE_ALIGNMENT.CENTER
    c = t.cell(0, 0); c.width = Cm(15); shade(c, 'F5F7FA')
    p = c.paragraphs[0]; p.alignment = WD_ALIGN_PARAGRAPH.CENTER
    p.paragraph_format.space_before = Pt(14); p.paragraph_format.space_after = Pt(14)
    r = p.add_run(PH); r.italic = True; r.font.size = Pt(9); r.font.color.rgb = GREY
    doc.add_paragraph().paragraph_format.space_after = Pt(2)


def label(doc, text):
    p = doc.add_paragraph(); p.paragraph_format.space_before = Pt(6); p.paragraph_format.space_after = Pt(3)
    p.paragraph_format.keep_with_next = True
    r = p.add_run(text); r.bold = True; r.font.color.rgb = ACC; r.font.size = Pt(10)


def body(doc, text):
    p = doc.add_paragraph(text); p.paragraph_format.space_after = Pt(5)
    return p


def code(doc, txt):
    p = doc.add_paragraph(); para_shade(p, 'F3F4F6')
    p.paragraph_format.space_after = Pt(6); p.paragraph_format.left_indent = Cm(0.3)
    lines = txt.split('\n')
    for k, ln in enumerate(lines):
        r = p.add_run(ln); r.font.name = 'Consolas'; r.font.size = Pt(8.5)
        r._r.get_or_add_rPr().get_or_add_rFonts().set(qn('w:eastAsia'), 'Consolas')
        if k < len(lines) - 1:
            r.add_break()


# ------------------------------------------------------------------ equations (LaTeX -> MathML -> OMML)
import latex2mathml.converter as _l2m
from lxml import etree as _et
_XSL = _et.XSLT(_et.parse(r'C:/Program Files/Microsoft Office/root/Office16/MML2OMML.XSL'))


def equation(doc, latex):
    mml = _l2m.convert(latex)
    omml = _XSL(_et.fromstring(mml.encode('utf-8'))).getroot()
    p = doc.add_paragraph(); p.alignment = WD_ALIGN_PARAGRAPH.CENTER
    p.paragraph_format.space_after = Pt(5)
    p._p.append(omml)
    return p


def derivation(doc, items):
    for kind, v in items:
        if kind == 'text': body(doc, v)
        elif kind == 'eq': equation(doc, v)
        elif kind == 'table': table(doc, v)


def refs(doc, files):
    for f in files:
        n = refno(f); m = META.get(f, {})
        p = doc.add_paragraph(); p.paragraph_format.left_indent = Cm(0.6); p.paragraph_format.first_line_indent = Cm(-0.6)
        p.paragraph_format.space_after = Pt(2)
        r = p.add_run(f'[{n}] '); r.font.size = Pt(9)
        who = m.get('authors_or_org', '')
        if who:
            r = p.add_run(f'{who}, '); r.font.size = Pt(9)
        add_hyperlink(p, m.get('title', os.path.basename(f)), 'References/' + f)
        r = p.add_run(f", {m.get('year', '')}." if m.get('year') else '.'); r.font.size = Pt(9)
        for run in p.runs: run.font.size = Pt(9)


def info(doc, status, files):
    t = doc.add_table(rows=2, cols=2); t.style = 'Table Grid'
    for i, (k, v) in enumerate((('Status', status), ('Implementation', files))):
        a, b = t.cell(i, 0), t.cell(i, 1); shade(a, 'EEF3FA')
        a.width = Cm(3.2); b.width = Cm(12.6)
        ra = a.paragraphs[0].add_run(k); ra.bold = True; ra.font.size = Pt(8.5)
        rb = b.paragraphs[0].add_run(v); rb.font.size = Pt(8.5)
    doc.add_paragraph().paragraph_format.space_after = Pt(2)


def clean(s):
    s = re.sub(r'\s*\(Figure [\d.]+\)', '', s)
    s = s.replace('Figure 2.1 shows', 'The figure below shows').replace(' (same as Figure 3.5)', ' (same as in 3.1.5)')
    return s


# ------------------------------------------------------------------ document
doc = Document()
sec = doc.sections[0]
sec.page_height, sec.page_width = Cm(29.7), Cm(21.0)
for side in ('left_margin', 'right_margin', 'top_margin', 'bottom_margin'):
    setattr(sec, side, Cm(2.54))
st = doc.styles['Normal']; st.font.name = 'Calibri'; st.font.size = Pt(10.5)
st.element.rPr.rFonts.set(qn('w:eastAsia'), 'Calibri')
for lvl, size in ((1, 16), (2, 13), (3, 11.5)):
    h = doc.styles[f'Heading {lvl}']; h.font.name = 'Calibri'; h.font.size = Pt(size); h.font.bold = True
    h.font.color.rgb = RGBColor(0x1F, 0x3A, 0x5F)
    h.element.rPr.rFonts.set(qn('w:asciiTheme'), 'minorHAnsi') if False else None
    h.paragraph_format.space_before = Pt(14 if lvl == 1 else 10); h.paragraph_format.space_after = Pt(6)
    h.paragraph_format.keep_with_next = True
# footer page number
fp = sec.footer.paragraphs[0]; fp.alignment = WD_ALIGN_PARAGRAPH.CENTER
r = fp.add_run('Version 1.3   Page '); r.font.size = Pt(8); r.font.color.rgb = GREY
field(fp, 'PAGE')

# title block
p = doc.add_paragraph(); p.alignment = WD_ALIGN_PARAGRAPH.LEFT
r = p.add_run('System Architecture and Modeling Adaptive Protection for Power Distribution System with High DER Penetration')
r.bold = True; r.font.size = Pt(22); r.font.color.rgb = RGBColor(0x1F, 0x3A, 0x5F)
p = doc.add_paragraph(); r = p.add_run('Architecture and Modeling (Part III)   Version 1.3, 14 December 2026'); r.font.size = Pt(11); r.font.color.rgb = GREY

# 0 Document control
doc.add_heading('0 Document Control', level=1)
doc.add_heading('0.1 Version and Changelog', level=2)
table(doc, [['Version', 'Date', 'Changes'],
            ['1.0', '8 December 2026', 'Outline (user)'],
            ['1.1', '9 December 2026', 'Outline revised (Tier III fixed, EMT, CT and VT saturation, 67P and 51N); four-part template filled for every subsection; references collected and highlighted; run time estimate for the campus PC'],
            ['1.2', '9 December 2026', 'Seven licensed or scanned standards added and highlighted (IEC 60255-151, IEC 61869-2, IEEE C37.110, IEEE 1547, SPLN 2, SPLN 26, SPLN 52-3); CT E_ALF corrected to 233, 225 and 216 V; saturation check per IEEE C37.110 for every point; IEC 60255-151 G_T, G_D and Eq. 3 added to the relay; IEEE 1547 category III table completed with the below 0.50 pu assumption; NGR, three-wire and 51N tied to SPLN'],
            ['1.3', '14 December 2026', 'Grid at the 150 kV busbar set to 40 kA per SPLN T3.003-1:2007 (was 25 kA without a source); substation transformer taken from SPLN T3.007-2:2016 (150/22/10 kV, YNyn0+d, 12.5 %, load loss 67 kW giving X/R 56, no-load 18 kW and 0.2 %, tap 5 for 1.05 pu), bus 800 recomputed to 5.88 kA and 302 A; every substation parameter tied to SPLN or published PLN data; full derivation from the boundary data to the Three-Phase Source entries added as equations in 2.1.1; grid X/R tied to Schneider CT158; Z1, I_k3 at bus 800 and the A1 and B1 saturation check recomputed; weaker grids considered and not adopted recorded in 2.1.1; GI Jajar and GI Sei Raya added, other journals kept in References/08_Archive']],
      widths=[1.8, 3.2, 10.8])
doc.add_heading('0.2 How to Read This Document', level=2)
body(doc, 'This document is the central anchor of the modeling work and the handover for anyone who continues it. Chapters 2 '
          'to 4 describe what is modeled, chapter 5 how it is exercised, chapter 6 how results are judged. Every reference '
          'is a link to a local PDF in the References folder next to this file; the passages that justify a modeling choice '
          'are highlighted in yellow in that PDF. Keep the folder structure when moving the document.')
body(doc, 'Status lines distinguish the phasor model that exists today (SimRELAY 2, branch v2/phasor-sil) from the EMT model '
          'that this document specifies.')
doc.add_heading('0.3 Template of Each Subsection', level=2)
table(doc, [['Part', 'Content'],
            ['1. Model visualization', 'Diagram of the model and a screenshot of the Simulink block (built-in block icon and, where useful, its inside). Custom components show a placeholder until the EMT model is built.'],
            ['2. Parameters', 'Complete parameter table with values and their basis.'],
            ['3. Why it is modeled this way', 'Reasoning with links to the highlighted references.'],
            ['4. MATLAB code or built-in model', 'The simplest MATLAB code of the model, or the built-in block and its settings.']],
      widths=[4.5, 11.3])
doc.add_heading('0.4 Contents', level=2)
field(doc.add_paragraph(), 'TOC \\o "1-3" \\h \\z \\u')
doc.add_page_break()

ORIG = [('Project Title', 'Design of Adaptive Protection for Distribution Power System with High Distributed Energy Resources (DER) Integration'),
        ('Project Part', 'Architecture and Modeling (Part III)'),
        ('Due to', 'Final Year Project, Power System Engineering (2026)'),
        ('Country Based on', 'Indonesia (South East Asia)'),
        ('Brief Description', 'In distribution protection there are no sophisticated protection devices, and their number is limited. '
                              'Their design and commissioning therefore rely on three assumptions: current and power flow in one direction; '
                              'the network operates in a fixed radial configuration with a single supply source; fault current magnitude '
                              'and direction remain predictable. With a high penetration of DER these assumptions no longer hold, and '
                              'conventional protection may not operate as intended. This creates the need for adaptive and intelligent '
                              'protection that responds to changing network conditions, which is the subject of this project.'),
        ('Segment Purpose', 'Provide comprehensive context, memory and a central anchor for every party involved during development.')]

chap = '1'
for s in SECTIONS:
    s = {k: (clean(v) if isinstance(v, str) else v) for k, v in s.items()}
    if 'body' in s: s['body'] = [clean(b) for b in s['body']]
    chap = s['id'].split('.')[0]
    if s['level'] == 1 and s['id'] != '1':
        doc.add_page_break()
    doc.add_heading(f"{s['id']} {s['title']}", level=s['level'])
    kind = s.get('kind', 'template')
    if kind == 'summary':
        table(doc, [[a, b] for a, b in ORIG], widths=[3.6, 12.2], header=False)
        continue
    if kind in ('text', 'table', 'bullets'):
        for b in s.get('body', []): body(doc, b)
        for b in s.get('bullets', []):
            doc.add_paragraph(b, style='List Bullet')
        for f, c in s.get('figs', []): picture(doc, f'{FIG}/{f}', 6.2, c, chap)
        if 'params' in s: table(doc, s['params'])
        if 'refs' in s:
            label(doc, 'References'); refs(doc, s['refs'])
        continue
    # four-part template
    info(doc, s['status'], s['files'])
    label(doc, '1. Model visualization')
    for f, c in s.get('figs', []): picture(doc, f'{FIG}/{f}', WID.get(f, 6.2), c, chap)
    if s.get('blocks'): block_row(doc, s['blocks'], chap)
    for f, c in s.get('inside', []): picture(doc, f'{FIG}/simulink/{f}', 5.0, c, chap)
    if s.get('placeholder'): placeholder(doc)
    label(doc, '2. Parameters')
    table(doc, s['params'])
    if s.get('derivation'):
        label(doc, 'Derivation from the boundary data to the block entries'); derivation(doc, s['derivation'])
    label(doc, '3. Why it is modeled this way')
    for w in s['why']: body(doc, w)
    refs(doc, s['refs'])
    if 'code' in s:
        label(doc, '4. Simplest MATLAB code'); code(doc, s['code'])
    else:
        label(doc, '4. Built-in Simulink model'); body(doc, s['builtin'])

# 8 Annex
doc.add_page_break()
doc.add_heading('8 Annex', level=1)
doc.add_heading('8.1 Main Tools', level=2)
table(doc, [['Tool', 'Version and use'],
            ['MATLAB Simulink', 'R2024b Update 10; Simulink, Simscape, Simscape Electrical (Specialized Power Systems), Parallel Computing Toolbox'],
            ['SimRELAY', 'SimRELAY 2, branch v2/phasor-sil (code in sr2/matlab); SimRELAY 1.0 frozen at tag v1.0-phasor; web UI at http://127.0.0.1:8034'],
            ['Claude Code', 'Development assistant; handover notes in docs/handover of the repository'],
            ['Microsoft 365', 'This document, the spreadsheet recap'],
            ['Python', '3.11 for figures, reference processing and the web server'],
            ['Version control', 'Git, GitHub repository of SimRELAY']], widths=[3.6, 12.2])
doc.add_heading('8.2 Reference Index', level=2)
body(doc, 'All references cited above, in order of first citation. Each link opens the local PDF with the highlighted passages.')
for f in list(REFNUM):
    refs(doc, [f])
doc.add_heading('8.3 Licensed Standards to Request', level=2)
body(doc, 'These sources are paywalled and were not downloaded. They strengthen the references above and should be requested '
          'through a library licence.')
LIC = [
    'IEEE Std C37.112-2018, Standard for Inverse-Time Characteristics Equations for Overcurrent Relays',
    'IEEE Std C57.13-2016, Standard Requirements for Instrument Transformers',
    'IEEE Std C57.15, Requirements, Terminology, and Test Code for Step-Voltage Regulators',
    'IEEE Std C37.230-2020, Guide for Protective Relay Applications to Distribution Lines',
    'IEEE Std 2800-2022, Interconnection and Interoperability of Inverter-Based Resources',
    'IEEE Std 242 (Buff Book), Protection and Coordination of Industrial and Commercial Power Systems',
    'IEEE Std 142-2007 (Green Book), Grounding of Industrial and Commercial Power Systems',
    'IEEE Std C37.238-2017, Profile for Use of IEEE 1588 PTP in Power System Applications',
    'IEEE PES TR-81, Protection of Systems with Inverter-Based Resources (PSRC report)',
    'W. H. Kersting, The modeling and application of step voltage regulators, IEEE PSCE 2009',
    'W. H. Kersting and R. K. Green, The application of Carson\'s equation to the steady-state analysis of distribution feeders, IEEE PSCE 2011',
    'D. Dagenhart, The 40-ohm ground-fault phenomenon, IEEE Trans. Industry Applications, 2000',
    'IEC 61869-3:2011, Inductive voltage transformers',
    'IEC 61869-9:2016, Digital interface for instrument transformers',
    'IEC 61850-5:2013, Communication requirements for functions and device models',
    'IEC 61850-8-1:2011+AMD1:2020 and IEC 61850-9-2:2011+AMD1:2020 (GOOSE, MMS, SV, R-GOOSE)',
    'IEC TR 61850-90-4:2020 and IEC TR 61850-90-12:2020, Network and wide area network engineering guidelines',
    'IEC/IEEE 61850-9-3:2016, PTP profile for power utility automation',
    'IEC 62271-100:2021, AC circuit-breakers',
    'IEC 60909-0:2016, Short-circuit currents in three-phase AC systems',
    'SPLN 1:1995, Tegangan-tegangan Standar',
]
for x in LIC:
    doc.add_paragraph(x, style='List Bullet')
doc.add_heading('8.4 Glossary', level=2)
table(doc, [['Term', 'Meaning'],
            ['BASE', 'Frozen conventional setting, computed once at peak load without DER'],
            ['CTI', 'Coordination time interval between consecutive relays'],
            ['DS-1, DS-2', 'Dynamic study schemes: central study at P, local adaptation in the relay'],
            ['DUT', 'Device under test: the relay code, which only sees SV and only sends GOOSE'],
            ['EMT', 'Electromagnetic transient simulation of instantaneous values'],
            ['GFL, GFM, SG', 'Grid-following inverter, grid-forming inverter, synchronous generator'],
            ['GOOSE, R-GOOSE', 'IEC 61850 event messages on the LAN and routable over IP'],
            ['LUT-1, LUT-2', 'Lookup table schemes: setting groups from clustering, bilinear interpolation'],
            ['MMS', 'IEC 61850 client-server service for reports and setting group control'],
            ['MU, SV', 'Merging unit and the Sampled Values it publishes (IEC 61850-9-2 LE)'],
            ['P', 'Central adaptive unit in the control centre'],
            ['t_adapt', 'Time from a condition change to activation of the new group in the last relay'],
            ['Tier III', 'Fixed communication architecture: fibre LAN in the substation, private wireless WAN to field sites']],
      widths=[3.6, 12.2])

# update fields on open (TOC)
s = doc.settings.element
pass
doc.save(OUT)
print('saved', OUT, 'refs', len(REFNUM), 'missing', [f for f in REFNUM if not os.path.exists(f'{REF}/{f}')])
