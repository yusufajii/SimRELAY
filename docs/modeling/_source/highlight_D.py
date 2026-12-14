import json, os, pymupdf, shutil
REF = r'C:/Users/Sir Ucup/Downloads/Tugas Akhir/Modeling/References'
for e in json.load(open(f'{REF}/manifest_D.json', encoding='utf8')):
    f = f"{REF}/{e['file']}"; d = pymupdf.open(f)
    if any(a.type[0] == 8 for p in d for a in (p.annots() or [])):
        print(e['file'], 'already'); d.close(); continue
    ok = 0; miss = []
    for h in e.get('highlights', []):
        pg = d[h['page'] - 1]; q = pg.search_for(h['text'], quads=True)
        if q:
            a = pg.add_highlight_annot(q); a.set_colors(stroke=(1, 1, 0)); a.update(); ok += 1
        else: miss.append(h)
    for r in e.get('rects', []):
        pg = d[r['page'] - 1]; a = pg.add_highlight_annot(pymupdf.Rect(*r['rect']) * pg.derotation_matrix); a.set_colors(stroke=(1, 1, 0)); a.update(); ok += 1
    tmp = f + '.tmp'; d.save(tmp, garbage=0, deflate=True); d.close(); shutil.move(tmp, f)
    print(e['file'], ok, 'of', len(e.get('highlights', [])) + len(e.get('rects', [])), 'missing', [m['text'][:30] for m in miss])
