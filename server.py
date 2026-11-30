#!/usr/bin/env python3
"""
SimRELAY 2: Software-in-the-Loop test bench for adaptive protection.
Local web server for the SimRELAY workspace (single-line diagram, alarms, relay records,
waveforms, playback). Every simulation runs in MATLAB (Simscape Electrical phasor model of the
IEEE 34 feeder at 20 kV, 50 Hz, with the SIL environment of sr2/matlab); this server only
starts the runs, stores their results and serves them to the browser. The Python engine of
SimRELAY 1 is retired (kept at the git tag v1.0-phasor).

    python server.py                 open http://127.0.0.1:8034
    python server.py --port 9000 --no-browser
"""
from __future__ import annotations
import os
for _v in ("OPENBLAS_NUM_THREADS", "OMP_NUM_THREADS", "MKL_NUM_THREADS"):
    os.environ.setdefault(_v, "1")
import argparse
import copy
import hashlib
import json
import shutil
import subprocess
import sys
import threading
import time
import traceback
import webbrowser
from collections import OrderedDict
from http.server import ThreadingHTTPServer, SimpleHTTPRequestHandler
from urllib.parse import urlparse, parse_qs

import numpy as np

import campaign as camp1                   # read-only store of the SimRELAY 1 campaign folders (PoU, 5,247 runs)

ROOT = os.path.dirname(os.path.abspath(__file__))
SR2_M = os.path.join(ROOT, "sr2", "matlab")
SR2_OUT = os.path.join(ROOT, "sr2", "out")
TOPO_P = os.path.join(SR2_OUT, "topology.json")
DUT_P = os.path.join(SR2_M, "dut", "dut_catalog.json")
CACHE = os.path.join(ROOT, "cache")
RUN_CACHE = os.path.join(CACHE, "sr2runs")
SCADA_DT = 0.01
LOAD_LABEL = {"min_siang": "40%", "menengah": "70%", "puncak_malam": "100%"}


def matlab_fingerprint():
    """Hash of every SimRELAY 2 MATLAB file: a change invalidates the stored runs."""
    h = hashlib.sha1()
    for d, _, files in sorted(os.walk(SR2_M)):
        for f in sorted(files):
            if f.endswith(".m"):
                with open(os.path.join(d, f), "rb") as fh:
                    h.update(f.encode() + fh.read())
    return h.hexdigest()[:12]


FP = matlab_fingerprint()

# ------------------------------------------------------------------ presets (SimRELAY 2 network, 20 kV)
def _sc(der=None, load=None, grid=None, faults=None, relays="PROBE", classes=None, events=None, dur=1.0, tier=None):
    sc = {"der": {"units": der or []}, "load": load or {"level": "puncak_malam"}, "grid": grid or {"mode": "grid"},
          "faults": faults or [], "relays": {"default": relays, "classes": classes or {}},
          "events": events or [], "sim": {"duration": dur, "t_cb": 0.06}}
    if tier and tier != "ORACLE":             # no tier means Oracle (every run made before the tiers)
        sc["comm"] = {"tier": tier}
    return sc


# Communication tier showcase (docs/handover/PROPOSAL_KOMUNIKASI_RESILIEN.md): one network with a DER at
# every candidate site of the proposal, so every relay-DER pair of Tier III exists. Only the tier changes;
# the simulation of this stage is the same for every tier.
_COMM_DER = [{"id": "DER1", "bus": "806", "type": "IBR-GFL", "kva": 300, "xfmr": "YgD", "frt": "Q"},
             {"id": "DER2", "bus": "828", "type": "IBR-GFL", "kva": 300, "xfmr": "YgD", "frt": "Q"},
             {"id": "DER3", "bus": "840", "type": "SG", "kva": 400, "xfmr": "YgD"},
             {"id": "DER4", "bus": "848", "type": "IBR-GFL", "kva": 500, "xfmr": "YgD", "frt": "Q"},
             {"id": "DER5", "bus": "B03", "type": "SG", "kva": 400, "xfmr": "YgD"}]
_COMM_FAULT = [{"bus": "834", "type": "SLG", "phases": "a", "rf": 0, "t_on": 0.2}]
_COMM_DESC = "Five DERs at the candidate sites of the communication proposal (806, 828, 840, 848, B03), LG fault on phase a at 834. "


PRESETS = [
    {"id": "E0", "code": "ENV", "name": "E0 No DER, LG 834",
     "desc": "LG fault on phase a at bus 834, no DER. The ground fault current is limited by the 40 ohm NGR; the environment test probes see it through Sampled Values and trip by GOOSE.",
     "scenario": _sc(faults=[{"bus": "834", "type": "SLG", "phases": "a", "rf": 0, "t_on": 0.2}])},
    {"id": "E1", "code": "ENV", "name": "E1 SG 840, LG 840",
     "desc": "600 kVA synchronous generator at 840 behind a YgD interface transformer. LG fault at 840: the zero-sequence path of the DER transformer carries a large share of the fault current.",
     "scenario": _sc(der=[{"id": "DER1", "bus": "840", "type": "SG", "kva": 600, "xfmr": "YgD"}],
                     faults=[{"bus": "840", "type": "SLG", "phases": "a", "rf": 0, "t_on": 0.2}])},
    {"id": "E2", "code": "ENV", "name": "E2 IBR-GFL 848, LLLG 834",
     "desc": "1 MVA grid-following PV inverter at 848 (current limited to 1.2 pu). Three-phase fault to ground at 834.",
     "scenario": _sc(der=[{"id": "DER1", "bus": "848", "type": "IBR-GFL", "kva": 1000, "xfmr": "YgD", "frt": "Q"}],
                     faults=[{"bus": "834", "type": "3PH", "phases": "abc", "rf": 0, "t_on": 0.2}])},
    {"id": "E3", "code": "ENV", "name": "E3 SG B03, LG 824",
     "desc": "800 kVA SG with YgD at B03. LG fault at 824 on Feeder A: the DER feeds zero-sequence current back through busbar 800 into Feeder A.",
     "scenario": _sc(der=[{"id": "DER1", "bus": "B03", "type": "SG", "kva": 800, "xfmr": "YgD"}],
                     faults=[{"bus": "824", "type": "SLG", "phases": "a", "rf": 0, "t_on": 0.2}])},
    {"id": "C1", "code": "COMM", "name": "C1 Tier I",
     "desc": _COMM_DESC + "Tier I: no communication; every IED sees only its own CT, VT and breaker.",
     "scenario": _sc(der=_COMM_DER, faults=_COMM_FAULT, tier="I")},
    {"id": "C2", "code": "COMM", "name": "C2 Tier II",
     "desc": _COMM_DESC + "Tier II: MMS to the gateway or site RTU, IEC 60870-5-104 to the control centre, state vector back to the relays after up to 18 s.",
     "scenario": _sc(der=_COMM_DER, faults=_COMM_FAULT, tier="II")},
    {"id": "C3", "code": "COMM", "name": "C3 Tier III",
     "desc": _COMM_DESC + "Tier III: Sampled Values, GOOSE, R-GOOSE between relays and DERs, MMS to the control centre, DLMS/COSEM from AMI meters.",
     "scenario": _sc(der=_COMM_DER, faults=_COMM_FAULT, tier="III")},
    {"id": "C4", "code": "COMM", "name": "C4 Oracle",
     "desc": _COMM_DESC + "Oracle: every viewpoint sees the true state of every point with zero latency.",
     "scenario": _sc(der=_COMM_DER, faults=_COMM_FAULT, tier="ORACLE")},
]


# ------------------------------------------------------------------ PoC schemes (poc/cases.json, sr2/matlab/poc)
# Every scheme runs the same relay core (OCR, sr2_dut_ocr); the scheme sets its settings and needs its tier.
# Every scheme runs on Tier III (decision of 30 November 2026), so the comparison has one communication network.
SCHEMES = [{"id": "BASE", "tier": "III"}, {"id": "DS-1", "tier": "III"}, {"id": "DS-2", "tier": "III"},
           {"id": "LUT-1", "tier": "III"}, {"id": "LUT-2", "tier": "III"}]
_TIER_OF = {s["id"]: s["tier"] for s in SCHEMES}
POC_P = os.path.join(ROOT, "poc", "cases.json")
_POC = None


def poc_cases():
    """The 150 static cases of the PoC milestone (poc/cases.json), each with its app scenario
    (scheme BASE); the editor loads one and sets the scheme."""
    global _POC
    if _POC is None:
        _POC = []
        if os.path.exists(POC_P):
            with open(POC_P, encoding="utf-8") as f:
                cases = json.load(f)["cases"]
            keep = ("poc_id", "stratum", "fleet", "pen", "load", "rf", "bus", "ftype")
            for c in cases:
                if str(c.get("poc_id", "")).startswith("PoC"):
                    x = {k: c.get(k) for k in keep}
                    x["scenario"] = poc_scenario(x, "BASE")
                    _POC.append(x)
    return _POC


def poc_scenario(c, scheme, dyn=None):
    """App scenario of one PoC case, the same operating state as sr2/matlab/poc/poc_scenario.m:
    one DER sized as a share of the Feeder A peak load (1,769 kW), SG or GFL behind YgD at the
    candidate bus; ISL@bus is a GFM at 824 (60 %) plus a GFL at the bus (40 %, DYg), islanded from
    t = 0. Fault at 0.2 s (SLG as LG on phase a, 3PH as LLL), run 1.5 s."""
    pen, fleet = c["pen"], c["fleet"]
    der = []
    if pen > 0 and fleet != "none":
        kva = 1769 * pen / 100
        tech, bus = fleet.split("@")
        if tech == "ISL":
            der = [{"id": "DER1", "bus": "824", "type": "IBR-GFM", "kva": round(kva * 0.6), "xfmr": "YgD"},
                   {"id": "DER2", "bus": bus, "type": "IBR-GFL", "kva": round(kva * 0.4), "xfmr": "DYg"}]
        else:
            der = [{"id": "DER1", "bus": bus, "type": "SG" if tech == "SG" else "IBR-GFL", "kva": round(kva), "xfmr": "YgD"}]
    if c["ftype"] == "3PH":
        flt = {"bus": c["bus"], "type": "LLL", "phases": "abc", "rf": c["rf"], "t_on": 0.2}
    else:
        flt = {"bus": c["bus"], "type": "SLG", "phases": "a", "rf": c["rf"], "t_on": 0.2}
    grid = {"mode": "island", "t_island": 0} if fleet.startswith("ISL") else {"mode": "grid"}
    dur = 1.5
    if dyn:                                   # condition change at dyn["t"], fault dyn["delta"] later
        flt["t_on"] = round(dyn["t"] + dyn["delta"], 3)
        dur = round(flt["t_on"] + 1.3, 3)
    sc = _sc(der=der, load={"level": c["load"]}, grid=grid, faults=[flt], relays="OCR", dur=dur, tier=_TIER_OF[scheme])
    sc["relays"]["scheme"] = scheme
    sc["relays"]["case"] = c["poc_id"]
    if dyn:
        sc["relays"]["dynamic"] = {"event": dyn["event"], "t": dyn["t"]}
    return sc


def _poc_preset(pid, case_id, scheme, desc, dur=None, dyn=None, code="PoC"):
    c = next(x for x in poc_cases() if x["poc_id"] == case_id)
    sc = poc_scenario(c, scheme, dyn)
    if dur:                                   # longer run: a late trip beyond the 1.5 s window of the PoC
        sc["sim"]["duration"] = dur
    name = f"{pid} {case_id} {scheme}"
    if dyn:
        name += f" {dyn['event'].replace('_', ' ')} {dyn['delta']:g} s"
    return {"id": pid, "code": code, "name": name, "desc": desc, "scenario": sc}


# Representative set (30 November 2026, all schemes on Tier III): one case per failure mode found in the
# PoC, each with the frozen settings (BASE) and the four adaptive schemes. Then the adaptability set: the
# operating state changes during the run (a DER connects or disconnects at 0.5 s) and the fault follows
# 0.3 s later (before the new settings can be active) or 5 s later (after).
_CASES = [
    ("PoC-140", "PoC-140: no DER, peak load, LG at 834. Reference without DER.", None),
    ("PoC-081", "PoC-081: IBR-GFL 120 % at B03, peak load, LG at 812. BASE trips before the fault (NT).", None),
    ("PoC-011", "PoC-011: island, GFM at 824 and GFL at 840, 120 %, 40 % load, LLL at 834. BASE never clears the fault (F-1B).", None),
    ("PoC-014", "PoC-014: island, GFM at 824 and GFL at 840, 120 %, 40 % load, LLL at 830. BASE never picks up (F-1A).", None),
    ("PoC-017", "PoC-017: IBR-GFL 120 % at 828, peak load, LG at 812 with Rf 50 ohm, run 3.5 s. BASE trips late (F-1C).", 3.5),
    ("PoC-117", "PoC-117: IBR-GFL 120 % at 848, peak load, LG at B04. BASE trips A2 on the healthy Feeder A (F-2).", None),
    ("PoC-061", "PoC-061: SG 120 % at 828, peak load, LG at 834. BASE backup trips before the primary (F-3).", None),
    ("PoC-103", "PoC-103: SG 120 % at 840, peak load, LG at 834. BASE leaves the DER feeding the fault (F-6).", None),
    ("PoC-032", "PoC-032: SG 120 % at 840, peak load, LG at 812. BASE trips downstream of the primary (F-2D only).", None),
]
_SCH = ["BASE", "DS-1", "DS-2", "LUT-1", "LUT-2"]
_DYN = [
    ("PoC-061", "DER_IN", "PoC-061 state: SG 120 % at 828 connects at 0.5 s, peak load, LG at 834."),
    ("PoC-117", "DER_IN", "PoC-117 state: IBR-GFL 120 % at 848 connects at 0.5 s, peak load, LG at B04."),
    ("PoC-103", "DER_OUT", "PoC-103 state: SG 120 % at 840 disconnects at 0.5 s, peak load, LG at 834."),
]
if os.path.exists(os.path.join(ROOT, "poc", "cases.json")):
    PRESETS = []
    for i, (cid, desc, dur) in enumerate(_CASES, 1):
        for q, sch in enumerate(_SCH):
            PRESETS.append(_poc_preset(f"S{i}{'ABCDE'[q]}", cid, sch, desc + f" Scheme {sch}, Tier III.", dur))
    for i, (cid, ev, desc) in enumerate(_DYN, 1):
        n = 0
        for sch in _SCH:
            for dl in ([5.0] if sch == "BASE" else [0.3, 5.0]):
                n += 1
                when = "before the new settings can be active" if dl < 1 else "after the adaptation"
                PRESETS.append(_poc_preset(f"A{i}{n}", cid, sch, desc + f" Fault {dl:g} s after the change, {when}. Scheme {sch}, Tier III.",
                                           dyn={"event": ev, "t": 0.5, "delta": dl}, code="ADAPT"))


def preset_scenario(pid):
    p = next(x for x in PRESETS if x["id"] == pid)
    sc = copy.deepcopy(p["scenario"])
    sc["name"] = p["name"]
    return sc


def scenario_key(sc):
    s = {k: v for k, v in sc.items() if k not in ("name", "engine")}
    s["sim"] = {k: v for k, v in (s.get("sim") or {}).items() if k != "save"}
    s["_fp"] = FP
    return hashlib.sha1(json.dumps(s, sort_keys=True, separators=(",", ":"), default=str).encode()).hexdigest()[:16]


# ------------------------------------------------------------------ MATLAB sessions
class Matlab:
    """Headless MATLAB engine for the runs (one at a time)."""
    def __init__(self):
        self.eng = None
        self.lock = threading.Lock()

    def start(self):
        if self.eng is None:
            import matlab.engine
            print("[SimRELAY 2] Starting MATLAB for the runs...")
            self.eng = matlab.engine.start_matlab("-nodesktop -nosplash")
            self.eng.cd(SR2_M, nargout=0)
            self.eng.sr2_setup(nargout=1)
            wd = os.path.join(CACHE, "matlab_work")
            os.makedirs(wd, exist_ok=True)
            self.eng.eval(f"Simulink.fileGenControl('set','CacheFolder','{wd}','CodeGenFolder','{wd}','createDir',true);", nargout=0)
        return self.eng


RUNNER = Matlab()


class Desktop:
    """The user's MATLAB desktop, shared under the name SimRELAY, for Open code and Simulink."""
    NAME = "SimRELAY"

    def __init__(self):
        self.eng = None
        self.state = "idle"
        self.lock = threading.Lock()

    def connect(self):
        import matlab.engine
        if self.eng is not None:
            try:
                self.eng.eval("1;", nargout=0)
                return self.eng
            except Exception:
                self.eng = None
        if self.NAME in matlab.engine.find_matlab():
            self.eng = matlab.engine.connect_matlab(self.NAME)
            return self.eng
        return None

    def run(self, fn):
        """Run fn(engine) in the desktop session, starting MATLAB desktop first when needed."""
        def work():
            with self.lock:
                try:
                    eng = self.connect()
                    if eng is None:
                        self.state = "starting"
                        exe = matlab_exe()
                        cmd = f"matlab.engine.shareEngine('{self.NAME}'); cd('{SR2_M}'); sr2_setup();"
                        subprocess.Popen([exe, "-r", cmd], cwd=ROOT)
                        for _ in range(240):
                            time.sleep(1)
                            eng = self.connect()
                            if eng is not None:
                                break
                    if eng is None:
                        self.state = "failed"
                        return
                    self.state = "busy"
                    eng.eval(f"cd('{SR2_M}'); sr2_setup();", nargout=0)
                    fn(eng)
                    self.state = "idle"
                except Exception:
                    traceback.print_exc()
                    self.state = "failed"
        threading.Thread(target=work, daemon=True).start()


DESKTOP = Desktop()


def matlab_exe():
    exe = shutil.which("matlab")
    if exe:
        return exe
    for v in ("R2024b", "R2024a"):
        p = rf"C:\Program Files\MATLAB\{v}\bin\matlab.exe"
        if os.path.exists(p):
            return p
    return "matlab"


try:
    import importlib.util
    MATLAB_AVAILABLE = importlib.util.find_spec("matlab.engine") is not None
except Exception:
    MATLAB_AVAILABLE = False


def ensure_topology():
    if os.path.exists(TOPO_P):
        return
    print("[SimRELAY 2] Writing the network description with MATLAB (first start)...")
    subprocess.run([matlab_exe(), "-batch", f"cd('{SR2_M}'); sr2_setup(); sr2_export_app();"], cwd=ROOT, check=True)


def read_json(p):
    with open(p, encoding="utf-8") as f:
        return json.load(f)


# ------------------------------------------------------------------ runs
KEY_LOCKS: "dict[str, threading.Lock]" = {}
KEY_LOCKS_LOCK = threading.Lock()


def _key_lock(key):
    with KEY_LOCKS_LOCK:
        return KEY_LOCKS.setdefault(key, threading.Lock())


def get_result(sc):
    """result.json bytes of a scenario; MATLAB runs it only when it is not stored yet."""
    key = scenario_key(sc)
    folder = os.path.join(RUN_CACHE, key)
    res_p = os.path.join(folder, "result.json")
    with _key_lock(key):
        if not os.path.exists(res_p):
            if not MATLAB_AVAILABLE:
                raise RuntimeError("The MATLAB Engine API for Python is not installed in this Python environment.")
            os.makedirs(folder, exist_ok=True)
            scp = os.path.join(folder, "scenario.json")
            with open(scp, "w", encoding="utf-8") as f:
                json.dump(sc, f)
            t0 = time.time()
            with RUNNER.lock:
                eng = RUNNER.start()
                eng.sr2_app_run(scp, folder, key, nargout=1)
            j = read_json(res_p)
            j["events_scada"] = scada_alarms(j)
            j["scenario"] = sc
            with open(res_p + ".tmp", "w", encoding="utf-8") as f:
                json.dump(j, f, allow_nan=False)
            os.replace(res_p + ".tmp", res_p)
            print(f"[SimRELAY 2] Simulated {sc.get('name') or key} in MATLAB in {time.time() - t0:.1f} s ({key}).")
        with open(res_p, "rb") as f:
            return f.read()


def read_result(key):
    p = os.path.join(RUN_CACHE, key, "result.json")
    if os.path.exists(p):
        with open(p, "rb") as f:
            return f.read()
    rd = camp1.STORE.folder(key)                  # SimRELAY 1 campaign run (batch POU1)
    if rd:
        j = camp1.read_json(os.path.join(rd, "result.json.gz"))
        cp = os.path.join(rd, "cfg.json.gz")
        cfg = camp1.read_json(cp) if os.path.exists(cp) else None
        return json.dumps(sr1_adapt(j, key, cfg), allow_nan=False, default=str).encode()
    return None


# Labels of the SimRELAY 1 runs under the present Fault Hunter rules (poc_hunter.m), without simulating
# again: F-1 gets its subcode from the text of the SimRELAY 1 finding, and a sympathetic trip of a relay
# downstream of the primary becomes F-2D (information only). Relays of SimRELAY 1 and 2 are the same.
_DOWN = {"A1": {"A2", "A3", "L1"}, "A2": {"A3"}}


def sr1_relabel(findings, primary):
    out = []
    for f in findings or []:
        f = dict(f)
        t = (f.get("title") or "") + " | " + (f.get("text") or "")
        if f["code"] == "F-1":
            if "partly blinded" in t or "trip delayed" in t:
                f["sub"] = "F-1C"
            elif "nearly blinded" in t:
                f["sub"] = "F-1B"
            elif "blinded to fault" in t or "did not detect" in t:
                f["sub"] = "F-1A"
            elif "No relay tripped" in t and (f.get("evidence") or {}).get("picked"):
                f["sub"] = "F-1B"
        elif f["code"] == "F-2" and f.get("ied") in _DOWN.get(primary or "", set()):
            f["code"] = "F-2D"
        out.append(f)
    return out


def sr1_counts(findings):
    c = {}
    for f in findings:
        if f["code"] == "F-2D":
            continue
        k = f.get("sub") or f["code"]
        c[k] = c.get(k, 0) + 1
    return c


_POU1 = {"sig": None, "counts": {}}


def pou1_counts(campaign):
    """run_id -> outcome counts of a campaign under the present rules (read once per change of results.jsonl)."""
    p = os.path.join(camp1.CAMPAIGNS, campaign, "results.jsonl")
    sig = (p, os.path.getmtime(p)) if os.path.exists(p) else None
    if sig != _POU1["sig"]:
        cnt = {}
        if sig:
            with open(p, encoding="utf-8") as f:
                for line in f:
                    try:
                        r = json.loads(line)
                    except Exception:
                        continue
                    cnt[r["run_id"]] = sr1_counts(sr1_relabel(r.get("findings"), r.get("primary")))
        _POU1.update(sig=sig, counts=cnt)
    return _POU1["counts"]


def sr1_adapt(j, key, cfg=None):
    """A SimRELAY 1 campaign run (24.9 kV, 60 Hz, Fault Hunter of SimRELAY 1) in the fields the SimRELAY 2 app reads."""
    j["id"] = key
    h = j.get("hunter") or {}
    pri = ((h.get("faults") or [{}])[0]).get("primary")
    fs = h["findings"] = sr1_relabel(h.get("findings"), pri)
    h["codes"] = sorted({f["code"] for f in fs if f["code"] != "F-2D"})
    h["sub"] = sorted({f["sub"] for f in fs if f.get("sub")})
    h["info"] = ["F-2D"] if any(f["code"] == "F-2D" for f in fs) else []
    h.setdefault("faults", [])
    j["hunter"] = h
    S = {x["id"]: x.get("s") or {} for x in (cfg or {}).get("ieds") or []}
    for d in j.get("ied") or []:                   # frozen settings of the run (cfg.json.gz), one group
        d.setdefault("dut", None)
        s = S.get(d["id"])
        d["settings"] = [{"t": 0, "group": "BASE", "curve": "IEC_SI", "51P_pu": s.get("p51"), "51P_tms": s.get("tp"),
                          "50P_pu": s.get("p50"), "51N_pu": s.get("n51"), "51N_tms": s.get("tn"), "50N_pu": s.get("n50")}] if s else []
    sc = j.setdefault("scenario", {})
    sc["comm"] = {"tier": "I"}                       # SimRELAY 1: every relay sees its own CT and VT only
    j.setdefault("relay_out", [])
    j.setdefault("goose", [])
    j.setdefault("links", [])
    j.setdefault("adapt", None)
    j["notes"] = (j.get("notes") or []) + ["SimRELAY 1 run of the PoU campaign: IEEE 34 at 24.9 kV, 60 Hz. Labels of the SimRELAY 1 Fault Hunter with the present rules: F-1 subcodes, F-2D for trips downstream of the primary."]
    j["batch"] = "POU1"
    return j


def preset_ready(pid):
    return os.path.exists(os.path.join(RUN_CACHE, scenario_key(preset_scenario(pid)), "result.json"))


def scada_alarms(j):
    """Alarms that reach the operator screen: relay records and bus voltage states (SimRELAY 1 rules)."""
    al = []
    for e in j.get("events_relay") or []:
        if e["type"] in ("TRIP", "52B", "DTT"):
            al.append({"t": e["t"], "id": e["id"], "sev": "hi", "text": e["text"]})
        elif e["type"] == "PICKUP":
            al.append({"t": e["t"], "id": e["id"], "sev": "lo", "text": e["text"]})
        elif e["type"] == "ALARM":
            al.append({"t": e["t"], "id": e["id"], "sev": "mid", "text": e["text"]})
    t = j["t"]
    for i, b in enumerate(j["buses"]):
        state = None
        for k in range(len(t)):
            vals = [v for v in j["Vpu"][k][i] if v is not None]
            vv = min(vals) if vals else 1.0
            s = "dead" if vv < 0.05 else "uv" if vv < 0.90 else "ov" if vv > 1.10 else None
            if s != state:
                if s == "uv":
                    al.append({"t": t[k], "id": b, "sev": "mid", "text": f"Bus {b} UNDERVOLTAGE {vv:.2f} pu"})
                elif s == "dead":
                    al.append({"t": t[k], "id": b, "sev": "mid", "text": f"Bus {b} LOSS OF VOLTAGE"})
                elif s == "ov":
                    al.append({"t": t[k], "id": b, "sev": "mid", "text": f"Bus {b} OVERVOLTAGE {vv:.2f} pu"})
                elif state in ("uv", "dead", "ov"):
                    al.append({"t": t[k], "id": b, "sev": "ok", "text": f"Bus {b} voltage restored to normal"})
                state = s
    for e in j.get("events_sim") or []:
        if e["type"] == "DER_TRIP":
            al.append({"t": e["t"], "id": e["id"], "sev": "mid", "text": f"{e['id']} OFFLINE (DER communication status)"})
    return sorted(al, key=lambda e: e["t"])


# ------------------------------------------------------------------ waveforms (display only)
class Wave:
    """Phasor series of a stored run (written by MATLAB), for the oscilloscope and phasor views."""
    def __init__(self, folder):
        import scipy.io
        m = scipy.io.loadmat(os.path.join(folder, "wave.mat"), squeeze_me=False)
        meta = read_json(os.path.join(folder, "wave.json"))
        self.t = np.asarray(m["t"]).ravel()
        self.V = np.asarray(m["V"])
        self.Ib = np.asarray(m["Ib"])
        self.Ider = np.asarray(m["Ider"]).reshape(len(self.t), -1, 3)
        self.Ifault = np.asarray(m["Ifault"]).reshape(len(self.t), -1, 3)
        self.relay_Vmeas = np.asarray(m["relay_Vmeas"]).reshape(len(self.t), -1, 3)
        self.freq_t = np.asarray(m["freq_t"]).ravel()
        self.bus_sel = np.asarray(m["bus_sel"]).astype(int)
        self.dt, self.f0 = float(meta["dt"]), float(meta["f0"])
        tau = meta.get("tau_dc", [0.01])
        self.tau_dc = tau if isinstance(tau, list) else [tau]
        lst = lambda x: x if isinstance(x, list) else [x]
        self.bus_index = {b: i for i, b in enumerate(lst(meta["bus_ids"]))}
        self.br_index = {b: i for i, b in enumerate(lst(meta["br_ids"]))}
        self.ied_ids = lst(meta["ied_ids"])
        self.ied_br = [int(x) for x in lst(meta["ied_br"])]
        self.der_ids = lst(meta.get("der_ids") or [])


class WaveNPZ(Wave):
    """Phasor series of a SimRELAY 1 campaign run (wave.npz and its index wave.json)."""
    def __init__(self, folder):
        m = np.load(os.path.join(folder, "wave.npz"))
        meta = read_json(os.path.join(folder, "wave.json"))
        self.t = np.asarray(m["t"]).ravel()
        self.V, self.Ib = m["V"], m["Ib"]
        self.Ider = m["Ider"].reshape(len(self.t), -1, 3)
        self.Ifault = m["Ifault"].reshape(len(self.t), -1, 3)
        self.relay_Vmeas = m["relay_Vmeas"].reshape(len(self.t), -1, 3)
        self.freq_t = np.asarray(m["freq_t"]).ravel()
        self.bus_sel = np.asarray(m["bus_sel"]).astype(int)
        self.dt, self.f0 = float(meta["dt"]), float(meta["f0"])
        self.tau_dc = meta.get("tau_dc") or [0.01]
        self.bus_index, self.br_index = meta["bus_index"], meta["br_index"]
        self.ied_ids, self.ied_br = meta["ied_ids"], [int(x) for x in meta["ied_br"]]
        self.der_ids = meta.get("der_ids") or []


WAVES: "OrderedDict[str, Wave]" = OrderedDict()
WAVE_LOCK = threading.Lock()


def get_wave(key):
    with WAVE_LOCK:
        if key in WAVES:
            WAVES.move_to_end(key)
            return WAVES[key]
    folder = os.path.join(RUN_CACHE, key)
    if os.path.exists(os.path.join(folder, "wave.mat")):
        w = Wave(folder)
    else:
        rd = camp1.STORE.folder(key)
        if not rd or not os.path.exists(os.path.join(rd, "wave.npz")):
            return None
        w = WaveNPZ(rd)
    with WAVE_LOCK:
        WAVES[key] = w
        while len(WAVES) > 12:
            WAVES.popitem(last=False)
    return w


def _series(src, sig):
    kind, ident, q = sig.split(":")
    if kind == "bus":
        i = src.bus_index[ident]
        P = np.zeros((len(src.t), 3), complex)
        for k in range(3):
            j = src.bus_sel[i, k]
            if j >= 0:
                P[:, k] = src.V[:, j]
        return P, "kV", 1e-3, False
    if kind == "br":
        bi = src.br_index[ident]
        return src.Ib[:, bi * 3: bi * 3 + 3].astype(complex), "A", 1.0, True
    if kind == "ied":
        j = src.ied_ids.index(ident)
        if q == "V":
            return src.relay_Vmeas[:, j].astype(complex), "kV", 1e-3, False
        br = src.ied_br[j]
        return src.Ib[:, br * 3: br * 3 + 3].astype(complex), "A", 1.0, True
    if kind == "der":
        return src.Ider[:, src.der_ids.index(ident)].astype(complex), "A", 1.0, True
    if kind == "fault":
        return src.Ifault[:, int(ident[1:]) - 1].astype(complex), "A", 1.0, True
    raise ValueError(sig)


def _seq(v):
    a = np.exp(2j * np.pi / 3)
    return np.array([[1, 1, 1], [1, a, a * a], [1, a * a, a]]) @ v / 3


def waveform(src, sig, mode="inst", spc=64):
    """Instantaneous waveform rebuilt from the phasor series for display (with a current DC offset)."""
    P, unit, scale, is_i = _series(src, sig)
    dt = src.dt
    if mode in ("rms", "seq"):
        step = max(int(round(SCADA_DT / dt / 2)), 1)
        ks = np.arange(0, len(src.t), step)
        if mode == "rms":
            return {"unit": unit, "mode": "rms", "t": np.round(src.t[ks], 5).tolist(),
                    "ch": [np.round(np.abs(P[ks, k]) * scale, 3).tolist() for k in range(3)]}
        S = np.array([_seq(P[k]) for k in ks])
        return {"unit": unit, "mode": "seq", "t": np.round(src.t[ks], 5).tolist(),
                "ch": [np.round(np.abs(S[:, k]) * scale, 3).tolist() for k in (1, 2, 0)], "labels": ["1 (pos)", "2 (neg)", "0 (zero)"]}
    fs = src.f0 * spc
    ts = np.arange(0, src.t[-1], 1.0 / fs)
    kidx = np.minimum(((ts - src.t[0]) / dt).astype(int), len(src.t) - 1)
    theta = 2 * np.pi * np.cumsum(src.freq_t.astype(float)) * dt
    th = np.interp(ts, src.t, theta)
    w = np.sqrt(2) * np.exp(1j * th)
    out = []
    for k in range(3):
        y = np.real(P[kidx, k] * w)
        if is_i:
            dP = np.diff(P[:, k], prepend=P[0, k])
            prev = np.abs(np.concatenate([[P[0, k]], P[:-1, k]]))
            big = np.where((np.abs(dP) > 0.02 * (np.max(np.abs(P[:, k])) + 1e-9)) & (np.abs(P[:, k]) > 1.05 * prev))[0]
            tau = max([x for x in src.tau_dc if x] or [0.01])
            for kk in big:
                t0 = src.t[kk]
                di = np.real(dP[kk] * np.sqrt(2) * np.exp(1j * theta[kk]))
                msk = ts >= t0
                y[msk] -= di * np.exp(-(ts[msk] - t0) / tau)
        out.append(np.round(y * scale, 3).tolist())
    return {"unit": unit, "mode": "inst", "fs": fs, "t0": 0.0, "ch": out}


def phasor_series(src, sig):
    P, unit, scale, _ = _series(src, sig)
    step = max(int(round(0.01 / src.dt / 2)), 1)
    ks = np.arange(0, len(src.t), step)
    theta = 2 * np.pi * np.cumsum(src.freq_t.astype(float)) * src.dt
    Q = P[ks] * scale
    return {"unit": unit, "mode": "phasor", "t": np.round(src.t[ks], 5).tolist(),
            "re": [np.round(Q[:, k].real, 4).tolist() for k in range(3)],
            "im": [np.round(Q[:, k].imag, 4).tolist() for k in range(3)],
            "th": np.round(np.mod(theta[ks], 2 * np.pi), 5).tolist()}


# ------------------------------------------------------------------ run catalogue and annotations
NOTES_P = os.path.join(CACHE, "sr2_annotations.json")
INDEX_P = os.path.join(CACHE, "sr2_index.json")
LABELS_LOCK = threading.Lock()


def _preset_keys():
    return {scenario_key(preset_scenario(p["id"])): p for p in PRESETS}


def _write_json(path, obj):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path + ".tmp", "w", encoding="utf-8") as f:
        json.dump(obj, f, indent=1)
    os.replace(path + ".tmp", path)


def run_meta(key, pkeys):
    folder = os.path.join(RUN_CACHE, key)
    meta_p = os.path.join(folder, "meta.json")
    if os.path.exists(meta_p):
        return read_json(meta_p)
    j = read_json(os.path.join(folder, "result.json"))
    sc = j.get("scenario") or {}
    pre = pkeys.get(key)
    rel = sc.get("relays") or {}
    meta = {
        "key": key, "source": "preset" if pre else "custom", "preset": pre["id"] if pre else None,
        "code": pre["code"] if pre else None, "name": pre["name"] if pre else (sc.get("name") or "Custom scenario"),
        "desc": pre["desc"] if pre else "", "engine": "matlab",
        "created": time.strftime("%Y-%m-%d %H:%M", time.localtime(os.path.getmtime(os.path.join(folder, "result.json")))),
        "der": [{"type": u.get("type"), "bus": u.get("bus"), "kva": u.get("kva")} for u in (sc.get("der") or {}).get("units", [])],
        "grid": (sc.get("grid") or {}).get("mode", "grid"),
        "load": LOAD_LABEL.get((sc.get("load") or {}).get("level"), (sc.get("load") or {}).get("level")),
        "faults": [{"type": f.get("type"), "phases": f.get("phases"), "at": f.get("bus") or f.get("line"), "rf": f.get("rf", 0)} for f in sc.get("faults", [])],
        "relay": rel.get("default", "PROBE"), "relay_overrides": rel.get("classes") or {},
        "tier": (sc.get("comm") or {}).get("tier", "ORACLE"),
        "scheme": rel.get("scheme"), "case": rel.get("case"),
        "counts": {}, "dependability": None, "security": None,
    }
    hu = j.get("hunter") or {}                   # Fault Hunter of the OCR runs (poc_hunter)
    aslist = lambda x: x if isinstance(x, list) else ([x] if x else [])   # MATLAB writes one item without a list
    for f in aslist(hu.get("findings")):
        if f["code"] == "F-2D":                   # trip downstream of the primary: information, not an outcome
            continue
        c = f.get("sub") or f["code"]            # F-1 is shown by its subcode F-1A, F-1B or F-1C
        meta["counts"][c] = meta["counts"].get(c, 0) + 1
    for c in aslist(hu.get("codes")):
        if not any(k == c or k.startswith(c) for k in meta["counts"]):
            meta["counts"][c] = 1
    meta["dependability"], meta["security"] = hu.get("dependability"), hu.get("security")
    _write_json(meta_p, meta)
    return meta


def load_annotations():
    with LABELS_LOCK:
        ann = read_json(NOTES_P) if os.path.exists(NOTES_P) else {}
        new = {k: {"labels": [f"PRE-{p['id']}"], "notes": p["name"]} for k, p in _preset_keys().items() if k not in ann}
        if new or not os.path.exists(NOTES_P):       # presets added later get their label too
            ann.update(new)
            _write_json(NOTES_P, ann)
        return ann


def save_annotation(key, labels=None, notes=None):
    ann = load_annotations()
    with LABELS_LOCK:
        cur = ann.get(key) or {"labels": [], "notes": ""}
        if labels is not None:
            clean = []
            for x in labels:
                x = str(x).strip()[:60]
                if x and x not in clean:
                    clean.append(x)
            cur["labels"] = clean
        if notes is not None:
            cur["notes"] = str(notes).strip()[:300]
        ann[key] = cur
        _write_json(NOTES_P, ann)
        return cur


# Batches of the catalogue: the app runs of this version and the campaign folders. Only the batches the
# viewer ticks are loaded (POU1 alone has 5,247 runs).
BATCHES = [{"id": "DEMO1", "app": True},
           {"id": "POU1", "campaign": "PoU-TA-Proteksi-Adaptif"},
           {"id": "POU2", "campaign": "PoU-2"}]


_LOAD_PCT1 = {"Minimum (day)": "40%", "Medium": "70%", "Peak (night)": "100%"}


def batch_sizes():
    out = {}
    for b in BATCHES:
        if b.get("app"):
            out[b["id"]] = len(os.listdir(RUN_CACHE)) if os.path.isdir(RUN_CACHE) else 0
        else:
            p = os.path.join(camp1.CAMPAIGNS, b["campaign"], "results.jsonl")
            out[b["id"]] = sum(1 for _ in open(p, encoding="utf-8")) if os.path.exists(p) else 0
    return out


def catalogue(batches=("DEMO1",)):
    pkeys = _preset_keys()
    ann = load_annotations()
    runs = []
    for b in BATCHES:                             # campaign batches (SimRELAY 1 store)
        if b["id"] in batches and b.get("campaign"):
            cnt = pou1_counts(b["campaign"])
            for m in camp1.STORE.catalogue_rows():
                if m["campaign"] != b["campaign"]:
                    continue
                m["counts"] = cnt.get(m["run_id"], m["counts"])
                a = ann.get(m["key"]) or {}
                m.update({"batch": b["id"], "scheme": "BASE", "tier": "I", "labels": a.get("labels", []), "notes": a.get("notes", ""),
                          "load": _LOAD_PCT1.get(m["load"], m["load"])})
                runs.append(m)
    runs.sort(key=lambda m: m["run_id"])
    if "DEMO1" not in batches:
        return {"runs": runs, "batches": batch_sizes()}
    camp_runs, runs = runs, []
    if os.path.isdir(RUN_CACHE):
        for key in os.listdir(RUN_CACHE):
            if os.path.exists(os.path.join(RUN_CACHE, key, "result.json")):
                try:
                    runs.append(dict(run_meta(key, pkeys)))
                except Exception:
                    traceback.print_exc()
    with LABELS_LOCK:
        idx = read_json(INDEX_P) if os.path.exists(INDEX_P) else {}
        n = max(idx.values(), default=0)
        for m in sorted([m for m in runs if m["key"] not in idx], key=lambda m: m["created"]):
            n += 1
            idx[m["key"]] = n
        _write_json(INDEX_P, idx)
    for m in runs:
        a = ann.get(m["key"]) or {}
        m["run_no"] = idx[m["key"]]
        m["run_id"] = f"{idx[m['key']]:04d}"
        m["labels"] = a.get("labels", [])
        m["notes"] = a.get("notes", "")
        m["batch"] = "DEMO1"
    runs.sort(key=lambda m: m["run_no"], reverse=True)
    return {"runs": runs + camp_runs, "batches": batch_sizes()}


def reveal(key):
    folder = os.path.join(RUN_CACHE, key)
    if not os.path.isdir(folder):
        folder = camp1.STORE.folder(key) or folder
    if not os.path.isdir(folder):
        raise FileNotFoundError("The folder of this run does not exist any more.")
    os.startfile(folder) if sys.platform.startswith("win") else subprocess.Popen(["xdg-open", folder])
    return folder


def init_payload():
    T = read_json(TOPO_P)
    duts = read_json(DUT_P)["devices"]
    settings = {d["id"]: {"vbase": None, "dut": "PROBE"} for d in T["ieds"]}
    return {"topology": T, "settings": settings, "coord_log": [], "presets": PRESETS,
            "der_buses": T["der_buses"], "fault_buses": T["fault_buses"], "fault_lines": [],
            "curves": {}, "classes": {k: v["name"] for k, v in duts.items()}, "devices": duts,
            "codes": {}, "ready": {p["id"]: preset_ready(p["id"]) for p in PRESETS},
            "poc_cases": poc_cases(), "schemes": SCHEMES,
            "matlab_available": MATLAB_AVAILABLE, "version": "SimRELAY 2 (20 kV, 50 Hz)"}


def precompute_all():
    for p in PRESETS:
        if not preset_ready(p["id"]):
            try:
                get_result(preset_scenario(p["id"]))
            except Exception:
                traceback.print_exc()


# ------------------------------------------------------------------ HTTP
class Handler(SimpleHTTPRequestHandler):
    def __init__(self, *a, **kw):
        super().__init__(*a, directory=os.path.join(ROOT, "web"), **kw)

    def log_message(self, fmt, *args):
        if args and "/api/" in str(args[0]):
            sys.stderr.write("[api] " + (fmt % args) + "\n")

    def end_headers(self):
        if not self.path.startswith("/api/"):
            self.send_header("Cache-Control", "no-store")
        super().end_headers()

    def _bytes(self, body, code=200):
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(body)

    def _json(self, obj, code=200):
        self._bytes(json.dumps(obj, allow_nan=False, default=str).encode(), code)

    def do_GET(self):
        u = urlparse(self.path)
        q = parse_qs(u.query)
        try:
            if u.path == "/api/init":
                return self._json(init_payload())
            if u.path == "/api/status":
                return self._json({"ready": {p["id"]: preset_ready(p["id"]) for p in PRESETS},
                                   "matlab_available": MATLAB_AVAILABLE, "desktop": DESKTOP.state})
            if u.path == "/api/preset":
                return self._bytes(get_result(preset_scenario(q["id"][0])))
            if u.path == "/api/wave":
                src = get_wave(q["id"][0])
                if src is None:
                    return self._json({"error": "Run data not found. Please run the scenario again."}, 404)
                sig, mode = q["sig"][0], q.get("mode", ["inst"])[0]
                return self._json(phasor_series(src, sig) if mode == "phasor" else waveform(src, sig, mode))
            if u.path == "/api/catalog":
                bs = [x for x in q.get("batches", ["DEMO1"])[0].split(",") if x]
                return self._json(catalogue(bs))
            if u.path == "/api/result":
                key = q["key"][0]
                if not all(c in "0123456789abcdef" for c in key):
                    return self._json({"error": "invalid key"}, 400)
                body = read_result(key)
                return self._bytes(body) if body else self._json({"error": "This run is no longer stored."}, 404)
            if u.path == "/api/simulink/last":
                return self._json({"key": None})
        except Exception as e:
            traceback.print_exc()
            return self._json({"error": f"{type(e).__name__}: {e}"}, 500)
        return super().do_GET()

    def do_POST(self):
        u = urlparse(self.path)
        n = int(self.headers.get("Content-Length", 0))
        body = json.loads(self.rfile.read(n) or b"{}")
        local = self.client_address[0] in ("127.0.0.1", "::1")
        try:
            if u.path == "/api/run":
                body.pop("engine", None)
                return self._bytes(get_result(body))
            if u.path == "/api/matlab/edit":
                if not local:
                    return self._json({"error": "Code can only be opened from this computer."}, 403)
                dev = read_json(DUT_P)["devices"].get(str(body.get("device", "")))
                if not dev or not dev.get("file"):
                    return self._json({"error": "This device has no code file."}, 404)
                files = [dev["file"]] + dev.get("uses", [])
                paths = [os.path.join(ROOT, f) for f in files]
                DESKTOP.run(lambda eng: [eng.edit(p, nargout=0) for p in reversed(paths)])
                return self._json({"ok": True, "state": DESKTOP.state, "file": dev["file"]})
            if u.path == "/api/simulink/open":
                if not local:
                    return self._json({"error": "Simulink can only be opened from this computer."}, 403)
                key = body.pop("_run_key", None)
                sc = {k: v for k, v in body.items() if k != "engine"}
                if key and all(c in "0123456789abcdef" for c in str(key)):
                    p = os.path.join(RUN_CACHE, key, "scenario.json")
                    if os.path.exists(p):
                        sc = read_json(p)
                os.makedirs(CACHE, exist_ok=True)
                scp = os.path.join(CACHE, "simulink_scenario.json")
                with open(scp, "w", encoding="utf-8") as f:
                    json.dump(sc, f)
                DESKTOP.run(lambda eng: eng.sr2_app_run(scp, "", "", "open", nargout=1))
                return self._json({"ok": True, "state": DESKTOP.state, "slx": "sr2_model (built in MATLAB)", "built": True})
            if u.path == "/api/reveal":
                key = str(body.get("key", ""))
                if not key or not all(c in "0123456789abcdef" for c in key) or not local:
                    return self._json({"error": "invalid request"}, 400)
                return self._json({"ok": True, "folder": reveal(key)})
            if u.path == "/api/labels":
                key = str(body["key"])
                if not all(c in "0123456789abcdef" for c in key):
                    return self._json({"error": "invalid key"}, 400)
                return self._json(save_annotation(key, body.get("labels"), body.get("notes")))
        except Exception as e:
            traceback.print_exc()
            return self._json({"error": f"{type(e).__name__}: {e}"}, 500)
        self._json({"error": "unknown"}, 404)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--port", type=int, default=8034)
    ap.add_argument("--host", default="127.0.0.1")
    ap.add_argument("--no-browser", action="store_true")
    ap.add_argument("--precompute", action="store_true", help="simulate every preset in MATLAB and exit")
    a = ap.parse_args()
    ensure_topology()
    if a.precompute:
        precompute_all()
        return
    srv = ThreadingHTTPServer((a.host, a.port), Handler)
    url = f"http://{a.host}:{a.port}"
    print(f"[SimRELAY 2] {url}")
    if MATLAB_AVAILABLE:
        threading.Thread(target=precompute_all, daemon=True).start()
    if not a.no_browser:
        threading.Timer(0.8, lambda: webbrowser.open(url)).start()
    try:
        srv.serve_forever()
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()
