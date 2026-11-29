// Scenario editor: DoF 1 to DoF 4 and simulation timing
import { TIERS, tierOf } from "./comm.js";
const h = (tag, attrs = {}, ...kids) => {
  const e = document.createElement(tag);
  for (const [k, v] of Object.entries(attrs)) {
    if (k === "on") for (const [ev, fn] of Object.entries(v)) e.addEventListener(ev, fn);
    else if (k === "cls") e.className = v;
    else if (k === "html") e.innerHTML = v;
    else if (v !== undefined && v !== null && v !== false) e.setAttribute(k, v === true ? "" : v);
  }
  for (const c of kids.flat()) if (c !== null && c !== undefined) e.append(c.nodeType ? c : document.createTextNode(c));
  return e;
};
const row = (label, ...ctl) => h("div", { cls: "frow" }, h("label", {}, label), h("div", {}, ...ctl));
const fmt = (v, d = 0) => Number(v).toFixed(d);
const plus = () => h("span", { style: "display:inline-flex", html: '<svg class="ic"><use href="#i-plus"/></svg>' });

function select(opts, val, onchange) {
  const s = h("select", { on: { change: e => onchange(e.target.value) } });
  for (const o of opts) { const [v, l] = Array.isArray(o) ? o : [o, o]; const op = h("option", { value: v }, l); if (String(v) === String(val)) op.selected = true; s.append(op); }
  return s;
}
function num(val, onchange, attrs = {}) {
  return h("input", { type: "number", value: val ?? "", step: attrs.step || "any", min: attrs.min, max: attrs.max, placeholder: attrs.ph,
    on: { change: e => onchange(e.target.value === "" ? null : Number(e.target.value)) } });
}
function slider(val, min, max, step, onchange, show) {
  const out = h("span", { cls: "val" }, show(val));
  const r = h("input", { type: "range", min, max, step, value: val, on: { input: e => { out.textContent = show(Number(e.target.value)); onchange(Number(e.target.value)); } } });
  return h("div", { cls: "inl" }, r, out);
}
function seg(opts, val, onchange) {
  const w = h("div", { cls: "seg" });
  for (const [v, l] of opts) {
    const b = h("button", { cls: String(v) === String(val) ? "on" : "", on: { click: () => { [...w.children].forEach(x => x.classList.remove("on")); b.classList.add("on"); onchange(v); } } }, l);
    w.append(b);
  }
  return w;
}
function check(val, label, onchange) {
  return h("label", { cls: "tg" }, h("input", { type: "checkbox", checked: !!val, on: { change: e => onchange(e.target.checked) } }), label);
}

export class Editor {
  constructor(app) {
    this.app = app;
    this.el = document.getElementById("drawer");
    this.body = document.getElementById("dr-body");
    this.tab = "dof1";
    document.getElementById("dr-close").onclick = () => this.close();
    document.getElementById("dr-run").onclick = () => { this.close(); app.edited = true; app.runScenario(); };
    document.getElementById("dr-reset").onclick = async () => { await app.loadPreset(app.presetId, false); this.app.edited = true; this.render(); };
    document.querySelectorAll("#dr-tabs button").forEach(b => b.onclick = () => {
      document.querySelectorAll("#dr-tabs button").forEach(x => x.classList.remove("on")); b.classList.add("on");
      this.tab = b.dataset.d; this.render();
    });
  }
  // Opening the editor marks the scenario as user-defined. The server still serves it
  // from cache when it is identical to a scenario that has already been simulated.
  open() { this.app.edited = true; this.el.classList.add("open"); this.render(); }
  close() { this.el.classList.remove("open"); }
  get sc() { return this.app.scenario; }

  render() {
    document.getElementById("dr-name").textContent = this.sc.name || "Custom scenario";
    this.body.innerHTML = "";
    this.body.append(this["r_" + this.tab]());
  }

  // DoF 1: distributed energy resources
  r_dof1() {
    const sc = this.sc, init = this.app.init;
    sc.der = sc.der || { units: [] };
    const units = sc.der.units;
    const base = this.app.baseLoadKW;
    const wrap = h("div");
    const tot = units.reduce((s, u) => s + (u.kva || 0), 0);
    wrap.append(h("div", { cls: "fs" },
      h("div", { cls: "fh" }, "Penetration"),
      row("S", h("b", { style: "font-family:var(--mono)" }, `${fmt(tot)} kVA`)),
      row("Penetration", h("b", { style: "font-family:var(--mono)" }, `${fmt(tot / base * 100)} %`)),
      row("Scale", seg([[0, "0"], [0.5, "0.5x"], [2, "2x"]], null, v => { units.forEach(u => u.kva = Math.round((u.kva || 0) * v)); this.render(); }))));
    units.forEach((u, i) => {
      const isIBR = u.type !== "SG";
      const fs = h("div", { cls: "fs" },
        h("div", { cls: "fh" }, `${u.id || "DER" + (i + 1)}`, h("span", { cls: "rm", on: { click: () => { units.splice(i, 1); this.render(); } } }, "Remove")),
        row("Bus", select(init.der_buses, u.bus, v => { u.bus = v; })),
        row("Type", seg([["IBR-GFL", "IBR-GFL"], ["IBR-GFM", "IBR-GFM"], ["SG", "SG"]], u.type, v => { u.type = v; this.render(); })),
        row("S", slider(u.kva || 0, 0, Math.round(base * 1.5), 10, v => { u.kva = v; }, v => `${fmt(v)} kVA`)),
        row("P set", slider(u.p_pu ?? 1, 0, 1, 0.05, v => { u.p_pu = v; }, v => `${fmt(v, 2)} pu`)),
        row("XFMR", select([["YgD", "YgD"], ["DYg", "DYg"]], u.xfmr || "YgD", v => { u.xfmr = v; })),
        row("RT category", select([["III", "III"], ["II", "II"], ["I", "I"]], u.rt_cat || "III", v => { u.rt_cat = v; })),
        row("t_trip", num(u.trip_at, v => { u.trip_at = v; }, { min: 0 })),
      );
      if (isIBR && u.type === "IBR-GFL") {
        fs.append(
          row("FRT", seg([["Q", "Q"], ["P", "P"]], u.frt || "Q", v => { u.frt = v; })),
          row("Imax", slider(u.imax ?? 1.2, 1.0, 2.0, 0.05, v => { u.imax = v; }, v => `${fmt(v, 2)} pu`)),
          row("Options", h("div", { cls: "inl" },
            check(u.neg_seq, "I2 injection", v => { u.neg_seq = v; }),
            check(u.momentary_cessation, "Momentary cessation", v => { u.momentary_cessation = v; }))),
        );
      }
      if (isIBR) {
        const ir = u.irr_ui || { kind: "const", g0: 1000, gmin: 250, ts: 1.0, ramp: 0.3, dur: 1.0 };
        u.irr_ui = ir;
        const apply = () => { u.irradiance = irrProfile(ir); };
        fs.append(row("G profile", seg([["const", "Const"], ["cloud", "Cloud"], ["drop", "Drop"]], ir.kind, v => { ir.kind = v; apply(); this.render(); })));
        fs.append(row("G0", num(ir.g0, v => { ir.g0 = v; apply(); }, { min: 0, max: 1200 })));
        if (ir.kind !== "const") {
          fs.append(row("Gmin", num(ir.gmin, v => { ir.gmin = v; apply(); }, { min: 0, max: 1200 })),
            row("t_start", num(ir.ts, v => { ir.ts = v; apply(); }, { min: 0 })),
            row("t_ramp", num(ir.ramp, v => { ir.ramp = v; apply(); }, { min: 0.01 })));
          if (ir.kind === "cloud") fs.append(row("t_shade", num(ir.dur, v => { ir.dur = v; apply(); }, { min: 0 })));
        }
        apply();
      }
      wrap.append(fs);
    });
    wrap.append(h("button", { cls: "addbtn", on: { click: () => {
      units.push({ id: `DER${units.length + 1}`, bus: "848", type: "IBR-GFL", kva: Math.round(base * 0.5), xfmr: "YgD", frt: "Q", p_pu: 1 });
      this.render();
    } } }, plus(), "Add DER"));
    return wrap;
  }

  // DoF 2: load and grid
  r_dof2() {
    const sc = this.sc;
    sc.load = sc.load || { level: "puncak_malam" };
    sc.grid = sc.grid || { mode: "grid" };
    const L = sc.load, G = sc.grid;
    G.caps = G.caps || { C844: true, C848: true };
    const w = h("div");
    const lvl = typeof L.level === "number" ? "custom" : L.level;
    w.append(h("div", { cls: "fs" }, h("div", { cls: "fh" }, "Load"),
      row("Level", seg([["min_siang", "40%"], ["menengah", "70%"], ["puncak_malam", "100%"], ["custom", "Custom"]], lvl, v => { L.level = v === "custom" ? 0.85 : v; this.render(); })),
      typeof L.level === "number" ? row("Custom", slider(L.level, 0.1, 1.5, 0.05, v => { L.level = v; }, v => `${fmt(v * 100)}%`)) : null));
    w.append(h("div", { cls: "fs" }, h("div", { cls: "fh" }, "Grid"),
      row("Mode", seg([["grid", "Grid"], ["island", "Island"]], G.mode || "grid", v => { G.mode = v; if (v === "island" && G.t_island == null) G.t_island = 0; if (v === "grid") G.t_island = null; this.render(); })),
      (G.mode === "island") ? row("t_island", num(G.t_island ?? 0, v => { G.t_island = v; }, { min: 0 })) : null));
    w.append(h("div", { cls: "fs" }, h("div", { cls: "fh" }, "Capacitors"),
      row("In service", h("div", { cls: "inl" }, check(G.caps.C844, "C844", v => { G.caps.C844 = v; }), check(G.caps.C848, "C848", v => { G.caps.C848 = v; })))));
    return w;
  }

  // DoF 3: faults
  r_dof3() {
    const sc = this.sc, init = this.app.init;
    sc.faults = sc.faults || [];
    const w = h("div");
    sc.faults.forEach((f, i) => {
      delete f.line; delete f.frac; f.bus = f.bus || "834";
      const phOpts = f.type === "SLG" ? [["a", "A-G"], ["b", "B-G"], ["c", "C-G"]] : (f.type === "3PH" || f.type === "LLL") ? [["abc", "ABC"]] : [["ab", "AB"], ["bc", "BC"], ["ca", "CA"]];
      if (!phOpts.some(o => o[0] === f.phases)) f.phases = phOpts[0][0];
      const fs = h("div", { cls: "fs" },
        h("div", { cls: "fh" }, `F${i + 1}`, h("span", { cls: "rm", on: { click: () => { sc.faults.splice(i, 1); this.render(); } } }, "Remove")),
        row("Bus", select(init.fault_buses, f.bus, v => { f.bus = v; })),
        row("Type", seg([["SLG", "LG"], ["LL", "LL"], ["DLG", "LLG"], ["3PH", "LLLG"], ["LLL", "LLL"]], f.type, v => { f.type = v; this.render(); })),
        row("Phases", select(phOpts, f.phases, v => { f.phases = v; })),
        row("Rf", slider(f.rf ?? 0, 0, 100, 0.5, v => { f.rf = v; }, v => `${fmt(v, 1)} Ω`)),
        row("t_on", num(f.t_on, v => { f.t_on = v ?? 0.5; }, { min: 0 })),
        row("t_off", num(f.t_off, v => { f.t_off = v; }, { min: 0 })));
      w.append(fs);
    });
    w.append(h("button", { cls: "addbtn", on: { click: () => { sc.faults.push({ bus: "834", type: "SLG", phases: "a", rf: 0, t_on: 0.5 }); this.render(); } } }, plus(), "Add Fault"));
    return w;
  }

  // DoF 4: devices under test at the protection points
  r_dof4() {
    const sc = this.sc, init = this.app.init;
    sc.relays = sc.relays || { default: "PROBE", classes: {} };
    sc.relays.classes = sc.relays.classes || {};
    const R = sc.relays;
    if (!init.classes[R.default]) R.default = "PROBE";
    const opts = Object.keys(init.classes).map(k => [k, k]);
    const w = h("div");
    // PoC: one of the 150 static cases as the scenario, and the protection scheme of the OCR relays
    const cases = init.poc_cases || [], schemes = init.schemes || [];
    const tierOfScheme = id => (schemes.find(s => s.id === id) || {}).tier;
    const setScheme = v => {
      R.scheme = v;
      const t = tierOfScheme(v); if (t) sc.comm = { tier: t };
      if (R.case) sc.name = `${R.case} ${v}`;
      this.render();
    };
    if (cases.length) {
      const hasOCR = R.default === "OCR" || Object.values(R.classes).includes("OCR");
      w.append(h("div", { cls: "fs" }, h("div", { cls: "fh" }, "PoC"),
        row("Case", select([["", "None"], ...cases.map(c => [c.poc_id, c.poc_id])], R.case || "", v => {
          if (!v) { delete R.case; this.render(); return; }
          const c = cases.find(x => x.poc_id === v), scheme = R.scheme || "BASE";
          const ns = JSON.parse(JSON.stringify(c.scenario));
          ns.relays.scheme = scheme;
          const t = tierOfScheme(scheme); if (t) ns.comm = { tier: t };
          ns.name = `${v} ${scheme}`;
          this.app.scenario = ns;
          this.render();
        })),
        hasOCR ? row("Scheme", seg(schemes.map(s => [s.id, s.id]), R.scheme || "BASE", setScheme)) : null));
    }
    w.append(h("div", { cls: "fs" }, h("div", { cls: "fh" }, "DUT"),
      row("All", seg(opts, R.default, v => { R.default = v; R.classes = {}; this.render(); })),
      ...init.topology.ieds.map(m => row(`IED-${m.id}`, select(opts, R.classes[m.id] || R.default, v => { R.classes[m.id] = v; })))));
    const tier = tierOf(sc);
    w.append(h("div", { cls: "fs" }, h("div", { cls: "fh" }, "Communication"),
      row("Tier", seg(TIERS.map(t => [t.id, t.name]), tier, v => { if (v === "ORACLE") delete sc.comm; else sc.comm = { tier: v }; this.render(); }))));
    return w;
  }

  r_sim() {
    const sc = this.sc;
    sc.sim = sc.sim || {};
    const S = sc.sim;
    return h("div", {}, h("div", { cls: "fs" }, h("div", { cls: "fh" }, "Timing"),
      row("T", slider(S.duration ?? 1, 0.5, 8, 0.1, v => { S.duration = v; }, v => `${fmt(v, 1)} s`)),
      row("t_cb", slider((S.t_cb ?? 0.06) * 1000, 20, 150, 5, v => { S.t_cb = v / 1000; }, v => `${fmt(v)} ms`)),
      row("dt", h("span", { style: "font-family:var(--mono)" }, "1 ms")),
      row("Name", h("input", { type: "text", value: sc.name || "", on: { change: e => { sc.name = e.target.value; } } }))));
  }
}

export function irrProfile(ir) {
  if (ir.kind === "const") return [[0, ir.g0]];
  if (ir.kind === "drop") return [[0, ir.g0], [ir.ts, ir.g0], [ir.ts + ir.ramp, ir.gmin]];
  return [[0, ir.g0], [ir.ts, ir.g0], [ir.ts + ir.ramp, ir.gmin], [ir.ts + ir.ramp + ir.dur, ir.gmin], [ir.ts + 2 * ir.ramp + ir.dur, ir.g0]];
}
