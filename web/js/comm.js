// Communication model of the tiers (docs/handover/PROPOSAL_KOMUNIKASI_RESILIEN.md, proposal by Della).
// One model per (run, tier) drives the SLD layer, the device-under-test black box and the SCADA
// viewpoints:
//   links  physical channels: protocol, medium, latency (lat; latA for analogue values on IEC 104)
//   flows  datasets carried end to end over one or more links: name, source, destination, signals
//   know   for every node, the signals it holds and their age (latency summed along the path)
// Stage 1 note: the MATLAB run still models only Sampled Values to the device under test and the
// GOOSE trip to its breaker; the other flows are the designed interface, not yet simulated.

export const TIERS = [
  { id: "I", name: "Tier I", desc: "No communication. Every IED works from its own CT, VT and breaker auxiliary contacts." },
  { id: "II", name: "Tier II", desc: "Asynchronous SCADA: MMS inside each substation or site, IEC 60870-5-104 to the DCC over fibre or 4G. The DCC returns a state vector to the relays (status within 18 s, analogues within 22 s). No remote change of setting groups." },
  { id: "III", name: "Tier III", desc: "Synchronised IEC 61850: Sampled Values, GOOSE in the substation LAN, R-GOOSE between relays (fibre) and to DERs (cellular), MMS to the ADMS over fibre or private 5G, DLMS/COSEM for AMI meters. The ADMS sends setting group changes." },
  { id: "ORACLE", name: "Oracle", desc: "Virtual data bus with the true state of every bus, breaker and DER, zero latency and no noise. Upper bound of the decision logic." },
];
export const tierOf = sc => (sc && sc.comm && sc.comm.tier) || "ORACLE";
export const tierInfo = id => TIERS.find(t => t.id === id) || TIERS[3];
export const hubName = tier => tier === "III" ? "ADMS" : tier === "ORACLE" ? "Oracle" : "DCC";

// One colour and dash pattern per protocol, chosen to stay distinct from the SLD state colours.
export const PROTO = {
  SV:     { short: "SV", label: "IEC 61850-9-2 LE", color: "#0d9488", dash: "", w: 2.2 },
  GOOSE:  { short: "GOOSE", label: "IEC 61850-8-1", color: "#16a34a", dash: "", w: 2 },
  RGOOSE: { short: "R-GOOSE", label: "IEC TR 61850-90-5", color: "#ea580c", dash: "7 3", w: 1.8 },
  MMS:    { short: "MMS", label: "IEC 61850-8-1", color: "#2563eb", dash: "", w: 1.6 },
  IEC104: { short: "IEC 104", label: "IEC 60870-5-104", color: "#9333ea", dash: "3 3", w: 1.6 },
  DLMS:   { short: "DLMS/COSEM", label: "IEC 62056", color: "#a16207", dash: "1.5 3", w: 1.6 },
  ORACLE: { short: "Oracle", label: "Oracle", color: "#db2777", dash: "1.5 2.5", w: 1.5 },
};

// Relay and DER pairs of the proposal (III-5 and III-6): sender first.
const RG_PEERS = [["A3", "A2"], ["A2", "A1"], ["L1", "A1"]];
const RG_DER = { A1: ["806"], A2: ["828"], A3: ["840", "848"], B1: ["B03"] };
const GI_IEDS = ["A1", "B1"];
const AMI = ["820", "844", "860", "890", "B02"];
const REGS = ["REG1", "REG2"];
export const WIRED = new Set(["Fibre", "Substation LAN", "Site LAN", "Process bus"]);

const CACHE = new Map();
const arr = x => Array.isArray(x) ? x : (x === undefined || x === null ? [] : [x]);

// Model of a run simulated by MATLAB (result.json, field comm from sr2_comm_model and the protocol
// handlers of sr2_comm_step): links with their message counters, datasets with every delivery
// (arrival time and source time of each signal). What a viewpoint knows at time t is the last
// delivery that arrived up to t.
function fromRun(C, tier, run) {
  const iedSet = new Set(run.topology.ieds.map(m => m.id));
  const name = id => id === "P" ? hubName(tier) : id === "ORACLE" ? "Oracle" : iedSet.has(id) ? "IED-" + id : id.startsWith("D-") ? id.slice(2) : id;
  const L = arr(C.links).map((l, i) => ({ idx: i, proto: l.proto, from: l.from, to: l.to, lat: l.lat, latA: l.lat, code: l.code, two: !!l.two,
    media: l.media, wired: !!l.wired, tier, sent: l.sent, lost: l.lost, delivered: l.delivered, flows: [] }));
  const sigs = arr(C.sigs).map(s => ({ n: s.n, t: s.t, owner: s.owner, tile: s.tile_kind ? [s.tile_kind, s.tile_id] : null }));
  const byName = Object.fromEntries(sigs.map(s => [s.n, s]));
  const F = arr(C.flows).map((f, i) => {
    const links = arr(f.hops).map(h => L[h]);
    const fl = { idx: i, ds: f.ds, src: f.src, dst: f.dst, nodes: arr(f.nodes), links, sigs: arr(f.sigs), latS: f.lat, latA: f.lat,
      proto: [...new Set(links.map(l => l.proto))], cont: !!f.cont, rx_t: arr(f.rx_t), rx_ts: arr(f.rx_ts).map(arr) };
    for (const l of links) l.flows.push(fl);
    return fl;
  });
  const rx = Object.fromEntries(arr(C.dut_rx).map(r => [r.ied, r]));
  // newest source time of signal n at node, from the deliveries that arrived up to t
  const tsrcAt = (f, j, t) => {
    if (f.cont) return t;
    for (let k = f.rx_t.length - 1; k >= 0; k--) if (f.rx_t[k] <= t + 1e-9 && f.rx_ts[k][j] !== null && f.rx_ts[k][j] !== undefined) return f.rx_ts[k][j];
    return null;
  };
  return {
    tier, links: L, flows: F, name, sig: byName, simulated: true, dut_rx: rx, par: C.par || {},
    visibleAt(viewer, kind, id, t) {
      if (viewer === "ORACLE") return { seen: true, tsrc: t, via: "true state" };
      let best = null;
      for (const s of sigs) {
        if (!s.tile || s.tile[0] !== kind || s.tile[1] !== id) continue;
        if (s.owner === viewer) return { seen: true, tsrc: t, via: "local" };
        for (const f of F) {
          if (f.dst !== viewer) continue;
          const j = f.sigs.indexOf(s.n); if (j < 0) continue;
          const ts = tsrcAt(f, j, t);
          const cand = { seen: true, tsrc: ts === null ? -Infinity : ts, via: `${f.ds} ${f.proto.map(p => PROTO[p].short).join(", ")}` };
          if (!best || cand.tsrc > best.tsrc) best = cand;
        }
      }
      return best || { seen: false };
    },
  };
}

export function commModel(tier, run) {
  const key = `${run.id}|${tier}`;
  if (CACHE.has(key)) return CACHE.get(key);
  if (run.comm && String(run.comm.tier).toUpperCase() === tier) {
    const m = fromRun(run.comm, tier, run);
    CACHE.set(key, m);
    return m;
  }
  // Runs made before the MATLAB communication handlers: the same rules, with nominal latencies.
  const T = run.topology;
  const ieds = T.ieds.map(m => m.id), iedSet = new Set(ieds);
  const ders = run.der.map(d => ({ id: d.id, bus: d.bus }));
  const caps = T.caps.map(c => c.id);
  const regBus = Object.fromEntries(T.branches.filter(b => b.kind === "reg").map(b => [b.id, b.to]));
  const name = id => id === "P" ? hubName(tier) : id === "ORACLE" ? "Oracle" : iedSet.has(id) ? "IED-" + id : id.startsWith("D-") ? id.slice(2) : id;

  // signals at their origin: { n: name, t: "s" status or "a" analogue, tile: [kind, id] shown by the annunciator }
  const SIG = {};
  for (const m of T.ieds) SIG[m.id] = [{ n: `${m.id}.ST`, t: "s", tile: ["ied", m.id] }, { n: `${m.id}.I`, t: "a" }, { n: `${m.id}.V`, t: "a", tile: ["bus", m.from] }];
  SIG.GW = [{ n: "CB-GI.ST", t: "s", tile: ["sub", "SUB"] }];
  for (const d of ders) SIG["D-" + d.id] = [{ n: `${d.id}.ST`, t: "s", tile: ["der", d.id] }, { n: `${d.id}.P`, t: "a" }, { n: `${d.id}.Q`, t: "a" }, { n: `${d.id}.V`, t: "a", tile: ["bus", d.bus] }];
  for (const r of REGS) SIG[r] = [{ n: `${r}.TAP`, t: "a" }, { n: `${r}.V`, t: "a", tile: regBus[r] ? ["bus", regBus[r]] : null }];
  for (const c of caps) SIG[c] = [{ n: `${c}.ST`, t: "s" }, { n: `${c}.Q`, t: "a" }];
  for (const b of AMI) SIG["M" + b] = [{ n: `M${b}.P`, t: "a" }, { n: `M${b}.V`, t: "a", tile: ["bus", b] }];
  const ALL = Object.values(SIG).flat();
  const byName = Object.fromEntries(ALL.map(s => [s.n, s]));

  // links
  const L = [];
  const link = (proto, from, to, lat, code, two, media, latA) => { const l = { idx: L.length, proto, from, to, lat, latA: latA ?? lat, code, two: !!two, media, wired: WIRED.has(media), tier, flows: [] }; L.push(l); return l; };
  const between = (a, b) => L.find(l => (l.from === a && l.to === b) || (l.two && l.from === b && l.to === a));
  // flows: ds dataset name, path of nodes, signals carried (names), fixed latency (s) when the proposal gives one end to end
  const F = [];
  const flow = (ds, nodes, sigs = [], fixed = null) => {
    const links = nodes.slice(1).map((n, i) => between(nodes[i], n));
    if (links.some(l => !l)) return;
    const f = { idx: F.length, ds, src: nodes[0], dst: nodes[nodes.length - 1], nodes, links, sigs, fixed };
    f.latS = fixed ?? links.reduce((s, l) => s + l.lat, 0);
    f.latA = fixed ?? links.reduce((s, l) => s + l.latA, 0);
    f.proto = [...new Set(links.map(l => l.proto))];
    for (const l of links) l.flows.push(f);
    F.push(f);
  };
  const up = id => GI_IEDS.includes(id) ? [id, "GW", "P"] : tier === "II" ? [id, "RTU-" + id, "P"] : [id, "P"];
  const names = id => (SIG[id] || []).map(s => s.n);

  if (tier === "II") {
    for (const id of ieds) {
      if (GI_IEDS.includes(id)) link("MMS", id, "GW", 0.1, "II-1", true, "Substation LAN");
      else { link("MMS", id, "RTU-" + id, 0.1, "II-3", true, "Site LAN"); link("IEC104", "RTU-" + id, "P", 6, "II-4", true, "4G", 10); }
    }
    link("IEC104", "GW", "P", 6, "II-2", true, "Fibre", 10);
    for (const d of ders) link("IEC104", "D-" + d.id, "P", 6, "II-5", false, "4G", 10);
    for (const r of REGS) link("IEC104", r, "P", 6, "II-6", false, "4G", 10);
    for (const c of caps) link("IEC104", c, "P", 6, "II-7", false, "4G", 10);
    const XV = [...ders.flatMap(d => [`${d.id}.ST`, `${d.id}.P`]), ...REGS.map(r => `${r}.TAP`), ...caps.map(c => `${c}.ST`)];
    for (const id of ieds) { flow("RPT", up(id), names(id)); flow("XV", [...up(id)].reverse(), XV, 12.1); }
    flow("RPT", ["GW", "P"], names("GW"));
    for (const d of ders) flow("RPT", ["D-" + d.id, "P"], names("D-" + d.id));
    for (const r of REGS) flow("RPT", [r, "P"], names(r));
    for (const c of caps) flow("RPT", [c, "P"], names(c));
  } else if (tier === "III") {
    for (const id of ieds) link("SV", "MU-" + id, id, 0.001, "III-1", false, "Process bus");
    link("GOOSE", "A1", "B1", 0.004, "III-2", true, "Substation LAN");
    for (const id of ieds) {
      if (GI_IEDS.includes(id)) link("MMS", id, "GW", 0.1, "III-3", true, "Substation LAN");
      else link("MMS", id, "P", 0.2, "III-4", true, "Private 5G");
    }
    link("MMS", "GW", "P", 0.1, "III-3", true, "Fibre");
    // protection signalling between utility relays: fibre along the feeder; DER sites of third parties: cellular
    for (const [a, b] of RG_PEERS) if (iedSet.has(a) && iedSet.has(b)) link("RGOOSE", a, b, 0.01, "III-5", false, "Fibre");
    for (const [r, buses] of Object.entries(RG_DER)) for (const d of ders.filter(x => buses.includes(x.bus))) link("RGOOSE", "D-" + d.id, r, 0.05, "III-6", true, "Cellular");
    for (const d of ders) link("MMS", "D-" + d.id, "P", 0.2, "III-7", true, "Private 5G");
    for (const r of REGS) link("MMS", r, "P", 0.2, "III-8", true, "Private 5G");
    for (const c of caps) link("MMS", c, "P", 0.2, "III-9", true, "Private 5G");
    for (const b of AMI) link("DLMS", "M" + b, "P", 5, "III-10", false, "AMI radio");
    for (const id of ieds) {
      flow("I", ["MU-" + id, id]); flow("V", ["MU-" + id, id]);
      flow("RPT", up(id), names(id)); flow("SG", [...up(id)].reverse());
    }
    flow("ST", ["A1", "B1"], ["A1.ST"]); flow("ST", ["B1", "A1"], ["B1.ST"]);
    flow("RPT", ["GW", "P"], names("GW"));
    for (const [a, b] of RG_PEERS) flow("BLK", [a, b], [`${a}.ST`]);
    for (const [r, buses] of Object.entries(RG_DER)) for (const d of ders.filter(x => buses.includes(x.bus))) { flow("DST", ["D-" + d.id, r], [`${d.id}.ST`]); flow("TT", [r, "D-" + d.id]); }
    for (const id of [...ders.map(d => "D-" + d.id), ...REGS, ...caps]) { flow("RPT", [id, "P"], names(id)); flow("CMD", ["P", id]); }
    for (const b of AMI) flow("MTR", ["M" + b, "P"], names("M" + b));
  } else if (tier === "ORACLE") {
    for (const id of [...ieds, "GW", ...ders.map(d => "D-" + d.id), ...REGS, ...caps]) { link("ORACLE", "ORACLE", id, 0, "Oracle", false, "Virtual"); flow("ORC", ["ORACLE", id], ALL.map(s => s.n)); }
  }

  // signal ages at every node: origins hold their own signals at age 0, then every flow adds
  // (age at its source + its latency) at its destination; repeated so that forwarded data
  // (the Tier II state vector) picks up the age it had on arrival at the DCC
  const know = {};
  const hold = (node, n, age, f) => { const k = know[node] = know[node] || new Map(); const c = k.get(n); if (!c || age < c.age) { k.set(n, { age, f }); return true; } return false; };
  for (const [node, list] of Object.entries(SIG)) for (const s of list) hold(node, s.n, 0, null);
  if (tier === "ORACLE") for (const s of ALL) hold("ORACLE", s.n, 0, null);
  for (let it = 0, changed = true; changed && it < 6; it++) {
    changed = false;
    for (const f of F) for (const n of f.sigs) {
      const s = byName[n], src = know[f.src] && know[f.src].get(n);
      if (!s || !src) continue;
      if (hold(f.dst, n, src.age + (s.t === "a" ? f.latA : f.latS), f)) changed = true;
    }
  }

  const model = {
    tier, links: L, flows: F, name, know, sig: byName, simulated: false,
    visibleAt(viewer, kind, id, t) {
      const v = this.visible(viewer, kind, id);
      return v.seen ? { seen: true, tsrc: t - v.delay, via: v.via } : v;
    },
    // What a viewpoint knows about one annunciator point: { seen, delay, via }.
    // viewer: "ORACLE" (true state), "P" (DCC or ADMS) or an IED id.
    visible(viewer, kind, id) {
      if (viewer === "ORACLE") return { seen: true, delay: 0, via: "true state" };
      const k = know[viewer]; if (!k) return { seen: false };
      let best = null;
      for (const [n, v] of k) {
        const s = byName[n];
        if (!s || !s.tile || s.tile[0] !== kind || s.tile[1] !== id) continue;
        if (!best || v.age < best.delay) best = { seen: true, delay: v.age, via: v.f ? `${v.f.ds} ${v.f.proto.map(p => PROTO[p].short).join(", ")}` : "local" };
      }
      return best || { seen: false };
    },
  };
  CACHE.set(key, model);
  return model;
}
export const network = (tier, run) => commModel(tier, run).links;

export function fmtDelay(s) {
  if (s === 0) return "0 ms";
  if (s < 1) return `${+(s * 1000).toFixed(s < 0.01 ? 2 : 0)} ms`;
  return `${+s.toFixed(1)} s`;
}
