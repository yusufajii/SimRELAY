// IEEE 34 bus drawing for the thesis poster (20 kV, bold style). Run poster/recv.py, open a stored
// run in SimRELAY 2, load this file in the page and call:  await sldPoster("ieee34_sld_poster_tegas")
// Symbols come from the application diagram; labels, legend and colours are set here.
// Coordinates: 1 unit = 1/4 px of the 8656 x 3146 PNG, the same frame as the previous poster image.
window.sldPoster = async (name, opt = {}) => {
  const NS = "http://www.w3.org/2000/svg", a = window.app, s = a.sld;
  const FONT = opt.font || "'Courier New',Courier,monospace", SCALE = opt.scale || 4;
  const INK = "#0a0d12", SUB = "#2b323b", RED = "#d01212", GREEN = "#0b7a34", PURPLE = "#6a1fc2", ORANGE = "#e06a00", CB = "#3b424c";
  const OX = -22, OY = -70;                       // drawing frame -> diagram units
  const el = (t, at, p) => { const e = document.createElementNS(NS, t); for (const k in at) e.setAttribute(k, at[k]); p && p.appendChild(e); return e; };
  a.pause();
  window._r0 = window._r0 || a.run;
  const r0 = window._r0, nt = r0.t.length, full = v => Array(nt).fill(v);
  const mk = (id, bus, type) => Object.assign({}, r0.der[0], { id, bus, type, kva: 2123, on: full(true), P: full(100), Q: full(0), I: full([1, 1, 1]) });
  const R = Object.assign({}, r0, {
    der: [mk("DER-806", "806", "SG"), mk("DER-828", "828", "IBR-GFL"), mk("DER-840", "840", "SG"), mk("DER-848", "848", "IBR-GFL"), mk("DER-B03", "B03", "SG"), mk("GFM-824", "824", "IBR-GFM")],
    faults: ["812", "822", "830", "834", "848", "B04"].map(n => Object.assign({}, r0.faults[0], { id: "F" + n, node: n, bus: n })) });
  // compact horizontal positions
  const X = {}, set = (x, ...ids) => ids.forEach(i => X[i] = x);
  let x = 130; set(x, "800"); const go = (d, ...ids) => set(x += d, ...ids);
  go(96, "802"); go(62, "806"); go(62, "808", "810"); go(62, "812"); go(61, "814"); go(160, "850"); go(75, "816", "818", "820");
  go(98, "824", "826", "822"); go(29, "828"); go(130, "830"); go(127, "854", "856"); go(62, "852"); go(159, "832", "888", "890");
  go(62, "858", "864"); go(149, "834", "842", "844"); go(72, "860", "846"); go(62, "836", "862", "838", "848"); go(62, "840");
  x = 130; go(160, "B01"); go(99, "B02"); go(100, "B03", "B05"); go(100, "B04");
  const L0 = a.layout, L1 = {}; for (const k in L0) L1[k] = { x: X[k] ?? L0[k].x, y: L0[k].y };
  const lay0 = { ...s.layers };
  try {
    a.layout = L1;
    for (const l of ["in", "out", "flow", "comm"]) s.layers[l] = false;
    a.setRun(R); a.pause(); s._applyLayers(); a.seek(0.2); a.pause();
  } finally { a.layout = L0; }
  for (const ge of s.godEls) { ge.g.setAttribute("opacity", 1); ge.tail.remove(); }
  for (const t of Object.values(s.T)) t.remove();      // application labels are replaced below
  // infinite bus instead of the generator circle
  const src = [...s.G.top.querySelectorAll("g.sym")].find(g => g.getAttribute("transform") === "translate(30,410)");
  src.innerHTML = ""; el("rect", { x: -14, y: -14, width: 28, height: 28, fill: "#fff", "stroke-width": 1.8 }, src);
  el("path", { d: "M-14,-4 L-4,-14 M-14,5 L5,-14 M-14,14 L14,-14 M-5,14 L14,-5 M4,14 L14,4", fill: "none", "stroke-width": 1.3 }, src);
  const red = "data-c";
  for (const e of Object.values(s.iedEls)) { e.box.setAttribute(red, "relay"); e.cb.setAttribute(red, "cb"); }
  s.subCB.setAttribute(red, "cb");
  // bus nodes and busbars in plain ink: the stored run colours them by voltage, which means nothing here
  for (const e of Object.values(s.busEls)) { e.c.setAttribute(red, "bus"); e.c.setAttribute("r", +e.c.getAttribute("r") + 1); }
  for (const e of Object.values(s.barEls)) e.setAttribute(red, "bar");
  for (const ge of s.godEls) { const p = ge.g.querySelector("path"); p.setAttribute(red, "bolt"); p.setAttribute("transform", "translate(0,-3) scale(1.35)"); }

  // export clone with computed styles, thicker strokes and full-strength colours
  const W = 2164, H = 786.5, vb = { x: OX, y: OY + 79, w: W, h: H };
  const svg = document.querySelector("#sld"), cl = svg.cloneNode(true);
  const A = svg.querySelectorAll("*"), B = cl.querySelectorAll("*");
  const props = ["fill", "stroke", "stroke-dasharray", "font-size", "opacity", "display", "stroke-linejoin", "stroke-linecap", "visibility"];
  A.forEach((e, i) => {
    const cs = getComputedStyle(e), d = B[i]; let st = "";
    for (const p of props) st += `${p}:${p === "opacity" && e.closest("[data-layer=god]") ? 1 : cs.getPropertyValue(p)};`;
    const k = e.getAttribute(red), sw = parseFloat(cs.strokeWidth) || 0;
    const wire = e.closest(".wires") || e.classList.contains("trip");
    let w = sw >= 5 ? sw * 1.25 : sw >= 2.6 ? 4 : wire ? 1.9 : sw * 1.5;
    if (k === "relay") { st += `stroke:${ORANGE};fill:#fff;`; w = 3.2; }
    if (k === "cb") { st += `fill:${CB};stroke:${INK};`; w = 2.6; }
    if (k === "bus") { st += `fill:${INK};stroke:none;`; w = 0; }
    if (k === "bar") st += `stroke:${INK};`;
    if (k === "bolt") { st += `fill:${RED};stroke:${RED};stroke-linejoin:miter;`; w = 0.5; }
    if (wire) st += `stroke:${SUB};stroke-dasharray:4 2.5;`;
    if (e.classList.contains("trip-head")) st += `fill:${SUB};`;
    if (e.classList.contains("fault-ring")) { st += `stroke:${RED};stroke-dasharray:none;`; w = 3; }
    if (e.tagName === "text") st += `font-family:${FONT};font-weight:700;stroke:none;font-size:17px;fill:${INK};`;
    d.setAttribute("style", st + `stroke-width:${w};`); d.removeAttribute("class");
  });
  const dark = { "rgb(30, 41, 59)": INK, "rgb(217, 119, 6)": INK, "rgb(220, 38, 38)": RED, "rgb(138, 151, 168)": SUB };
  cl.removeAttribute("style"); cl.removeAttribute("class");
  cl.setAttribute("viewBox", `${vb.x} ${vb.y} ${vb.w} ${vb.h}`); cl.setAttribute("width", W * SCALE); cl.setAttribute("height", H * SCALE); cl.setAttribute("xmlns", NS);

  // candidate rings behind the drawing
  const rings = document.createElementNS(NS, "g"); cl.insertBefore(rings, cl.firstChild);
  const ring = (p, cx, cy, r, c, w = 2.8) => el("circle", { cx, cy, r, fill: "none", stroke: c, "stroke-width": w, "stroke-dasharray": "7 4" }, p);
  for (const b of ["806", "828", "840", "848", "B03"]) ring(rings, s.bus[b].x, s.bus[b].y, 28, GREEN);
  ring(rings, s.bus["824"].x, s.bus["824"].y, 28, PURPLE);
  for (const b of ["812", "822", "830", "834", "848", "B04"]) ring(rings, s.bus[b].x, s.bus[b].y, 20, RED, 2.2);

  // labels: [text, x, y, anchor, colour, size] in the frame of the previous image (baseline y)
  const g = el("g", { "font-family": FONT, "font-weight": 700, "paint-order": "stroke", stroke: "#fff", "stroke-width": 2.6, "stroke-linejoin": "round" }, cl);
  const T = (t, px, py, an = "start", c = INK, fs = 23) => { const e = el("text", { x: px + OX, y: py + OY, "text-anchor": an, fill: c, "font-size": fs }, g); e.textContent = t; };
  for (const l of window.SLD_LABELS(INK, SUB, RED)) T(...l);
  // legend
  const lg = el("g", {}, cl), row = (items, y) => {
    const fs = 28, cw = opt.charW || 0.6, w = items.map(i => 46 + i[1].length * fs * cw), gap = 60;
    let q = (W - w.reduce((m, v) => m + v, 0) - gap * (items.length - 1)) / 2 + OX;
    items.forEach(([k, t], i) => {
      const cx = q + 17, cy = y;
      if (k === "inf") { el("rect", { x: cx - 14, y: cy - 14, width: 28, height: 28, fill: "#fff", stroke: INK, "stroke-width": 2.7 }, lg); el("path", { transform: `translate(${cx},${cy})`, d: "M-14,-4 L-4,-14 M-14,5 L5,-14 M-14,14 L14,-14 M-5,14 L14,-5 M4,14 L14,4", stroke: INK, "stroke-width": 2 }, lg); }
      else if (k === "relay") el("rect", { x: cx - 16, y: cy - 13, width: 32, height: 26, fill: "#fff", stroke: ORANGE, "stroke-width": 4 }, lg);
      else if (k === "cb") el("rect", { x: cx - 16, y: cy - 13, width: 32, height: 26, fill: CB, stroke: INK, "stroke-width": 3 }, lg);
      else ring(lg, cx, cy, 17, k, 3.6);
      const e = el("text", { x: q + 46, y: cy + 9, "font-size": fs, "font-weight": 700, "font-family": FONT, fill: INK, "paint-order": "stroke", stroke: "#fff", "stroke-width": 4 }, lg); e.textContent = t;
      q += w[i] + gap;
    });
  };
  row([["inf", "infinite bus"], [GREEN, "candidate DER site"], [PURPLE, "GFM site (islanded set)"]], vb.y + 700);
  row([[RED, "candidate fault location"], ["relay", "relay (IED)"], ["cb", "breaker or recloser"]], vb.y + 752);

  let txt = new XMLSerializer().serializeToString(cl);
  for (const [k, v] of Object.entries(dark)) txt = txt.split(k).join(v);
  Object.assign(s.layers, lay0);
  const post = (f, body) => fetch("http://127.0.0.1:8099/" + f, { method: "POST", body });
  await post(name + ".svg", txt);
  const img = new Image(), url = URL.createObjectURL(new Blob([txt], { type: "image/svg+xml" }));
  await new Promise((ok, no) => { img.onload = ok; img.onerror = no; img.src = url; });
  const c = document.createElement("canvas"); c.width = Math.round(W * SCALE); c.height = Math.round(H * SCALE);
  const cx = c.getContext("2d"); cx.drawImage(img, 0, 0, c.width, c.height);       // transparent background
  await post(name + ".png", c.toDataURL("image/png"));
  return [c.width, c.height];
};

window.SLD_LABELS = (K, S, R) => {
  const E = "end", M = "middle", o = [];
  const n = (...a) => o.push(a), sub = (t, x, y, an) => o.push([t, x, y, an || "start", S, 19.5]), f = (id, t, x, y) => { o.push([id, x, y, "start", R, 21]); if (t) o.push([t, x, y + 22, "start", R, 21]); };
  o.push(["Feeder A: IEEE 34-node test feeder, 20 kV, 50 Hz", 208, 125, "start", K, 24]);
  o.push(["Feeder B: equivalent adjacent feeder,", 986, 594, "start", K, 24], ["20 kV, 50 Hz", 986, 621, "start", K, 24]);
  n("800", 153, 329, M); n("802", 259, 361); n("806", 321, 361); n("808", 382, 403); n("812", 456, 361); n("814", 506, 361); n("850", 666, 396, "start");
  n("816", 742, 361); n("824", 908, 361); n("828", 1080, 361); n("830", 1294, 361); n("854", 1410, 361); n("852", 1470, 361); n("832", 1631, 361); n("858", 1673, 393, E);
  n("834", 1853, 361); n("860", 1914, 361); n("836", 1976, 361); n("840", 2038, 361);
  n("810 (B)", 385, 456); n("826 (B)", 867, 456); n("856 (B)", 1385, 456, E); n("888", 1633, 456); n("890", 1633, 551); n("862", 1976, 450); n("838 (B)", 1977, 551);
  n("818 (A)", 717, 261, E); n("820 (A)", 717, 172, E); n("822 (A)", 851, 172); n("864 (A)", 1668, 261, E); n("842", 1843, 261); n("844", 1843, 172); n("846", 1892, 207, E); n("848", 1942, 172, E);
  n("B01", 324, 575); n("B02", 424, 575); n("B03", 595, 575); n("B04", 776, 575); n("B05", 550, 486);
  for (const [t, x, y, an] of [["A1", 221, 292, M], ["A2", 1230, 292, M], ["A3", 1769, 292, M], ["B1", 221, 506, M], ["L1", 652, 321, E]]) n(t, x, y, an, K, 23);
  for (const [t, x, y, an] of [["CB-A", 206, 409, M], ["CB-B", 206, 623, M], ["REC-L1", 745, 327, "start"], ["REC-A2", 1213, 409, M], ["REC-A3", 1753, 409, M], ["C844", 1773, 187, E], ["C848", 2021, 187, "start"]]) n(t, x, y, an, K, 20);
  n("REG1", 587, 342, M); n("REG2", 1551, 342, M); n("XFM1", 1597, 402, E); sub("500 kVA", 1597, 424, E); sub("20/4.16 kV", 1597, 446, E);
  n("CB-GI", 80, 458, M); ["150 kV", "30 MVA", "150/20 kV", "NGR 40 Ω"].forEach((t, i) => sub(t, 33, 515 + i * 25)); n("GI", 33, 632);
  const d = (t, r, x, y, an) => { n(t, x, y, an); sub(r, x, y + 20, an); };
  d("DER-806", "SG or GFL", 333, 295); d("GFM-824", "GFM, islanded set", 877, 265); d("DER-828", "SG or GFL", 1049, 468); d("DER-B03", "SG or GFL", 561, 683);
  d("DER-840", "SG or GFL", 2049, 293); d("DER-848", "SG or GFL", 1941, 105, E);
  f("F812:", "SLG, 3PH", 450, 400); f("F822: SLG", "", 845, 212); f("F830:", "SLG, 3PH", 1287, 400); f("F834:", "SLG, 3PH", 1847, 303); f("F848:", "SLG, 3PH", 1981, 217); f("FB04: SLG, 3PH", "", 769, 616);
  return o;
};
