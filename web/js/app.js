// SimRELAY: main application
import { SLD, vStatus, LAYERS, QTY, FUNC } from "./sld.js";
import { Scope, bisect } from "./scope.js";
import { PhasorView } from "./phasor.js";
import { AlarmTiles, RelayChart, ANN_KEY, tOp as curveTime } from "./protect.js";
import { EV, kindOf } from "./icons.js";
import { Editor } from "./editor.js";
import { TIERS, tierOf, tierInfo, PROTO, commModel, hubName } from "./comm.js";

// Panels can live in detached windows, so lookups search the main document and every detached one.
const DOCS = [document];
const $ = s => { for (const d of DOCS) { const e = d.querySelector(s); if (e) return e; } return null; };
const fmt = (v, d = 0) => (v === null || v === undefined || Number.isNaN(v)) ? "N/A" : Number(v).toFixed(d);
const icon = id => `<svg class="ic"><use href="#i-${id}"/></svg>`;
const clone = o => JSON.parse(JSON.stringify(o));
const stripName = sc => { const s = clone(sc); delete s.name; return s; };
const CLS_SHORT = { OCR: "OCR", DOCR: "67", DIST: "21", DIFF: "87L", PROBE: "Probe", NONE: "None" };
const CAT_PAGE = 300;                 // stored runs listed at once (a campaign holds thousands)
const LOAD_PCT = { min_siang: "40%", menengah: "70%", puncak_malam: "100%", "Minimum (day)": "40%", "Medium": "70%", "Peak (night)": "100%" };

class App {
  constructor() {
    this.t = 0; this.playing = false; this.speed = 0.25; this.markers = [];
    this.insp = null;
    this.runCache = new Map();      // run payloads already downloaded in this session
    this.engine = "matlab";         // SimRELAY 2: every run is a MATLAB Simulink run
    this.sld = new SLD($("#sld"), $("#sld-host"), this);
    this.detached = {};
    this.scope = new Scope($("#scope"), this);
    this.phasor = new PhasorView(this);
    this.tiles = new AlarmTiles(this);
    this.relayChart = new RelayChart(this);
    this.editor = new Editor(this);
    this._wire();
    this.boot();
  }

  async boot() {
    this.busy(true, "Loading");
    const r = await fetch("/api/init");
    this.init = await r.json();
    this.layout = Object.fromEntries(this.init.topology.buses.map(b => [b.id, { x: b.x, y: b.y }]));
    this.ready = this.init.ready || {};
    const sel = $("#engine");
    if (!this.init.matlab_available) {
      sel.querySelector('option[value="matlab"]').disabled = true;
      this.engine = "matlab";
    }
    sel.value = this.engine;
    sel.onchange = () => this.setEngine(sel.value);
    const sb = $("#btn-simulink");
    if (!this.init.matlab_available) {
      sb.disabled = true;
      sb.title = "MATLAB is not available on this computer (MATLAB Engine API for Python is not installed)";
    }
    sb.onclick = () => this.openSimulink();
    if (this.init.matlab_available) this.watchSimulink();     // a model opened earlier may still be run
    this.baseLoadKW = this.init.topology.loads.filter(l => l.feeder === "A").reduce((s, l) => s + l.P.reduce((a, c) => a + c, 0), 0);
    await this.loadCatalog();
    this.busy(false);
    await this.loadPreset(this.init.presets[0].id, true);
    this.prefetch();
  }

  setEngine(eng) {
    this.engine = eng;
    try { localStorage.setItem("sr34-engine", eng); } catch (e) { /* storage unavailable */ }
    this.runScenario();
  }
  cacheKey() {
    return this.engine + "|" + (this.edited ? "custom:" + JSON.stringify(this.scenario) : "preset:" + this.presetId);
  }

  // Download every preset run (MATLAB) in the background so switching is instant.
  async prefetch() {
    for (const p of this.init.presets.slice(0, 5)) {      // the rest loads on demand (72 presets)
      if (this.runCache.has("matlab|preset:" + p.id)) continue;
      try {
        const st = await (await fetch("/api/status")).json();
        this.ready = st.ready;
        const j = await (await fetch(`/api/preset?id=${p.id}`)).json();
        if (!j.error) { this.runCache.set("matlab|preset:" + p.id, j); this.ready[p.id] = true; }
      } catch (e) { /* retried on demand */ }
    }
  }

  // ---- stored runs (View mode)
  // Batches of the catalogue: only the ticked ones are loaded (POU1 holds 5,247 runs).
  get catBatches() {
    if (!this._batches) {
      try { this._batches = JSON.parse(localStorage.getItem("sr2.batches") || "null"); } catch (e) { this._batches = null; }
      if (!Array.isArray(this._batches)) this._batches = ["DEMO1", "POU1"];
    }
    return this._batches;
  }
  set catBatches(v) {
    this._batches = v;
    try { localStorage.setItem("sr2.batches", JSON.stringify(v)); } catch (e) { /* view only */ }
  }
  async loadCatalog() {
    try {
      const j = await (await fetch(`/api/catalog?batches=${encodeURIComponent(this.catBatches.join(","))}`)).json();
      this.catalog = j.runs || []; this.batchSizes = j.batches || {};
    }
    catch (e) { this.catalog = this.catalog || []; }
    return this.catalog;
  }
  renderBatches() {
    const host = $("#cat-batches"), sz = this.batchSizes || {};
    const ids = Object.keys(sz).length ? Object.keys(sz) : ["DEMO1", "POU1", "POU2"];
    host.innerHTML = `<span class="f-lab">Batch</span>` + ids.map(b => `<label class="chk${sz[b] === 0 ? " off" : ""}"><input type="checkbox" value="${b}"${this.catBatches.includes(b) ? " checked" : ""}${sz[b] === 0 ? " disabled" : ""}><span>${b}</span><span class="n">${sz[b] ?? ""}</span></label>`).join("");
    host.querySelectorAll("input").forEach(c => c.onchange = async () => {
      this.catBatches = [...host.querySelectorAll("input:checked")].map(x => x.value);
      this._catShow = CAT_PAGE;
      $("#cat-count").textContent = "Loading";
      await this.loadCatalog();
      this.renderCatalog();
    });
  }
  currentMeta() {
    if (!this.run) return null;
    return (this.catalog || []).find(m => m.key === this.run.id) || null;
  }
  renderRunSel() {
    const m = this.currentMeta();
    $("#rs-id").textContent = m ? m.run_id : "";
    $("#rs-lab").textContent = m && m.labels.length ? m.labels.join(", ") : "";
    $("#rs-name").textContent = m ? m.notes || "" : "";
    $("#run-sel").title = m ? `Run ${m.run_id}${m.labels.length ? ", " + m.labels.join(", ") : ""}${m.notes ? "\n" + m.notes : ""}` : "Choose a stored run";
  }
  async openCatalog() {
    $("#catalog").classList.remove("hidden");
    this._catOpen = true;
    if (!this._catFilters) this._catFilters = { q: "", source: "", engine: "", outcome: "", der: "", derloc: "", ftype: "", relay: "", algo: "", tier: "", label: "", part: "", pen: "", load: "", rf: "", bus: "" };
    this._catShow = CAT_PAGE;
    this.renderCatalog();
    await this.loadCatalog();
    this.renderCatalog();
    setTimeout(() => $("#cat-q").focus(), 0);
  }
  closeCatalog() { $("#catalog").classList.add("hidden"); this._catOpen = false; }
  derText(m) {
    if (!m.der.length) return "None";
    return m.der.map(d => `${d.type} ${d.bus} ${Math.round(d.kva)} kVA`).join("; ") + (m.grid === "island" ? "; Island" : "");
  }
  loadText(m) { return LOAD_PCT[m.load] || m.load || ""; }
  faultText(m) {
    if (!m.faults.length) return "None";
    return m.faults.map(f => `${f.type}${f.type === "3PH" ? "" : "-" + String(f.phases || "").toUpperCase()} ${f.at} Rf ${f.rf} Ω`).join("; ");
  }
  outcomeOf(m) { const c = Object.keys(m.counts || {}); return c.length ? c : ["CORRECT"]; }
  renderCatalog() {
    this.renderBatches();
    const F = this._catFilters, runs = this.catalog || [];
    const uniq = a => [...new Set(a)].filter(x => x !== undefined && x !== null && x !== "").sort();
    const camp = runs.filter(m => m.source === "campaign");
    const num = a => [...new Set(a)].filter(x => x !== undefined && x !== null).sort((x, y) => x - y);
    const opts = {
      source: [["", "Source"], ["preset", "Preset"], ["custom", "Custom"], ["simulink", "Simulink"],
               ...uniq(camp.map(m => m.campaign_title)).map(t => ["campaign:" + t, t])],
      engine: [["", "Engine"], ["matlab", "MATLAB"]],
      outcome: [["", "Outcome"], ["CORRECT", "CORRECT"], ...["F-1", "F-1A", "F-1B", "F-1C", "F-2", "F-3", "F-4", "F-5", "F-6", "NT"].map(c => [c, c])],
      der: [["", "DER"], ["none", "None"], ...uniq(runs.flatMap(m => m.der.map(d => d.type))).map(t => [t, t])],
      derloc: [["", "DER LOC"], ...uniq(runs.flatMap(m => m.der.map(d => d.bus))).map(b => [b, b])],
      ftype: [["", "Fault"], ["none", "None"], ...uniq(runs.flatMap(m => m.faults.map(f => f.type))).map(t => [t, t])],
      relay: [["", "DUT"], ...uniq(runs.map(m => m.relay)).map(c => [c, c])],
      algo: [["", "Algorithm"], ...uniq(runs.map(m => m.scheme)).map(c => [c, c])],
      tier: [["", "Tier"], ...TIERS.map(t => [t.id, t.name])],
      label: [["", "Label"], ...uniq(runs.flatMap(m => m.labels || [])).map(l => [l, l])],
    };
    if (camp.length) {                    // campaign runs: filters for the sweep dimensions
      opts.part = [["", "Part"], ...uniq(camp.map(m => m.part)).map(p => [p, p])];
      opts.pen = [["", "Penetration"], ...num(camp.map(m => m.pen)).map(p => [String(p), `${p} %`])];
      opts.load = [["", "Load"], ...uniq(camp.map(m => m.load)).map(l => [l, LOAD_PCT[l] || l])];
      opts.rf = [["", "Rf"], ...num(camp.map(m => m.rf)).map(r => [String(r), `${r} Ω`])];
      opts.bus = [["", "Fault bus"], ...uniq(camp.flatMap(m => m.faults.map(f => f.at))).map(b => [b, b])];
    }
    const host = $("#cat-filters");
    if (host.dataset.sig !== JSON.stringify(opts)) {
      host.innerHTML = Object.entries(opts).map(([k, o]) => `<select data-f="${k}">${o.map(([v, l]) => `<option value="${esc(v)}">${esc(l)}</option>`).join("")}</select>`).join("")
        + `<button class="lnk" id="cat-reset">Clear</button>`;
      host.dataset.sig = JSON.stringify(opts);
      host.querySelectorAll("select").forEach(s => { s.value = F[s.dataset.f] || ""; s.onchange = () => { F[s.dataset.f] = s.value; this._catShow = CAT_PAGE; this.renderCatalog(); }; });
      $("#cat-reset").onclick = () => { for (const k of Object.keys(F)) F[k] = ""; $("#cat-q").value = ""; host.dataset.sig = ""; this.renderCatalog(); };
    }
    host.querySelectorAll("select").forEach(s => s.classList.toggle("set", !!F[s.dataset.f]));
    const q = F.q.trim().toLowerCase();
    const list = runs.filter(m => {
      if (F.source && (F.source.startsWith("campaign:") ? m.campaign_title !== F.source.slice(9) : m.source !== F.source)) return false;
      if (F.part && m.part !== F.part) return false;
      if (F.pen && String(m.pen) !== F.pen) return false;
      if (F.load && m.load !== F.load) return false;
      if (F.rf && String(m.rf) !== F.rf) return false;
      if (F.bus && !m.faults.some(f => f.at === F.bus)) return false;
      if (F.engine && m.engine !== F.engine) return false;
      if (F.outcome && !this.outcomeOf(m).some(c => c === F.outcome || (F.outcome === "F-1" && c.startsWith("F-1")))) return false;
      if (F.der && (F.der === "none" ? m.der.length : !m.der.some(d => d.type === F.der))) return false;
      if (F.derloc && !m.der.some(d => d.bus === F.derloc)) return false;
      if (F.algo && m.scheme !== F.algo) return false;
      if (F.ftype && (F.ftype === "none" ? m.faults.length : !m.faults.some(f => f.type === F.ftype))) return false;
      if (F.relay && m.relay !== F.relay) return false;
      if (F.tier && (m.tier || "ORACLE") !== F.tier) return false;
      if (F.label && !(m.labels || []).includes(F.label)) return false;
      if (q) {
        const hay = [m.run_id, String(m.run_no), m.notes, ...(m.labels || []), this.derText(m), this.loadText(m), this.faultText(m), m.relay, tierInfo(m.tier || "ORACLE").name, ...this.outcomeOf(m),
                     m.part || "", m.topology || "", m.scheme || "", m.batch || ""].join(" ").toLowerCase();
        if (!q.split(/\s+/).every(w => hay.includes(w))) return false;
      }
      return true;
    });
    const cur = this.run ? this.run.id : null;
    const out = m => this.outcomeOf(m).map(c => c === "CORRECT" ? `<span class="st ok">CORRECT</span>` : `<span class="st bad">${c}${m.counts[c] > 1 ? " (" + m.counts[c] + ")" : ""}</span>`).join(" ");
    const edit = (key, f, html) => `<td class="ed" data-key="${key}" data-f="${f}"><span class="ed-v">${html}</span><button class="lnk ed-e" title="Edit">Edit</button></td>`;
    const eng = m => m.source === "simulink" ? "Simulink"
      : m.source === "campaign" ? `MATLAB<div class="meta">${esc(m.part)}${m.topology ? " " + esc(m.topology) : ""}</div>`
      : m.engine === "matlab" ? "MATLAB" : "Python";
    const shown = list.slice(0, this._catShow || CAT_PAGE);
    $("#cat-table tbody").innerHTML = shown.map(m => `<tr data-key="${m.key}" class="${m.key === cur ? "cur" : ""}">
        <td class="rid">${esc(m.run_id)}</td>
        ${edit(m.key, "labels", (m.labels || []).map(esc).join(", "))}
        ${edit(m.key, "notes", esc(m.notes || ""))}
        <td>${esc(this.derText(m))}</td>
        <td>${esc(this.loadText(m))}</td>
        <td>${esc(this.faultText(m))}</td>
        <td>${esc(Object.keys(m.relay_overrides || {}).length ? "MIXED" : m.relay)}</td>
        <td>${esc(m.scheme || "")}</td>
        <td>${esc(tierInfo(m.tier || "ORACLE").name)}</td>
        <td>${out(m)}</td>
        <td>${eng(m)}</td>
        <td class="dt">${esc(m.created)}<div><button class="lnk go-dir" title="Open the folder of this run in Windows Explorer">Go to Folder</button></div></td></tr>`).join("");
    $("#cat-count").textContent = runs.length ? `${list.length} / ${runs.length}` : "";
    const more = $("#cat-more");
    more.classList.toggle("hidden", shown.length >= list.length);
    more.textContent = "More";
    more.onclick = () => { this._catShow = (this._catShow || CAT_PAGE) + CAT_PAGE; this.renderCatalog(); };
    $("#cat-table tbody").querySelectorAll("tr[data-key]").forEach(tr => tr.onclick = ev => {
      if (ev.target.closest(".ed")) return;
      if (ev.target.closest(".go-dir")) { ev.stopPropagation(); this.revealRun(tr.dataset.key); return; }
      this.openRun(tr.dataset.key);
    });
    $("#cat-table tbody").querySelectorAll(".ed-e").forEach(b => b.onclick = ev => { ev.stopPropagation(); this.editField(b.closest(".ed")); });
  }
  // Inline editing of labels (comma separated) or notes (free text); Enter saves, Esc cancels.
  editField(td) {
    const key = td.dataset.key, f = td.dataset.f, m = this.catalog.find(x => x.key === key);
    const val = f === "labels" ? (m.labels || []).join(", ") : m.notes || "";
    td.innerHTML = `<input class="ed-in" value="${esc(val).replace(/"/g, "&quot;")}">`;
    const inp = td.querySelector("input"); inp.focus(); inp.select();
    inp.onkeydown = async ev => {
      ev.stopPropagation();
      if (ev.key === "Escape") { this.renderCatalog(); return; }
      if (ev.key !== "Enter") return;
      const body = { key };
      if (f === "labels") body.labels = inp.value.split(",").map(x => x.trim()).filter(Boolean);
      else body.notes = inp.value.trim();
      try {
        const j = await (await fetch("/api/labels", { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(body) })).json();
        if (j.error) throw new Error(j.error);
        m.labels = j.labels; m.notes = j.notes;
      } catch (e) { this.toast("The change could not be saved."); }
      this.renderCatalog(); this.renderRunSel();
    };
    inp.onblur = () => setTimeout(() => { if (td.isConnected && td.querySelector(".ed-in")) this.renderCatalog(); }, 150);
  }
  // Open the folder where a stored run is kept (Windows Explorer on the computer running the server).
  async revealRun(key) {
    try {
      const j = await (await fetch("/api/reveal", { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ key }) })).json();
      if (j.error) throw new Error(j.error);
      this.toastInfo("The run folder is open in Windows Explorer: " + j.folder, 5000);
    } catch (e) { this.toast("The folder could not be opened: " + e.message); }
  }
  async openRun(key) {
    const m = this.catalog.find(x => x.key === key);
    if (!m) return;
    this.closeCatalog();
    if (m.source === "preset") {
      if (m.engine !== this.engine && (m.engine === "python" || this.init.matlab_available)) {
        this.engine = m.engine; $("#engine").value = m.engine;
      }
      await this.loadPreset(m.preset, true);
      return;
    }
    this.pause();
    const ck = "key:" + key;
    let j = this.runCache.get(ck);
    if (!j) {
      this.busy(true, "Loading");
      try {
        j = await (await fetch(`/api/result?key=${key}`)).json();
        if (j.error) throw new Error(j.error);
        this.runCache.set(ck, j);
      } catch (e) { this.busy(false); this.toast("The run could not be loaded: " + e.message); return; }
      this.busy(false);
    }
    this.presetId = null;
    this.scenario = clone(j.scenario); delete this.scenario._node;
    this.edited = true;
    this.engine = "matlab"; $("#engine").value = this.engine;
    // A campaign run opens its own stored Simulink topology as long as the scenario is not changed.
    this._campRun = j.origin === "campaign" ? { key, sc: JSON.stringify(this.scenario) } : null;
    this.runCache.set(this.cacheKey(), j);
    this.setRun(j);
  }

  async loadPreset(id, run) {
    const p = this.init.presets.find(x => x.id === id);
    this.presetId = id;
    this.scenario = clone(p.scenario);
    this.scenario.name = p.name;
    this.edited = false;
    if (run) await this.runScenario();
  }

  // Presets come from the precomputed cache; edited scenarios are simulated once and then cached too.
  async runScenario() {
    this.pause();
    const key = this.cacheKey();
    const hit = this.runCache.get(key);
    if (hit) { this.setRun(hit); return; }
    const ml = this.engine === "matlab";
    const slow = this.edited || !this.ready[this.presetId] || ml;
    this.busy(true, ml ? "Running MATLAB Simulink" : "Loading");
    try {
      const body = Object.assign({}, this.scenario, { engine: this.engine });
      const r = this.edited
        ? await fetch("/api/run", { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(body) })
        : await fetch(`/api/preset?id=${this.presetId}&engine=${this.engine}`);
      const j = await r.json();
      if (j.error) throw new Error(j.error);
      this.runCache.set(key, j);
      if (!this.edited && !ml) { this.ready[this.presetId] = true; }
      if (!(this.catalog || []).some(m => m.key === j.id)) await this.loadCatalog();
      this.setRun(j);
    } catch (e) {
      this.toast("Simulation failed: " + e.message);
    } finally {
      this.busy(false);
    }
  }

  // Build the scenario on screen as a Simscape Electrical model and open it in the Simulink Editor.
  async openSimulink() {
    if (!this.scenario || this._slBusy) return;
    this._slBusy = true;
    this.busy(true, "Opening Simulink");
    try {
      const body = Object.assign({}, this.scenario);
      const cr = this._campRun;
      if (cr && this.run && this.run.id === cr.key && JSON.stringify(this.scenario) === cr.sc) body._run_key = cr.key;
      const r = await fetch("/api/simulink/open", { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(body) });
      const j = await r.json();
      if (j.error) throw new Error(j.error);
      this.toastInfo((j.built ? "The Simulink model was built and stored for this topology, and is open in MATLAB."
                              : "The stored Simulink model of this topology is open in MATLAB.")
                     + " Press Run in the Simulink Editor; the result will appear here automatically.", 8000);
      this.watchSimulink();
    } catch (e) {
      this.toast("The Simulink model could not be opened: " + e.message);
    } finally {
      this.busy(false);
      this._slBusy = false;
    }
  }

  // After the model is opened, watch for runs started from the Simulink Editor and show each one.
  async watchSimulink() {
    if (this._slWatch) return;
    try { this._slSeen = (await (await fetch("/api/simulink/last")).json()).key; } catch (e) { this._slSeen = null; }
    this._slWatch = setInterval(async () => {
      let j;
      try { j = await (await fetch("/api/simulink/last")).json(); } catch (e) { return; }
      if (!j.key || j.key === this._slSeen) return;
      this._slSeen = j.key;
      await this.loadCatalog();
      await this.openRun(j.key);
      this.toastInfo(`The run made in the Simulink Editor is shown as ${j.run_id}.`, 6000);
    }, 2500);
  }

  // The communication tier belongs to the scenario. Runs stored without one are Oracle runs.
  // Changing it runs the scenario again (or loads it from the cache).
  setTier(tier) {
    if (!this.scenario) return;
    if (tier === "ORACLE") delete this.scenario.comm; else this.scenario.comm = { tier };
    const p = this.init.presets.find(x => x.id !== this.presetId && JSON.stringify(stripName(x.scenario)) === JSON.stringify(stripName(this.scenario)));
    if (p) { this.loadPreset(p.id, true); return; }      // a preset already holds this scenario
    this.edited = true;
    this.runScenario();
  }
  renderViewSel(run) {
    const sel = $("#al-view");
    const t = tierOf(run.scenario);
    const opts = [["ORACLE", "Oracle"], ...(t === "II" || t === "III" ? [["P", hubName(t)]] : []), ...run.topology.ieds.map(m => [m.id, `IED-${m.id}`])];
    sel.innerHTML = opts.map(([v, l]) => `<option value="${v}">${l}</option>`).join("");
    if (!opts.some(o => o[0] === this.view)) this.view = "ORACLE";
    sel.value = this.view;
  }

  setRun(run) {
    this.run = run;
    this.tier = tierOf(run.scenario);
    $("#tier").value = this.tier;
    this.renderViewSel(run);
    this.renderRunSel();
    this._kpiStatic = null;
    this.busIdx = Object.fromEntries(run.buses.map((b, i) => [b, i]));
    this.brIdx = Object.fromEntries(run.branches.map((b, i) => [b, i]));
    this.iedIdx = Object.fromEntries(run.ied.map((d, i) => [d.id, i]));
    this.derIdx = Object.fromEntries(run.der.map((d, i) => [d.id, i]));
    this.iedClass = Object.fromEntries(run.ied.map(d => [d.id, CLS_SHORT[d.cls] || d.cls]));
    // garis waktu status IED dari SOE relai
    this.iedTL = {};
    for (const d of run.ied) this.iedTL[d.id] = [];
    for (const e of run.events_relay) this.iedTL[e.id]?.push(e);
    // penanda
    this.markers = [];
    for (const e of run.events_sim) {
      if (e.type === "FAULT_ON") this.markers.push({ t: e.t, kind: "fault", label: e.id });
      if (e.type === "CB_OPEN") this.markers.push({ t: e.t, kind: "cb", label: e.id + " open" });
      if (e.type === "DER_TRIP") this.markers.push({ t: e.t, kind: "der", label: e.id + " trip" });
      if (e.type === "DER_CONNECT") this.markers.push({ t: e.t, kind: "der", label: e.id + " in" });
      if (e.type === "ADAPT_SEND") this.markers.push({ t: e.t, kind: "der", label: "SG" });
      if (e.type === "ISLAND") this.markers.push({ t: e.t, kind: "der", label: "Island" });
    }
    for (const e of run.events_relay) if (e.type === "TRIP") this.markers.push({ t: e.t, kind: "trip", label: e.id + " TRIP" });
    this.sld.build(run.topology, run, this.layout);
    // kanal default osiloskop
    const hf = run.hunter.faults[0];
    const pri = hf && hf.primary ? hf.primary : "A1";
    const rows = [[`ied:${pri}:I`, "inst"], [`ied:${pri}:V`, "inst"]];
    if (run.faults.length) rows.push([`fault:F1:I`, "inst"]);
    if (run.der.length) rows.push([`der:${run.der[0].id}:I`, "inst"]);
    this.scope.setRun(run, rows);
    // SOE filter
    const f = $("#soe-filter"); f.innerHTML = `<option value="">All</option>` + run.ied.map(d => `<option value="${d.id}">IED-${d.id}</option>`).join("");
    const rf = $("#rout-filter"); rf.innerHTML = `<option value="">All</option>` + run.ied.map(d => `<option value="${d.id}">IED-${d.id}</option>`).join(""); this._routKey = null;
    this.tiles.build(run);
    this.relayChart.setRun(run);
    this.renderMarks();
    $("#pl-T").textContent = run.T.toFixed(3) + " s";
    const t0 = run.faults.length ? Math.max(run.faults[0].t_on - 0.08, 0) : 0;
    this.insp = null; $("#inspector").classList.add("hidden");
    this.seek(t0);
    this.play();
  }

  // playback
  // last stored frame at or before t; frame spacing differs per engine (Python 10 ms, MATLAB 10.4 ms)
  frameAt(t) { return bisect(this.run.t, t + 1e-6); }
  seek(t) {
    if (!this.run) return;
    this.t = Math.min(Math.max(t, 0), this.run.T);
    this.render();
  }
  play() { if (!this.run) return; if (this.t >= this.run.T - 1e-6) this.t = 0; if (this.playing) return; this.playing = true; $("#pl-play").innerHTML = icon("pause"); this.last = performance.now(); requestAnimationFrame(ts => this.tick(ts)); }
  pause() { this.playing = false; $("#pl-play").innerHTML = icon("play"); }
  tick(ts) {
    if (!this.playing) return;
    const dt = Math.min((ts - this.last) / 1000, 0.1); this.last = ts;
    this.t += dt * this.speed;
    if (this.t >= this.run.T) { this.t = this.run.T; this.render(); this.pause(); return; }
    this.render(false);
    requestAnimationFrame(x => this.tick(x));
  }

  iedStateAt(t) {
    const st = {};
    for (const [id, evs] of Object.entries(this.iedTL)) {
      const picks = new Set(); let trip = false;
      for (const e of evs) {
        if (e.t > t + 1e-9) break;
        const key = e.text.split(" ")[1];
        if (e.type === "PICKUP") picks.add(key);
        else if (e.type === "DROPOUT") picks.delete(key);
        else if (e.type === "TRIP" || e.type === "DTT") trip = true;
      }
      st[id] = { pick: picks.size > 0, picks: [...picks], trip };
    }
    return st;
  }

  // full = false during playback: panels whose data frame has not changed are left as they are.
  render(full = true) {
    const r = this.run; if (!r) return;
    const t = this.t;
    const scan = Number($("#scan-rate").value);
    const tOp = scan > 0.011 ? Math.floor(t / scan) * scan : t;
    const k = this.frameAt(tOp), kG = this.frameAt(t);
    this.kOp = k; this.kG = kG;
    const fkey = `${r.id}|${k}|${kG}`, changed = full || fkey !== this._fkey;
    this._fkey = fkey;
    const iedState = changed ? this.iedStateAt(tOp) : this._iedState;
    this._iedState = iedState;
    if (changed) this.sld.update({ run: r, k, kGod: kG, t, iedState, iedClass: this.iedClass });
    // waktu
    $("#pl-t").textContent = t.toFixed(3);
    $("#pl-cyc").textContent = `Cycle ${Math.floor(t * r.f0)}`;
    const pct = t / r.T * 100;
    $("#pl-fill").style.width = pct + "%"; $("#pl-head").style.left = pct + "%";
    if (changed) {
      this.renderKPI(k);
      this.tiles.update(r, k, iedState, !full && this.playing);
      this.relayChart.draw();
      this.renderSOE(t);
      this.renderRout(t);
      this.phasor.draw();
      if (this.insp) this.renderInspector();
    }
    const now = performance.now();
    if (full || now - (this._scopeAt || 0) > 32) { this._scopeAt = now; this.scope.drawAll(); }
  }

  renderKPI(k) {
    const r = this.run;
    // Scenario parameters are fixed for a run; only the frequency changes during playback.
    if (!this._kpiStatic) {
      const sc = r.scenario || {};
      // one variable per field; every DER and every fault gets its own fields
      const LOAD_PCT = { min_siang: 40, menengah: 70, puncak_malam: 100 };
      const ld = sc.load || {};
      const loadPct = typeof ld.level === "number" ? ld.level * 100 : LOAD_PCT[ld.level] ?? 100;   // same rule as the engine
      const f = [];
      const ders = (sc.der && sc.der.units) || [];
      if (!ders.length) f.push(["DER", "None", ""]);
      ders.forEach((d, i) => {
        const n = ders.length > 1 ? `DER${i + 1} ` : "DER ";
        f.push([n + "type", d.type, ""], [n + "loc", d.bus, ""], [n + "size", fmt(d.kva, 0), "kVA"]);
      });
      f.push(["Load", loadPct != null ? fmt(loadPct, 0) : "N/A", "%"]);
      f.push(["Grid", sc.grid && sc.grid.mode === "island" ? "Islanded" : "Connected", ""]);
      const faults = sc.faults || [];
      if (!faults.length) f.push(["Fault", "None", ""]);
      faults.forEach((x, i) => {
        const n = faults.length > 1 ? `Fault${i + 1} ` : "Fault ";
        f.push([n + "type", `${x.type}${x.type === "3PH" ? "" : "-" + String(x.phases || "").toUpperCase()}`, ""], [n + "loc", x.bus || x.line, ""],
          [n + "Rf", fmt(x.rf ?? 0, 1), "Ω"], [n + "time", fmt(x.t_on, 2), "s"]);
      });
      const rel = sc.relays || {};
      f.push(["DUT", Object.keys(rel.classes || {}).length ? "MIXED" : (rel.default || "PROBE"), ""]);
      if (rel.case) f.push(["Case", rel.case, ""]);
      if (rel.scheme) f.push(["Scheme", rel.scheme, ""]);
      f.push(["Tier", tierInfo(tierOf(sc)).name, ""]);
      this._kpiStatic = f.map(([l, v, u]) => `<div class="k t"><div class="l">${l}</div><div class="v">${esc(v)}${u ? `<small>${u}</small>` : ""}</div></div>`).join("");
      $("#kpi").innerHTML = `<div class="k"><div class="l">Frequency</div><div class="v" id="kpi-f"></div></div>` + this._kpiStatic;
    }
    $("#kpi-f").innerHTML = `${fmt(r.freq[k], 3)}<small>Hz</small>`;
  }
  brForIED(id) {
    const m = this.run.topology.ieds.find(x => x.id === id);
    const br = this.run.topology.branches.find(b => b.from === m.from && b.to === m.to);
    return br ? br.id : null;
  }

  alarmPoint(id) {
    const T = this.run.topology;
    if (T.buses.some(b => b.id === id)) return id;
    if (T.ieds.some(x => x.id === id)) return `IED-${id}`;
    return id;
  }

  // Relay Output Window: text printed by the devices under test (ds.out in MATLAB), up to the cursor
  renderRout(t) {
    const r = this.run, flt = $("#rout-filter").value;
    const key = `${r.id}|${flt}|${Math.round(t * 1000)}`;
    if (key === this._routKey) return; this._routKey = key;
    const rows = (r.relay_out || []).filter(e => (!flt || e.id === flt) && e.t <= t + 1e-9);
    const box = $("#rout");
    box.innerHTML = rows.length ? rows.map(e => `<span class="ro-t">${Number(e.t).toFixed(4)}</span> <span class="ro-id">IED-${esc(e.id)}</span> <span class="ro-d">${esc(e.dut)}</span>  ${esc(e.text)}`).join("\n")
      : "";
    box.scrollTop = box.scrollHeight;
  }

  renderSOE(t) {
    const r = this.run;
    const all = $("#soe-all").checked, flt = $("#soe-filter").value;
    const key = `${r.id}|${all}|${flt}|${Math.round(t * 1000)}`;
    if (key === this._soeKey) return; this._soeKey = key;
    const rows = r.events_relay.filter(e => (!flt || e.id === flt) && (all || e.t <= t + 1e-9));
    const tb = $("#soe-relay tbody");
    tb.innerHTML = rows.map(e => `<tr class="k-${e.kind}${e.t > t ? " future" : ""}"><td>${clock(e.t)}</td><td><span class="iedtag">IED-${e.id}</span></td><td><span class="evc" title="${EV[kindOf(e, "relay")].label}">${EV[kindOf(e, "relay")].svg}</span>${esc(this.relayText(e))}</td></tr>`).join("")
      || "";
  }

  // SOE wording: a timed element reports its time delay (Timer Set) and the timer reset at dropout;
  // instantaneous trips are marked as such.
  // Timer Set is the curve time at the relay's own measured current one power cycle after pickup.
  // The relay measures through a one-cycle filter, so at the pickup instant the phasor is still
  // rising and a delay taken there would be far too long. One cycle later the filter window holds
  // only fault data and the value is the settled fault current. The same rule applies to an EMT
  // run as long as the relay phasors come from its own one-cycle filter. If the element resets or
  // the relay trips within that cycle, the current never settles and the delay is shown as N/A.
  // The actual operating time still comes from the relay's integrating timer (see the TRIP record).
  relayText(e) {
    let s = e.text.replace(e.id + " ", "").replace(/\s*\(M=[^)]*\)/g, "");
    const r = this.run, evs = this.iedTL[e.id] || [];
    const pickedAt = key => { let p = null; for (const x of evs) { if (x.t > e.t + 1e-9) break; if (x.type === "PICKUP" && x.text.split(" ")[1] === key) p = x.t; } return p; };
    const timed = key => /^(51|67)/.test(key) || /^21-Z[23]/.test(key);
    if (e.type === "PICKUP") {
      const key = s.split(" ")[0];
      if (!timed(key)) return s;
      const st = (this.init.settings || {})[e.id];
      const z = key.match(/^21-Z([23])/);
      if (z) return st && st.ztime ? `${s}, Timer Set = ${Number(st.ztime[Number(z[1]) - 1]).toFixed(3)} s` : s;
      const head = s.replace(/\s.*$/, "") + " PICKUP";
      const na = `${head}, Timer Set = N/A`;
      const d = r.ied[this.iedIdx[e.id]];
      if (!st || !d) return na;
      // validity ends at this element's dropout or the relay's trip, whichever comes first
      let tEnd = r.T;
      for (const x of evs) if (x.t > e.t + 1e-9 && ((x.type === "DROPOUT" && x.text.split(" ")[1] === key) || x.type === "TRIP")) { tEnd = x.t; break; }
      const ts = e.t + 1 / (r.f0 || 60);
      const k = r.t.findIndex(x => x >= ts - 1e-6);
      if (k < 0 || r.t[k] >= tEnd || !d.cb[k]) return na;
      const neutral = /^(51|67)N/.test(key), el = neutral ? "N" : "P", pu = st[`51${el}_pu`];
      const I = neutral ? d.I0x3[k] : d.I[k]["ABC".indexOf(key.slice(-1))];
      if (!pu || !(I > pu)) return na;
      const qty = neutral ? "3I0" : `|I${key.slice(-1).toLowerCase()}|`;
      return `${head} ${qty}=${I.toFixed(0)} A, Timer Set = ${curveTime(st.curve, st[`51${el}_tms`], I / pu).toFixed(3)} s`;
    }
    if (e.type === "DROPOUT") {
      const key = s.split(" ")[0];
      return `${key} DROPOUT` + (timed(key) ? ", Timer Reset" : "");
    }
    if (e.type === "TRIP") {
      if (/\(inst\)/.test(s)) return `${s}, instantaneous`;
      s = s.replace(/\s*t_op=[0-9.]+s/, "");
      const key = s.split(" ")[1], p = pickedAt(key);
      return timed(key) && p !== null ? `${s}, timer ran ${(e.t - p).toFixed(3)} s from pickup` : s;
    }
    return s;
  }

  renderMarks() {
    const r = this.run, host = $("#pl-marks"); host.innerHTML = "";
    const evs = [
      ...r.events_sim.map(e => ({ t: e.t, k: kindOf(e, "sim"), text: e.text })),
      ...r.events_relay.map(e => ({ t: e.t, k: kindOf(e, "relay"), text: `${e.id} ${this.relayText(e)}` })),
    ].sort((a, b) => a.t - b.t);
    const W = Math.max(host.clientWidth || $("#pl-track").clientWidth || 600, 100), gap = 16;
    const groups = [];
    for (const e of evs) {
      const x = e.t / r.T * W, g = groups[groups.length - 1];
      if (g && x - g.x0 < gap) g.items.push(e); else groups.push({ x0: x, items: [e] });
    }
    for (const g of groups) {
      const top = g.items.reduce((a, b) => EV[b.k].pri > EV[a.k].pri ? b : a);
      const d = document.createElement("div");
      d.className = "pl-ev"; d.style.left = (g.items[0].t / r.T * 100) + "%";
      d.innerHTML = EV[top.k].svg + (g.items.length > 1 ? `<span class="pl-n">${g.items.length}</span>` : "");
      d.dataset.tip = g.items.slice(0, 14).map(e => `${e.t.toFixed(3)} s  ${EV[e.k].label}: ${e.text}`).join("\n") + (g.items.length > 14 ? `\n${g.items.length - 14} more` : "");
      d.onclick = ev => { ev.stopPropagation(); this.pause(); this.seek(g.items[0].t); };
      d.onmouseenter = () => { const tip = $("#pl-evtip"); tip.textContent = d.dataset.tip; tip.style.display = "block"; tip.style.left = d.style.left; };
      d.onmouseleave = () => { $("#pl-evtip").style.display = "none"; };
      host.appendChild(d);
    }
  }

  // ---- output waveform and phasor panels
  q(sel) { return $(sel); }
  onScopeChange() { this.updateAddBtn(); this.phasor.refresh(); }
  updateAddBtn() { const b = $("#btn-addrow"); if (b) { b.disabled = !this.scope.canAdd(); b.title = b.disabled ? "Two channels fit in the main window. Open the panel in a separate window for more." : "Add a channel"; } }
  isDetached(id) { return !!this.detached[id]; }
  redrawPanels() { this.scope.drawAll(); this.phasor._k = null; this.phasor.draw(); }

  // Panel sizes: the waveform and phasor row height, the phasor width and the alarms width.
  _layout() {
    const grid = $("#grid");
    const L = { bh: 300, pw: 460, rw: 380 };
    try { Object.assign(L, JSON.parse(localStorage.getItem("sr34-layout") || "{}")); } catch (e) { /* storage unavailable */ }
    const apply = () => { grid.style.setProperty("--bh", L.bh + "px"); grid.style.setProperty("--pw", L.pw + "px"); grid.style.setProperty("--rw", L.rw + "px"); };
    const save = () => { try { localStorage.setItem("sr34-layout", JSON.stringify(L)); } catch (e) { /* storage unavailable */ } };
    apply();
    const drag = (id, onMove) => $(id).addEventListener("mousedown", ev => {
      ev.preventDefault();
      const start = { x: ev.clientX, y: ev.clientY, ...L };
      document.body.classList.add("resizing");
      const mv = e => { onMove(e.clientX - start.x, e.clientY - start.y, start); apply(); this.redrawPanels(); };
      const up = () => { window.removeEventListener("mousemove", mv); window.removeEventListener("mouseup", up); document.body.classList.remove("resizing"); save(); this.redrawPanels(); };
      window.addEventListener("mousemove", mv); window.addEventListener("mouseup", up);
    });
    const H = () => grid.clientHeight, W = () => grid.clientWidth;
    drag("#split-h", (dx, dy, s0) => { L.bh = Math.min(Math.max(s0.bh - dy, 140), H() - 220); });
    drag("#split-r", (dx, dy, s0) => { L.rw = Math.min(Math.max(s0.rw - dx, 260), W() - 520); });
    drag("#split-v", (dx, dy, s0) => { L.pw = Math.min(Math.max(s0.pw - dx, 300), $("#bottom").clientWidth - 320); });
  }

  // Explanations live behind the round "i" buttons and appear on hover or focus.
  infoHTML(key) {
    const sw = c => `<i class="tile-sw ${c}"></i>`;
    if (key === "alarm") return `<b>SCADA alarm states</b>${ANN_KEY.map(([c, code, t, bl]) => `<div class="ir">${sw(c)}<span><b>${code}</b> ${t}${bl ? ", blinking" : ""}</span></div>`).join("")}<div class="ir">${sw("")}<span>Normal</span></div><p>States follow the RTU scan rate. Click a tile to open its information panel.</p>`;
    if (key === "soe") return `<b>Sequence of events</b><p>Records downloaded from field IEDs, time-stamped by each IED. The operator receives them only after the event.</p><p>Timer Set is the time delay from the relay curve at the current the relay measures one power cycle after pickup, when its one-cycle measuring filter has settled. It is N/A when the element resets or the relay trips within that cycle.</p>${["fault", "pickup", "dir", "trip", "cbopen", "cbclose", "dropout", "dertrip", "derin", "adapt", "island", "cleared"].map(k => `<div class="ir">${EV[k].svg}<span>${EV[k].label}</span></div>`).join("")}`;
    if (key === "rout") return `<b>Relay Output Window</b><p>Text printed by the device under test of each IED during the run (the field out of its MATLAB state), up to the playback cursor. Adaptive algorithms will report here, for example their switching table, the estimated operating state or missing data.</p>`;
    if (key === "phasor") return `<b>Output phasor</b><p>Phasors of the channels shown in the output waveform, at the playback cursor. Angles are referred to ${this.phasor.refText || "phase A of the first channel"}. N is the phasor sum of A, B and C (3I0 or 3V0). Values are fundamental components; Inst is the instantaneous fundamental value.</p>`;
    if (key === "tier") return `<b>Communication tier</b>${TIERS.map(t => `<p><b>${t.name}.</b> ${t.desc}</p>`).join("")}<p>The tier sets the communication network on the diagram (layer Communication network) and the data each viewpoint can see in the SCADA Alarm panel. In this stage the MATLAB simulation itself is the same for every tier: it models the Sampled Values to each device under test and the GOOSE trip to its breaker. Channel models per tier, fallback states and setting groups follow the communication proposal and are not simulated yet. Runs stored without a tier are Oracle runs.</p>`;
    if (key === "view") return `<b>View as</b><p>Oracle shows the true state of every point. DCC (Tier II) and ADMS (Tier III) show the control centre. An IED shows what that relay knows in the selected tier: its own CT, VT and breaker, plus the points it receives. Points it does not receive are not shown.</p><p>A small square in the corner marks a value that arrives late; the state shown is the state at the playback time minus that latency. Hover a tile for the path and the latency.</p>`;
    if (key === "catalog") return `<b>Stored runs</b><p>Runs are numbered in the order they were produced. Labels and notes are saved on this computer; labels can also be used as a filter.</p>`;
    if (key === "chart") {
      const d = this.run && this.run.ied[this.iedIdx[this.relayChart.sel]];
      const cls = d ? d.cls : "OCR";
      if (cls === "DIST") return `<b>Mho distance characteristic</b><p>Impedance plane, primary ohms. Z1 solid, Z2 dashed and Z3 dotted circles; the dotted ray is the line angle. Red points are phase-ground loops (with k0 compensation), violet points are phase-phase loops, and the red trace is the closest loop over the last 150 ms. Points outside the plot are load impedances.</p>`;
      if (cls === "DIFF") return `<b>Line differential characteristic</b><p>Differential current against restraint current per phase. The relay operates above the line (pickup, then 30% slope).</p>`;
      return `<b>Time-current characteristic</b><p>Log-log plot of operating time against primary current. Solid curve: 51P of the selected relay; dashed curve: 51N; light curves: other relays of the same feeder, for coordination. The vertical marker is the measured current at the cursor and the point is its operating time (violet at pickup, red at trip).</p>`;
    }
    return "";
  }
  _infoTips(doc) {
    let tip = null;
    const show = el => {
      if (!tip) { tip = doc.createElement("div"); tip.className = "info-tip"; doc.body.appendChild(tip); }
      tip.innerHTML = this.infoHTML(el.dataset.info);
      tip.style.display = "block";
      const r = el.getBoundingClientRect(), vw = doc.defaultView.innerWidth, vh = doc.defaultView.innerHeight;
      const w = tip.offsetWidth, h = tip.offsetHeight;
      tip.style.left = Math.max(8, Math.min(r.left - 12, vw - w - 8)) + "px";
      tip.style.top = (r.bottom + 6 + h > vh ? Math.max(8, r.top - h - 6) : r.bottom + 6) + "px";
    };
    const hide = () => { if (tip) tip.style.display = "none"; };
    doc.addEventListener("mouseover", ev => { const el = ev.target.closest && ev.target.closest(".info"); if (el) show(el); });
    doc.addEventListener("mouseout", ev => { const el = ev.target.closest && ev.target.closest(".info"); if (el && !el.contains(ev.relatedTarget)) hide(); });
    doc.addEventListener("focusin", ev => { if (ev.target.classList && ev.target.classList.contains("info")) show(ev.target); });
    doc.addEventListener("focusout", ev => { if (ev.target.classList && ev.target.classList.contains("info")) hide(); });
  }

  // A panel moves into its own browser window and stays in sync; Attach or closing the window brings it back.
  detach(id) {
    if (this.detached[id]) return this.attach(id);
    const panel = $("#" + id), slot = panel.parentNode;
    const r = panel.getBoundingClientRect();
    const w = window.open("", "sr34-" + id, `width=${Math.round(Math.max(r.width, 640))},height=${Math.round(Math.max(r.height, 420))}`);
    if (!w) { this.toast("The browser blocked the new window. Allow pop-ups for this page and try again."); return; }
    const title = panel.querySelector(".ttl").textContent;
    const fonts = document.querySelector('link[href*="fonts.googleapis.com/css2"]');
    w.document.open();
    w.document.write(`<!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><title>SimRELAY: ${title}</title><link rel="icon" href="${location.origin}/img/simrelay-icon.png">${fonts ? `<link rel="stylesheet" href="${fonts.href}">` : ""}<link rel="stylesheet" href="${location.origin}/css/app.css"></head><body class="detached"></body></html>`);
    w.document.close();
    w.document.body.appendChild(w.document.importNode(document.querySelector("svg[aria-hidden]"), true));
    w.document.body.appendChild(w.document.adoptNode(panel));
    DOCS.push(w.document);
    this.detached[id] = { w, slot };
    this._detUI(id, true);
    w.addEventListener("pagehide", () => { if (this.detached[id]) this.attach(id, true); });
    w.addEventListener("resize", () => this.redrawPanels());
    w.addEventListener("keydown", ev => this._onKey(ev));
    this._infoTips(w.document);
    if (id === "p-wave") this.updateAddBtn();
    setTimeout(() => this.redrawPanels(), 60);
  }
  attach(id, closing) {
    const d = this.detached[id]; if (!d) return;
    const panel = d.w.document.getElementById(id);
    delete this.detached[id];
    const i = DOCS.indexOf(d.w.document); if (i > 0) DOCS.splice(i, 1);
    if (panel) d.slot.appendChild(document.adoptNode(panel));
    if (!closing) d.w.close();
    this._detUI(id, false);
    if (id === "p-wave") this.scope.trim();
    setTimeout(() => this.redrawPanels(), 30);
  }
  _detUI(id, on) {
    const b = $(`.det-btn[data-panel="${id}"]`);
    if (b) { b.innerHTML = `<svg class="ic"><use href="#i-${on ? "attach" : "detach"}"/></svg>`; b.title = on ? "Return to the main window" : "Open in a separate window"; }
    const g = $("#grid");
    g.classList.toggle("no-wave", this.isDetached("p-wave"));
    g.classList.toggle("no-phasor", this.isDetached("p-phasor"));
    g.classList.toggle("no-field", this.isDetached("p-field"));
  }

  // inspector: a static part (title, display options, actions) and a body refreshed every frame
  inspect(kind, id, ev) {
    if (this.sld.dragMoved) return;
    this.insp = { kind, id };
    const box = $("#inspector"), host = $("#sld-host").getBoundingClientRect();
    box.classList.remove("hidden");
    const W = 384;
    if (ev) {
      let x = ev.clientX - host.left + 16, y = ev.clientY - host.top - 20;
      if (x + W + 8 > host.width) x = ev.clientX - host.left - W - 16;
      x = Math.max(8, x);
      y = Math.max(8, Math.min(y, host.height - 320));
      box.style.left = x + "px"; box.style.top = y + "px";
    } else { box.style.left = Math.max(8, host.width - W - 12) + "px"; box.style.top = "12px"; }
    this.buildInspector();
  }
  dispGroups(kind, id) {
    return ({
      bus: [["Bus", "bus:" + id]], load: [["Load", "load:" + id]], line: [["Line", "line:" + id]], reg: [["REG", "reg:" + id]],
      xfmr: [["XFMR", "xfmr:" + id]], cap: [["CAP", "cap:" + id]], sub: [["GI", "src:SUB"], ["CB-GI", "cb:SUB"]],
      der: [["DER", "der:" + id]], ct: [["CT", "ct:" + id]], vt: [["VT", "vt:" + id]],
      cb: [["CB", "cb:" + id]], ied: [["IED", "relay:" + id], ["CT", "ct:" + id], ["VT", "vt:" + id]],
    })[kind] || [];
  }
  buildInspector() {
    const { kind, id } = this.insp;
    const box = $("#inspector");
    const CAT = { id: "ID", rate: "Rating", in: "Input", out: "Output" };
    const groups = this.dispGroups(kind, id);
    const disp = groups.map(([title, key]) => {
      const qk = key.split(":")[0];
      const rows = (QTY[qk] || []).map(([q, label, cat]) => {
        const off = !this.sld.layers[cat];
        return `<label class="chk${off ? " off" : ""}"><input type="checkbox" data-key="${key}" data-q="${q}" ${this.sld.isOn(key, q) ? "checked" : ""}><span>${label}</span><em>${CAT[cat]}</em></label>`;
      }).join("");
      return `${groups.length > 1 ? `<div class="disp-t">${title}</div>` : ""}${rows}`;
    }).join("");
    const sig = kind === "ct" ? `ied:${id}:I` : kind === "vt" ? `ied:${id}:V` : null;
    const act = sig ? `<div class="insp-act"><button class="btn tiny" id="insp-scope">${icon("plus")}Oscilloscope</button></div>` : "";
    box.innerHTML = `<div class="insp-h"><span class="ic2" id="insp-ic"></span><span class="nm" id="insp-nm"></span><span class="x" id="insp-x" title="Close">${icon("close")}</span></div>
      <div class="insp-b"><div id="insp-body"></div>${act}${disp ? `<details class="disp"${this._dispOpen ? " open" : ""}><summary>Diagram</summary><div class="disp-b">${disp}</div></details>` : ""}</div>`;
    $("#insp-x").onclick = () => { this.insp = null; box.classList.add("hidden"); };
    box.querySelectorAll(".disp input").forEach(cb => cb.onchange = () => { this.sld.setOn(cb.dataset.key, cb.dataset.q, cb.checked); this.render(); });
    const d = box.querySelector("details.disp");
    if (d) d.ontoggle = () => { this._dispOpen = d.open; };
    if (sig) $("#insp-scope").onclick = () => { this.scope.addRow(sig, "inst"); this.toastInfo(`${kind === "ct" ? "CT" : "VT"}-${id} has been added to the oscilloscope.`); };
    this._inspHTML = null;
    this.renderInspector();
  }
  // Black box of the device under test of one IED, built from the communication model of the tier:
  // inputs are the Sampled Values of its merging unit (in.sv) and every dataset a flow delivers to
  // it; outputs are the GOOSE trip to its breaker, every dataset it sends, and its text (ds.out).
  // Filled pins are read or written by the device's code.
  blackBox(id, d, m) {
    const dev = (this.init.devices || {})[d.cls] || { inputs: [], outputs: [] };
    const pins = [...(dev.inputs || []), ...(dev.outputs || [])];
    const used = list => pins.some(q => list.includes(q.pin) && q.used);
    const M = commModel(this.tier, this.run), nm = M.name, cb = m.name.split(" (")[0];
    const lat = f => f.latS === f.latA ? fmtLat(f.latS) : `${fmtLat(f.latS)} / ${fmtLat(f.latA)}`;
    const ins = [
      { pin: "I", peer: `MU-${id}`, proto: "SV", used: used(["IA", "IB", "IC", "IN"]), sigs: ["Ia", "Ib", "Ic"] },
      { pin: "V", peer: `MU-${id}`, proto: "SV", used: used(["VA", "VB", "VC", "VN"]), sigs: ["Va", "Vb", "Vc"] },
    ];
    const outs = [{ pin: "Trip", peer: cb, proto: "GOOSE", used: used(["Trip"]), sigs: [] }];
    for (const f of M.flows) {
      const proto = f.proto.map(p => PROTO[p].short).join(", ");
      const nrx = f.rx_t ? `rx ${f.rx_t.length}` : "";
      if (f.dst === id && f.ds !== "I" && f.ds !== "V") ins.push({ pin: f.ds, peer: nm(f.src), proto, used: used([f.ds]), sigs: f.sigs, lat: [lat(f), nrx].filter(Boolean).join(" ") });
      if (f.src === id) outs.push({ pin: f.ds, peer: nm(f.dst), proto, used: used([f.ds]), sigs: f.sigs, lat: [lat(f), nrx].filter(Boolean).join(" ") });
    }
    outs.push({ pin: "Text", peer: "Relay Output Window", proto: "", used: used(["Text"]), sigs: [] });
    const W = 340, P = 17, y0 = 40, n = Math.max(ins.length, outs.length, 2), H = y0 + n * P + 8, bx0 = 118, bx1 = 222;
    const pin = (x, y, u) => `<circle cx="${x}" cy="${y}" r="3.2" fill="${u ? "#1e293b" : "#fff"}" stroke="#1e293b" stroke-width="1.2"/>`;
    const tip = p => esc([p.pin, p.peer, p.proto, p.lat, p.sigs.length ? p.sigs.join(", ") : ""].filter(Boolean).join("  "));
    let s = `<svg class="bbox" viewBox="0 0 ${W} ${H + 18}" role="img" aria-label="IED-${esc(id)}">`;
    s += `<text class="bt" x="${W / 2}" y="13" text-anchor="middle">IED-${esc(id)}</text><text class="bs" x="${W / 2}" y="26" text-anchor="middle">${esc(d.cls)}</text>`;
    s += `<text class="gh" x="0" y="${y0 - 10}">IN</text><text class="gh" x="${W}" y="${y0 - 10}" text-anchor="end">OUT</text>`;
    s += `<rect x="${bx0}" y="${y0 - 6}" width="${bx1 - bx0}" height="${H - y0 + 6}" rx="6" fill="#fff" stroke="#1e293b" stroke-width="1.4"/>`;
    ins.forEach((p, i) => {
      const y = y0 + 6 + i * P;
      s += `<g><title>${tip(p)}</title><line x1="${bx0 - 16}" y1="${y}" x2="${bx0}" y2="${y}" stroke="#1e293b" stroke-width="1.2"/>${pin(bx0 - 16, y, p.used)}` +
        `<text class="pn" x="${bx0 + 6}" y="${y + 3.5}">${esc(p.pin)}</text><text x="${bx0 - 23}" y="${y + 3.5}" text-anchor="end">${esc(p.peer)}</text></g>`;
    });
    outs.forEach((p, i) => {
      const y = y0 + 6 + i * P;
      s += `<g><title>${tip(p)}</title><line x1="${bx1}" y1="${y}" x2="${bx1 + 16}" y2="${y}" stroke="#1e293b" stroke-width="1.2"/>${pin(bx1 + 16, y, p.used)}` +
        `<text class="pn" x="${bx1 - 6}" y="${y + 3.5}" text-anchor="end">${esc(p.pin)}</text><text x="${bx1 + 23}" y="${y + 3.5}">${esc(p.peer)}</text></g>`;
    });
    s += `<g transform="translate(0,${H + 12})">${pin(4, 0, true)}<text x="11" y="3.5">used</text>${pin(52, 0, false)}<text x="59" y="3.5">not used</text></g></svg>`;
    return s;
  }
  async openCode(dev) {
    try {
      const r = await fetch("/api/matlab/edit", { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ device: dev }) });
      const j = await r.json();
      if (!r.ok) { this.toastInfo(j.error || "The code could not be opened.", 5000); return; }
      this.toastInfo(j.state === "idle" || j.state === "busy" ? `Opening ${j.file} in the MATLAB Editor.` : `Starting MATLAB desktop and opening ${j.file} (about 30 s the first time).`, 6000);
    } catch (e) { this.toastInfo("The server could not be reached.", 4000); }
  }
  // Information box: identifiers, variable names and values only.
  renderInspector() {
    const { kind, id } = this.insp, r = this.run, k = this.kOp, kg = this.kG;
    const T = r.topology;
    const ph3 = rows => `<table class="pht"><thead><tr><th></th>${["A", "B", "C"].map(p => `<th><i class="sw" style="background:var(--ph${p})"></i>${p}</th>`).join("")}</tr></thead><tbody>${rows.map(([lab, arr, d]) => `<tr><th>${lab}</th>${[0, 1, 2].map(i => `<td>${arr[i] === null || arr[i] === undefined ? "" : fmt(arr[i], d ?? 2)}</td>`).join("")}</tr>`).join("")}</tbody></table>`;
    const kv = pairs => `<table class="kvt">${pairs.map(([a, b]) => `<tr><th>${a}</th><td>${b}</td></tr>`).join("")}</table>`;
    const pill = (cls, txt) => `<span class="pill ${cls}">${txt}</span>`;
    const h = t => `<h5>${t}</h5>`;
    const M = commModel(this.tier, r);
    let ic = kind.toUpperCase(), nm = id, body = "";
    if (kind === "link") {
      const l = M.links[id];
      if (!l) { this.insp = null; $("#inspector").classList.add("hidden"); return; }
      ic = "COM"; nm = `${l.code} ${PROTO[l.proto].short}`;
      body = linkCard(l, M);
    } else if (kind === "wnode") {
      const ls = M.links.filter(l => !l.wired && (l.from === id || l.to === id));
      ic = "COM"; nm = M.name(id);
      body = `<table class="lk-tab"><thead><tr><th>Link</th><th>Protocol</th><th>Peer</th><th>Medium</th><th class="r">lat</th></tr></thead><tbody>${ls.map(l => {
        const P = PROTO[l.proto], peer = l.from === id ? l.to : l.from;
        return `<tr data-li="${l.idx}"><td class="mono">${esc(l.code)}</td><td><i class="lk-sw" style="border-color:${P.color};border-top-style:${P.dash ? "dashed" : "solid"}"></i>${esc(P.short)}</td><td class="mono">${esc(M.name(peer))}</td><td>${esc(l.media)}</td><td class="r mono">${fmtLat(l.lat)}</td></tr>`;
      }).join("")}</tbody></table><div class="bb-file">web/js/comm.js</div>`;
    } else if (kind === "bus") {
      const b = T.buses.find(x => x.id === id), i = this.busIdx[id];
      const loads = T.loads.filter(l => l.bus === id);
      body = kv([["Vn", `${b.kv} kV`], ["Phases", b.phases.toUpperCase()], ["Feeder", b.feeder]]) +
        h("V") + ph3([["|V| pu", r.Vpu[k][i], 4], ["∠V °", r.Vang[k][i], 1]]) +
        (loads.length ? h("Load") + kv(loads.map(l => [l.id, `${fmt(l.P.reduce((a, c) => a + c, 0), 1)} kW, ${fmt(l.Q.reduce((a, c) => a + c, 0), 1)} kvar`])) : "");
    } else if (kind === "load") {
      const ls = T.loads.filter(l => l.bus === id), i = this.busIdx[id];
      ic = "LOAD"; nm = ls.map(l => l.id).join(", ") || id;
      body = kv([["Bus", id], ["Supply", r.energized[k][i] ? pill("ok", "Energized") : pill("mute", "De-energized")], ["Model", "Z"]]) +
        ls.map(l => h(`${l.id} ${l.conn}`) + ph3([["P kW", l.P, 1], ["Q kvar", l.Q, 1]])).join("");
    } else if (kind === "line" || kind === "reg" || kind === "xfmr") {
      const br = T.branches.find(x => x.id === id), j = this.brIdx[id];
      const P = r.Pbr[k][j];
      const info = kind === "line" ? [["From", br.from], ["To", br.to], ["Length", `${fmt(br.len_ft, 0)} ft`], ["Config", br.cfg], ["Phases", br.phases.toUpperCase()]]
        : kind === "reg" ? [["From", br.from], ["To", br.to], ["Tap", br.taps.join(" / ")], ["Ratio", br.taps.map(x => (1 + 0.00625 * x).toFixed(4)).join(" / ")]]
        : [["From", br.from], ["To", br.to], ["S", `${br.kva} kVA`], ["V", `${br.kv1}/${br.kv2} kV`], ["Z", `${br.r_pct} + j${br.x_pct} %`]];
      body = kv(info) + h("I") + ph3([["|I| A", r.Ibr[k][j], 1]]) +
        kv([["P", `${fmt(P[0], 1)} kW ${P[0] < -1 ? pill("warn", "Reverse") : ""}`], ["Q", `${fmt(P[1], 1)} kvar`]]);
    } else if (kind === "cap") {
      const c = T.caps.find(x => x.id === id);
      body = kv([["Bus", c.bus], ["Q", c.kvar.join(" / ") + " kvar"], ["Status", c.on ? pill("ok", "In service") : pill("mute", "Out of service")]]);
    } else if (kind === "sub") {
      ic = "SUB"; nm = "GI";
      const s = T.substation;
      body = kv([["XFMR", `${s.kva / 1000} MVA, ${s.kv_hv}/${s.kv_lv} kV, ${s.conn}`], ["uk", `${s.uk_pct} %`], ["NGR", `${s.ngr_ohm} ohm`], ["Vbus", `${s.v_pu} pu`],
        ["CB-GI", r.sub[k] ? pill("crit", "Closed") : pill("ok", "Open")], ["f", `${fmt(r.freq[k], 3)} Hz`]]);
    } else if (kind === "der") {
      const j = this.derIdx[id], d = r.der[j], c = d.cfg;
      ic = "DER";
      body = kv([["Type", d.type], ["Bus", d.bus], ["S", `${fmt(d.kva, 0)} kVA`], ["XFMR", d.xfmr],
        ...(d.type === "IBR-GFL" ? [["FRT", c.frt === "P" ? "P" : "Q"], ["Imax", `${c.imax ?? 1.2} pu`], ["I2 injection", c.neg_seq ? "On" : "Off"]] : []),
        ...(d.type === "SG" ? [["X''d / X'd / Xd", `${c.xdpp ?? 0.15} / ${c.xdp ?? 0.25} / ${c.xd ?? 1.0} pu`]] : []),
        ["Status", d.on[k] ? pill("ok", "In service") : pill("warn", "Disconnected")]]) +
        h("Output") + kv([["P", `${fmt(d.P[k], 1)} kW`], ["Q", `${fmt(d.Q[k], 1)} kvar`], ...(d.irr ? [["G", `${fmt(d.irr[k], 0)} W/m²`]] : [])]) + ph3([["|I| A", d.I[k], 1]]);
    } else if (kind === "ied" || kind === "ct" || kind === "vt" || kind === "cb") {
      if (kind === "cb" && id === "SUB") {
        nm = "CB-GI"; ic = "CB";
        body = kv([["Position", r.sub[k] ? pill("crit", "Closed") : pill("ok", "Open")]]);
      } else {
        const j = this.iedIdx[id], d = r.ied[j], m = T.ieds.find(x => x.id === id);
        const st = this.iedStateAt(r.t[k])[id];
        const cbName = m.name.split(" (")[0];
        const cbPos = d.cb[k] ? pill("crit", "Closed") : pill("ok", "Open");
        if (kind === "ied") {
          ic = "IED"; nm = `IED-${id}`;
          const dev = (this.init.devices || {})[d.cls] || {};
          const status = st.trip ? pill("crit", "Trip") : st.pick ? pill("pick", "Pickup") : pill("ok", "Normal");
          const par = d.dut && d.dut.params ? Object.entries(d.dut.params).map(([a, b]) => [a, a === "pickup" ? `${fmt(b, 1)} A` : a === "delay" ? `${fmt(b, 3)} s` : String(b)]) : [];
          body = this.blackBox(id, d, m) +
            (dev.file ? `<div class="bb-act"><button class="btn tiny" id="insp-code" data-dev="${d.cls}">Open code in MATLAB</button><span class="bb-file">${esc(dev.file)}</span></div>` : "") +
            kv([["DUT", esc(d.cls)], ...par, ["From", m.from], ["To", m.to], [cbName, cbPos], ["State", status],
              ...(M.dut_rx && M.dut_rx[id] ? ["goose", "rgoose", "mms", "iec104", "oracle"].filter(p => M.dut_rx[id][p] > 0).map(p => [`in.${p}`, `${M.dut_rx[id][p]}`]) : []),
              ...(d.prog[k] && d.prog[k][0] !== null && d.prog[k][0] !== undefined ? [["prog", `${fmt(d.prog[k][0] * 100, 0)} %`]] : [])]) +
            h(`MU-${id}`) + ph3([["|I| A", d.I[k], 1], ["|V| pu", d.Vpu[k], 3]]) + kv([["3I0", `${fmt(d.I0x3[k], 1)} A`]]);
        } else if (kind === "ct") {
          ic = "CT"; nm = `CT-${id}`;
          body = kv([["Line", `${m.from}-${m.to}`], ["IED", `IED-${id}`]]) + h("I") + ph3([["|I| A", d.I[k], 1]]) + kv([["3I0", `${fmt(d.I0x3[k], 1)} A`]]);
        } else if (kind === "vt") {
          ic = "VT"; nm = `VT-${id}`;
          const b = T.buses.find(x => x.id === m.from);
          body = kv([["Bus", m.from], ["IED", `IED-${id}`]]) + h("V") +
            ph3([["|V| pu", d.Vpu[k], 4], ["|V| kV", d.Vpu[k].map(v => v === null ? null : v * (b ? b.kv : 20) / Math.sqrt(3)), 2]]);
        } else {
          ic = "CB"; nm = cbName;
          body = kv([["Position", cbPos], ["From", m.from], ["To", m.to], ["IED", `IED-${id}`], ["Trip", st.trip ? pill("crit", "Issued") : pill("mute", "None")]]);
        }
      }
    }
    let god = "";
    if (this.sld.layers.god && r.faults.length && (kind === "bus" || kind === "ied")) {
      const f = r.faults[0];
      if (kind === "bus" && f.node === id) god = h("Ground truth") + kv([["Fault", f.id], ["Type", f.type], ["t_on", `${f.t_on} s`], ["|If|", `${(f.I[kg] || []).map(x => fmt(x, 0)).join(" / ")} A`]]);
      if (kind === "ied") { const hf = r.hunter.faults[0]; if (hf) god = h("Ground truth") + kv([["Role", hf.primary === id ? "Primary" : hf.backup === id ? "Backup" : hf.upstream.includes(id) ? "Upstream" : "None"]]); }
    }
    const html = body + god;
    if (html !== this._inspHTML) {
      this._inspHTML = html; $("#insp-body").innerHTML = html;
      const b = $("#insp-code"); if (b) b.onclick = () => this.openCode(b.dataset.dev);
      $("#insp-body").querySelectorAll("tr[data-li]").forEach(tr => tr.onclick = () => { this.insp = { kind: "link", id: +tr.dataset.li }; this.buildInspector(); });
    }
    $("#insp-ic").textContent = ic; $("#insp-nm").textContent = nm;
  }

  // wiring
  _wire() {
    $("#run-sel").onclick = () => this.openCatalog();
    $("#tier").innerHTML = TIERS.map(t => `<option value="${t.id}">${t.name}</option>`).join("");
    $("#tier").value = this.tier = "ORACLE";
    $("#tier").onchange = e => this.setTier(e.target.value);
    this.view = "ORACLE";
    $("#al-view").onchange = e => { this.view = e.target.value; this.render(); };
    $("#cat-x").onclick = () => this.closeCatalog();
    $("#catalog").addEventListener("mousedown", ev => { if (ev.target.id === "catalog") this.closeCatalog(); });
    $("#cat-q").oninput = e => { this._catFilters.q = e.target.value; this.renderCatalog(); };
    $("#pl-play").onclick = () => this.playing ? this.pause() : this.play();
    $("#pl-start").onclick = () => this.seek(0);
    $("#pl-end").onclick = () => this.seek(this.run.T);
    $("#pl-back").onclick = () => this.seek(this.t - 1 / (this.run ? this.run.f0 : 50));
    $("#pl-fwd").onclick = () => this.seek(this.t + 1 / (this.run ? this.run.f0 : 50));
    $("#pl-speed").onchange = e => this.speed = Number(e.target.value);
    $("#btn-fit").onclick = () => this.sld.fit();
    for (const id of ["#scan-rate", "#soe-all", "#soe-filter", "#rout-filter"]) $(id).onchange = () => { this._soeKey = null; this._routKey = null; this.render(); };
    document.querySelectorAll("#rec-tabs .tab").forEach(b => b.onclick = () => {
      const panel = b.closest(".panel");
      panel.querySelectorAll("#rec-tabs .tab").forEach(x => x.classList.toggle("on", x === b));
      panel.querySelectorAll(".rec-host .tabpane").forEach(p => p.classList.toggle("on", p.id === "tab-" + b.dataset.tab));
    });
    document.querySelectorAll(".det-btn").forEach(b => b.onclick = () => this.detach(b.dataset.panel));
    this._layout();
    this._infoTips(document);
    window.addEventListener("beforeunload", () => { for (const d of Object.values(this.detached)) d.w.close(); });
    this._popovers();
    $("#scope-win").onchange = e => { this.scope.win = Number(e.target.value); this.scope.drawAll(); };
    $("#btn-addrow").onclick = () => this.scope.addRow("ied:A1:V", "inst");
    const track = $("#pl-track");
    let drag = false;
    const tAt = ev => { const rc = track.getBoundingClientRect(); return Math.min(Math.max((ev.clientX - rc.left) / rc.width, 0), 1) * (this.run?.T || 0); };
    track.addEventListener("mousedown", ev => { drag = true; this.pause(); this.seek(tAt(ev)); });
    window.addEventListener("mousemove", ev => {
      const tip = $("#pl-tip"), rc = track.getBoundingClientRect();
      if (ev.clientY > rc.top - 10 && ev.clientY < rc.bottom + 10 && ev.clientX >= rc.left && ev.clientX <= rc.right && this.run) {
        tip.style.display = "block"; tip.style.left = (ev.clientX - rc.left) + "px"; tip.textContent = tAt(ev).toFixed(3) + " s";
      } else tip.style.display = "none";
      if (drag) this.seek(tAt(ev));
    });
    window.addEventListener("mouseup", () => drag = false);
    window.addEventListener("keydown", ev => this._onKey(ev));
    window.addEventListener("resize", () => { this.redrawPanels(); if (this.run) this.renderMarks(); });
  }
  _onKey(ev) {
    {
      if (ev.code === "Escape" && this._catOpen) { this.closeCatalog(); return; }
      if (ev.target.tagName === "INPUT" || ev.target.tagName === "SELECT" || this._catOpen) return;
      if (ev.code === "Space") { ev.preventDefault(); this.playing ? this.pause() : this.play(); }
      if (ev.code === "ArrowLeft") this.seek(this.t - (ev.shiftKey ? 0.1 : 1 / (this.run ? this.run.f0 : 50)));
      if (ev.code === "ArrowRight") this.seek(this.t + (ev.shiftKey ? 0.1 : 1 / (this.run ? this.run.f0 : 50)));
      if (ev.code === "Home") this.seek(0);
      if (ev.code === "End") this.seek(this.run.T);
      if (ev.code === "Escape") { if (this._catOpen) { this.closeCatalog(); return; } this.editor.close(); this.insp = null; $("#inspector").classList.add("hidden"); this._closePops(); }
    }
  }

  // Layers and Key popovers
  _popovers() {
    const pairs = [["#btn-layers", "#pop-layers"], ["#btn-key", "#pop-key"]];
    for (const [b, p] of pairs) $(b).onclick = ev => {
      ev.stopPropagation();
      const open = $(p).classList.contains("hidden");
      this._closePops();
      if (open) {
        // fixed positioning keeps the popover above the panel edges
        const rc = $(b).getBoundingClientRect(), pop = $(p);
        pop.style.top = (rc.bottom + 6) + "px";
        pop.style.right = Math.max(8, window.innerWidth - rc.right) + "px";
        pop.style.maxHeight = (window.innerHeight - rc.bottom - 18) + "px";
        pop.classList.remove("hidden"); $(b).classList.add("on");
      }
    };
    document.addEventListener("mousedown", ev => { if (!ev.target.closest(".pop-wrap")) this._closePops(); });
    this._buildLayers();
    $("#pop-key").innerHTML = keyHTML();
  }
  _closePops() {
    document.querySelectorAll(".pop").forEach(p => p.classList.add("hidden"));
    document.querySelectorAll(".pop-wrap .btn").forEach(b => b.classList.remove("on"));
  }
  _buildLayers() {
    const L = this.sld.layers;
    const row = l => `<label class="chk${l.locked ? " dis" : ""}"><input type="checkbox" data-layer="${l.id}" ${L[l.id] ? "checked" : ""} ${l.locked ? "disabled" : ""}><span>${l.label}</span></label>`;
    $("#pop-layers").innerHTML = `<div class="pop-h">Components</div>${LAYERS.comp.map(row).join("")}
      <div class="pop-h">Text</div>${LAYERS.text.map(row).join("")}
      <div class="pop-f"><button class="lnk" data-all="1">All text</button><button class="lnk" data-all="0">No text</button></div>`;
    $("#pop-layers").querySelectorAll("input[data-layer]").forEach(cb => cb.onchange = () => {
      this.sld.setLayer(cb.dataset.layer, cb.checked); this.render(); if (this.insp) this.buildInspector();
    });
    $("#pop-layers").querySelectorAll("[data-all]").forEach(b => b.onclick = () => {
      for (const l of LAYERS.text) this.sld.setLayer(l.id, b.dataset.all === "1");
      this._buildLayers(); this.render(); if (this.insp) this.buildInspector();
    });
  }

  toastInfo(m, ms = 2500) {
    const t = $("#toast"); t.textContent = m; t.classList.remove("hidden"); t.classList.add("info");
    clearTimeout(this._tt); this._tt = setTimeout(() => { t.classList.add("hidden"); t.classList.remove("info"); }, ms);
  }
  busy(on, txt) { $("#busy").classList.toggle("hidden", !on); if (txt) $("#busy-t").textContent = txt; }
  toast(m) { const t = $("#toast"); t.textContent = m; t.classList.remove("hidden"); clearTimeout(this._tt); this._tt = setTimeout(() => t.classList.add("hidden"), 6000); }
}

function clock(t) {
  const ms = Math.round(t * 1000), s = Math.floor(ms / 1000);
  return `14:00:${String(s).padStart(2, "0")}.${String(ms % 1000).padStart(3, "0")}`;
}
// SCADA alarm text in sentence case, without the point name (shown in its own column).
const KEEP = new Set(["DER", "CB", "IED", "SLG", "DLG", "LL", "DTT", "CT", "VT", "GFM", "GFL", "IBR", "SG", "PV", "RTU"]);
function alarmText(a) {
  let s = a.text;
  if (s.startsWith("Bus " + a.id + " ")) s = s.slice(a.id.length + 5);
  else if (s.startsWith(a.id + " ")) s = s.slice(a.id.length + 1);
  let m;
  if ((m = s.match(/^TRIP (\S+) t_op=([\d.]+)s/))) return `Trip by ${m[1]}, operating time ${m[2]} s`;
  if (/^52b: CB OPEN/.test(s)) return "Breaker open (52b contact)";
  s = s.split(" ").map(w => /^[A-Z]{2,}$/.test(w) && !KEEP.has(w) ? w.toLowerCase() : w).join(" ");
  return s.charAt(0).toUpperCase() + s.slice(1);
}

// Key: IEC 60617 symbols used on the diagram and the colour convention.
const fmtLat = s => s >= 1 ? `${s.toFixed(1)} s` : `${(s * 1000).toFixed(s < 0.01 ? 2 : 0)} ms`;
const WIFI = (x, y, c) => `<g transform="translate(${x},${y})"><path d="M-6.5,-1.5A9,9 0 0 1 6.5,-1.5M-3.8,1.6A5.2,5.2 0 0 1 3.8,1.6" fill="none" stroke="${c}" stroke-width="1.7" stroke-linecap="round"/><circle cx="0" cy="4.6" r="1.7" fill="${c}"/></g>`;
// One communication link: its two ends, protocol and medium, the variable lat of the code, and
// the datasets (flows) that travel over it.
function linkCard(l, M) {
  const P = PROTO[l.proto], W = 340, y = 40, x0 = 104, x1 = 236;
  const box = (x, id) => `<rect x="${x}" y="${y - 14}" width="96" height="28" rx="3" fill="#fff" stroke="#1e293b" stroke-width="1.3"/><text class="pn" x="${x + 48}" y="${y + 4}" text-anchor="middle">${esc(M.name(id))}</text>`;
  const head = (x, dir) => `<path d="M${x},${y} l${-7 * dir},-4 v8 z" fill="${P.color}"/>`;
  let s = `<svg class="bbox" viewBox="0 0 ${W} 72" role="img" aria-label="${esc(l.code)}">`;
  s += `<text class="bs" x="${W / 2}" y="11" text-anchor="middle">${esc(P.label)}</text>`;
  s += box(8, l.from) + box(W - 104, l.to);
  if (l.wired) s += `<line x1="${x0}" y1="${y}" x2="${x1}" y2="${y}" stroke="${P.color}" stroke-width="2.2" ${P.dash ? `stroke-dasharray="${P.dash}"` : ""}/>`;
  else s += `<line x1="${x0}" y1="${y}" x2="${x1}" y2="${y}" stroke="${P.color}" stroke-width="1.2" stroke-dasharray="1.5 4" stroke-linecap="round"/>` + WIFI(x0 + 14, y - 6, P.color) + WIFI(x1 - 14, y - 6, P.color);
  s += head(x1, 1) + (l.two ? head(x0, -1) : "");
  s += `<text class="pn" x="${W / 2}" y="${y - 8}" text-anchor="middle" style="fill:${P.color}">${esc(P.short)}</text>`;
  s += `<text x="${W / 2}" y="${y + 16}" text-anchor="middle">${esc(l.media)}</text></svg>`;
  const rows = l.flows.map(f => `<tr><td class="mono">${esc(f.ds)}</td><td class="mono">${esc(M.name(f.src))}</td><td class="mono">${esc(M.name(f.dst))}</td><td class="r mono">${f.latS === f.latA ? fmtLat(f.latS) : fmtLat(f.latS) + " / " + fmtLat(f.latA)}</td>${f.rx_t ? `<td class="r mono">${f.cont ? "cont" : f.rx_t.length}</td>` : ""}</tr>`).join("");
  const cnt = l.sent !== undefined ? ["sent", "delivered", "lost"].map(k => `<span class="mono">${k}</span><b class="mono">${l[k]}</b>`).join("") : "";
  return s + `<div class="lk-var"><span class="mono">lat</span><b class="mono">${fmtLat(l.lat)}</b>${l.latA !== l.lat ? `<span class="mono">latA</span><b class="mono">${fmtLat(l.latA)}</b>` : ""}${cnt}</div>` +
    (rows ? `<table class="lk-tab"><thead><tr><th>Dataset</th><th>From</th><th>To</th><th class="r">lat</th>${M.simulated ? '<th class="r">rx</th>' : ""}</tr></thead><tbody>${rows}</tbody></table>` : "") +
    `<div class="bb-file">${!M.simulated ? "web/js/comm.js" : l.proto === "SV" ? "sr2/matlab/env/sr2_mu.m" : "sr2/matlab/env/sr2_h_" + l.proto.toLowerCase() + ".m"}</div>`;
}

function keyHTML() {
  const sv = (inner, w = 34) => `<svg viewBox="0 0 ${w} 22" width="${w}" height="22" class="ksym">${inner}</svg>`;
  const ink = 'stroke="#1e293b" fill="none" stroke-width="1.5"';
  const sym = [
    [sv(`<path d="M2,11H32" stroke="#1e293b" stroke-width="2.6"/><circle cx="17" cy="11" r="4.5" fill="#1e293b" stroke="#fff" stroke-width="1.5"/>`), "Line and bus (thin line: single-phase lateral)"],
    [sv(`<path d="M2,11H32" stroke="#1e293b" stroke-width="2"/><rect x="10" y="4" width="14" height="14" fill="#dc2626" stroke="#991b1b" stroke-width="2"/>`), "Circuit breaker or recloser, closed"],
    [sv(`<path d="M2,11H32" stroke="#1e293b" stroke-width="2"/><rect x="10" y="4" width="14" height="14" fill="#fff" stroke="#16a34a" stroke-width="2"/>`), "Circuit breaker or recloser, open"],
    [sv(`<path d="M0,11H8M26,11H34" stroke="#1e293b" stroke-width="2"/><circle cx="13" cy="11" r="7" fill="#fff" ${ink}/><circle cx="21" cy="11" r="7" ${ink}/>`), "Transformer"],
    [sv(`<path d="M0,11H8M26,11H34" stroke="#1e293b" stroke-width="2"/><circle cx="13" cy="11" r="7" fill="#fff" ${ink}/><circle cx="21" cy="11" r="7" ${ink}/><path d="M7,19L27,2" ${ink} stroke-width="1.2"/><path d="M27,2L21,3.5L25,7.5Z" fill="#1e293b"/>`), "Step-voltage regulator"],
    [sv(`<path d="M2,11H22" ${ink}/><path d="M32,11L22,6V16Z" fill="#1e293b"/>`), "Load"],
    [sv(`<path d="M2,11H13M19,11H26" ${ink}/><path d="M13,3V19M19,3V19" ${ink} stroke-width="2"/><path d="M26,4V18M29,6.5V15.5M32,9V13" ${ink}/>`), "Shunt capacitor bank, earthed"],
    [sv(`<circle cx="17" cy="11" r="9" fill="#fff" ${ink}/><text x="17" y="12.5" text-anchor="middle" font-size="9" font-weight="700" fill="#1e293b">G</text><path d="M14,16q1.5,-2 3,0t3,0" ${ink} stroke-width="1"/>`), "Synchronous generator (DER)"],
    [sv(`<rect x="8" y="2" width="18" height="18" fill="#fff" ${ink}/><path d="M8,20L26,2M10.5,6.5H15.5" ${ink} stroke-width="1"/><path d="M10.5,9H15.5" ${ink} stroke-width="1" stroke-dasharray="1.5 1"/><path d="M17.5,15.5q1.25,-2 2.5,0t2.5,0" ${ink} stroke-width="1"/>`), "Inverter-based resource (PV or grid-forming)"],
    [sv(`<path d="M0,11H34" stroke="#1e293b" stroke-width="2"/><circle cx="17" cy="11" r="6" fill="none" ${ink}/>`), "Current transformer (CT)"],
    [sv(`<path d="M3,20H31M17,20V14" stroke="#1e293b" stroke-width="1.5"/><circle cx="17" cy="10" r="4.5" fill="#fff" ${ink}/><circle cx="17" cy="4" r="4.5" ${ink}/>`), "Voltage transformer (VT)"],
    [sv(`<rect x="9" y="3" width="16" height="16" fill="#fff" ${ink}/><text x="17" y="14.5" text-anchor="middle" font-size="10" font-weight="700" fill="#1e293b">R</text>`), "Protection relay; the label gives the IEEE C37.2 function, for example 50/51 overcurrent, 67 directional, 21 distance, 87L line differential"],
    [sv(`<path d="M2,11H32" stroke="#8a97a8" stroke-width="1" stroke-dasharray="3 2"/>`), "Measurement circuit (CT or VT to relay)"],
    [sv(`<path d="M2,11H26" stroke="#8a97a8" stroke-width="1.2" stroke-dasharray="3 2"/><path d="M32,11L25,7.5V14.5Z" fill="#8a97a8"/>`), "Trip circuit (relay to breaker), red when a trip is issued"],
    [sv(`<path d="M18,1L10,12H15L11,21L23,8H17L22,1Z" fill="#dc2626"/>`), "Fault location (ground truth layer only)"],
  ];
  const col = [
    ["#1e293b", "", "Energized, within normal limits"],
    ["#c3cad5", "dash", "De-energized"],
    ["#d97706", "", "Marginal voltage (0.90 to 0.95 or 1.05 to 1.10 pu), reverse power flow, DER disconnected"],
    ["#7c3aed", "", "Relay pickup: a protection element has started timing but has not tripped"],
    ["#dc2626", "", "Critical voltage (below 0.90 or above 1.10 pu), relay trip, and with the ground truth layer on, the lines carrying fault current from each connected source to the fault"],
    ["#64748b", "", "Direction of active power flow (arrows)"],
  ];
  return `<div class="pop-h">Symbols (IEC 60617)</div><div class="key-grid">${sym.map(([s, t]) => `<div class="krow">${s}<span>${t}</span></div>`).join("")}</div>
    <div class="pop-h">Colour convention</div><div class="key-grid">${col.map(([c, d, t]) => `<div class="krow"><svg viewBox="0 0 34 22" width="34" height="22" class="ksym"><path d="M3,11H31" stroke="${c}" stroke-width="3" ${d === "dash" ? 'stroke-dasharray="5 4"' : ""}/></svg><span>${t}</span></div>`).join("")}</div>
    <div class="pop-note">Breakers follow the SCADA convention: red is closed and green is open. All other equipment is drawn in neutral colours and changes colour only when its state changes during the simulation.</div>
    <div class="pop-h">Communication (layer Communication network)</div><div class="key-grid">${Object.values(PROTO).map(p => `<div class="krow"><svg viewBox="0 0 34 22" width="34" height="22" class="ksym"><path d="M2,11H32" stroke="${p.color}" stroke-width="2.2" ${p.dash ? `stroke-dasharray="${p.dash}"` : ""}/></svg><span>${p.label}</span></div>`).join("")}
      <div class="krow"><svg viewBox="0 0 34 22" width="34" height="22" class="ksym"><path d="M17,2V20" stroke="#1e293b" stroke-width="2.6"/><path d="M2,11H13A4,4 0 0 1 21,11H32" fill="none" stroke="#2563eb" stroke-width="2"/></svg><span>Hop: the link crosses a conductor or another link without a connection</span></div>
      <div class="krow"><svg viewBox="0 0 34 22" width="34" height="22" class="ksym"><path d="M2,11H32M17,11V20" stroke="#2563eb" stroke-width="2"/><circle cx="17" cy="11" r="2.8" fill="#2563eb"/></svg><span>Junction: links of the same protocol share one path from here</span></div>
      <div class="krow"><svg viewBox="0 0 34 22" width="34" height="22" class="ksym">${WIFI(17, 11, "#1e293b")}</svg><span>Wireless link (4G, private 5G, cellular, AMI radio) or Oracle bus: no cable is drawn. Coloured by protocol when the node has one protocol</span></div>
      ${[["DCC", "Distribution control centre (Tier II)"], ["ADMS", "ADMS (Tier III)"], ["GW", "Substation gateway (RTU) at the GI"], ["RTU", "Site RTU at a recloser"], ["M", "AMI aggregate meter (DCU)"]].map(([b, t]) => `<div class="krow"><svg viewBox="0 0 34 22" width="34" height="22" class="ksym"><rect x="2" y="4" width="30" height="14" fill="#fff" stroke="#1e293b" stroke-width="1.3"/><text x="17" y="14.2" text-anchor="middle" font-size="7.5" font-weight="700" fill="#334155">${b}</text></svg><span>${t}</span></div>`).join("")}</div>
    <div class="pop-note">Lines are cables (fibre, substation or site LAN, process bus). With Sampled Values the CT and VT circuits of each relay take the Sampled Values colour. Click a line or a wireless icon for its links.</div>`;
}

function esc(s) { return String(s).replace(/[&<>]/g, c => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;" }[c])); }

window.app = new App();
