import json, os, pymupdf, shutil
REF = r'C:/Users/Sir Ucup/Downloads/Tugas Akhir/Modeling/References'
tot = ok = 0; rows = []
for m in 'ABC':
    for e in json.load(open(f'{REF}/manifest_{m}.json', encoding='utf8')):
        f = f"{REF}/{e['file']}"
        if not f.lower().endswith('.pdf') or not os.path.exists(f) or not e.get('highlights'):
            continue
        d = pymupdf.open(f); n = 0
        existing = sum(1 for p in d for a in (p.annots() or []) if a.type[0] == 8)
        if existing:
            rows.append((e['file'], 'already highlighted', existing)); d.close(); continue
        for h in e['highlights']:
            tot += 1
            pg = d[h['page'] - 1]
            q = pg.search_for(h['text'], quads=True)
            if q:
                a = pg.add_highlight_annot(q); a.set_colors(stroke=(1, 1, 0)); a.update(); n += 1; ok += 1
        tmp = f + '.tmp'
        d.save(tmp, garbage=0, deflate=True); d.close(); shutil.move(tmp, f)
        rows.append((e['file'], n, len(e['highlights'])))
for r in rows: print(r)
print('highlights', ok, 'of', tot)
