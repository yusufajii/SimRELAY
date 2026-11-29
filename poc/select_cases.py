#!/usr/bin/env python3
"""
PoC (proof of concept): pilot cases chosen from the PoU campaign (SimRELAY 1, 5,247 MATLAB cases).

    python poc/select_cases.py          writes poc/cases.json and poc/cases.csv

The adaptive algorithms of DP-2 retune the overcurrent relays (Ip and TMS), so only OCR cases are
used (campaigns H1, H2 and I with OCR). Strata and quotas:
    F-1 blinding or late clearing ............ 25
    F-2 sympathetic trip ..................... 35
    F-3 miscoordination ...................... 20
    NT  nuisance trip ........................ 20
    F-6 sustained DER backfeed only .......... 10   (outside what relay settings can fix; shows the limit)
    OK  correct operation with DER ........... 25   (must stay correct: security and dependability)
    A0  anchors without DER .................. 15   (must stay correct)
Inside a stratum the cases are grouped in cells (misoperating relay, DER site, technology, fault type,
fault bus) and picked round robin over the cells, largest cell first: the first round takes the most
severe case of each cell (highest penetration, peak load, Rf 0), the next round its median case, and
so on. The choice is deterministic: the same input gives the same list.
"""
import collections, csv, json, os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "campaigns", "PoU-TA-Proteksi-Adaptif", "results.jsonl")
OUT = os.path.join(ROOT, "poc")
CODES = ["F-1", "F-2", "F-3", "F-4", "F-5", "F-6", "NT"]
QUOTA = [("F-1", 25), ("F-2", 35), ("F-3", 20), ("NT", 20), ("F-6", 10), ("OK", 25), ("A0", 15)]
LOAD_RANK = {"puncak_malam": 0, "menengah": 1, "min_siang": 2}


def codes(r):
    return [c for c in CODES if r["counts"].get(c, 0)]


def stratum(r):
    if r["pen"] == 0:
        return "A0" if not codes(r) else None
    c = codes(r)
    if not c:
        return "OK"
    for k in ("F-1", "F-2", "F-3", "NT"):              # a case with several codes counts for the first
        if k in c:
            return k
    return "F-6" if c == ["F-6"] else None


def cell(r):
    ied = next((x.get("ied") for x in r.get("findings") or [] if x.get("code") != "F-6"), None)
    return (ied or "-", r["site"], r["tech"])


def severity(r):                                    # most severe first
    return (-r["pen"], LOAD_RANK.get(r["load"], 3), r["rf"], r["run_id"])


PEN_ORDER = [120, 60, 100, 40, 80, 20, 90, 0]


def spread(L):
    """Order the cases of one cell so that consecutive picks change penetration, fault type and bus."""
    by_pen = collections.defaultdict(list)
    for r in sorted(L, key=severity):
        by_pen[r["pen"]].append(r)
    for p in by_pen:                                # inside one penetration: alternate fault type and bus
        g, out, seen = by_pen[p], [], set()
        while g:
            k = next((i for i, r in enumerate(g) if (r["ftype"], r["bus"]) not in seen), 0)
            r = g.pop(k); out.append(r); seen.add((r["ftype"], r["bus"]))
            if len(seen) >= len({(x["ftype"], x["bus"]) for x in out + g}): seen = set()
        by_pen[p] = out
    pens = [p for p in PEN_ORDER if p in by_pen] + sorted(p for p in by_pen if p not in PEN_ORDER)
    out = []
    while any(by_pen[p] for p in pens):
        for p in pens:
            if by_pen[p]:
                out.append(by_pen[p].pop(0))
    return out


def pick(cases, n):
    cells = collections.defaultdict(list)
    for r in cases:
        cells[cell(r)].append(r)
    order = sorted(cells, key=lambda k: (-len(cells[k]), k))
    for k in order:
        cells[k] = spread(cells[k])
    chosen = []
    while len(chosen) < n and any(cells[k] for k in order):
        for k in order:                             # round robin over the cells, largest first
            if len(chosen) < n and cells[k]:
                chosen.append(cells[k].pop(0))
    return chosen


def main():
    rows = [json.loads(l) for l in open(SRC, encoding="utf-8")]
    ocr = [r for r in rows if r["cls"] == "OCR"]
    by = collections.defaultdict(list)
    for r in ocr:
        s = stratum(r)
        if s:
            by[s].append(r)
    sel = []
    for s, n in QUOTA:
        for r in pick(by[s], n):
            sel.append({"poc_id": f"PoC-{len(sel) + 1:03d}", "stratum": s, "pou_run": r["run_id"], "pou_key": r["key"],
                        "campaign": r["campaign"], "fleet": r["fleet"], "tech": r["tech"], "site": r["site"],
                        "pen": r["pen"], "load": r["load"], "load_pct": r["load_pct"], "rf": r["rf"],
                        "bus": r["bus"], "ftype": r["ftype"], "cls": r["cls"],
                        "baseline_codes": codes(r), "baseline_findings": [(x.get("code"), x.get("ied")) for x in r.get("findings") or []],
                        "primary": r.get("primary"), "backup": r.get("backup"),
                        "baseline_dependability": r.get("dependability"), "baseline_security": r.get("security")})
    json.dump({"source": os.path.relpath(SRC, ROOT), "n": len(sel), "quota": dict(QUOTA), "cases": sel},
              open(os.path.join(OUT, "cases.json"), "w", encoding="utf-8"), indent=1)
    with open(os.path.join(OUT, "cases.csv"), "w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        cols = ["poc_id", "stratum", "pou_run", "campaign", "fleet", "pen", "load_pct", "rf", "bus", "ftype", "baseline_codes", "primary", "backup"]
        w.writerow(cols)
        for c in sel:
            w.writerow([" ".join(c[k]) if isinstance(c[k], list) else c[k] for k in cols])
    # summary
    print(f"{len(sel)} PoC cases from {len(ocr)} OCR cases of the PoU campaign")
    for s, n in QUOTA:
        part = [c for c in sel if c["stratum"] == s]
        print(f"  {s:4s} {len(part):3d} / pool {len(by[s]):4d}")
    for key in ("site", "tech", "pen", "ftype", "bus", "load_pct", "rf", "campaign"):
        print(f"  {key:9s}", dict(sorted(collections.Counter(str(c[key]) for c in sel).items())))
    ied = collections.Counter(i for c in sel for code, i in c["baseline_findings"] if code != "F-6")
    print("  misoperating relays", dict(ied))


if __name__ == "__main__":
    main()
