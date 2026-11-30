"""Run the DEMO1 batch (the presets of server.py: S1A to S9E static, A11 to A39 condition changes) in
MATLAB with a pool of workers, then make the runs ready for the web app.

    python demo_run.py                 every preset that has no stored run yet, 2 workers
    python demo_run.py --workers 1     one worker (laptops with 8 GB of RAM)
    python demo_run.py --only S1A,A13  a few presets
    python demo_run.py --list          the presets and whether each one is stored

The runs go to cache/sr2runs/<key>, the same folders the server uses, so the catalogue shows them as
DEMO1. The key holds the fingerprint of every .m file of sr2/matlab: after any change of that code the
stored runs no longer match and this script runs them again. The runner sr2_batch_app.m sits in
sr2/batch, outside that fingerprint.
"""
import argparse, json, os, subprocess, sys, time
os.environ.setdefault("OPENBLAS_NUM_THREADS", "1")
ROOT = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, ROOT)
import server  # noqa: E402

MATLAB = os.environ.get("SR2_MATLAB", r"C:\Program Files\MATLAB\R2024b\bin\matlab.exe")


def plan(only):
    rows = []
    for p in server.PRESETS:
        if only and p["id"] not in only:
            continue
        sc = server.preset_scenario(p["id"]); key = server.scenario_key(sc)
        d = os.path.join(server.RUN_CACHE, key)
        done = os.path.exists(os.path.join(d, "result.json"))
        rows.append({"id": p["id"], "key": key, "dir": d.replace("\\", "/"), "T": sc["sim"]["duration"], "done": done, "sc": sc})
    return rows


def finalize():
    """SCADA alarms and the scenario of the app in every new result, then run numbers in preset order."""
    idx = {}
    for i, p in enumerate(server.PRESETS, 1):
        sc = server.preset_scenario(p["id"]); key = server.scenario_key(sc)
        rp = os.path.join(server.RUN_CACHE, key, "result.json")
        idx[key] = i
        if not os.path.exists(rp):
            continue
        j = server.read_json(rp)
        if j.get("_fin"):
            continue
        j["events_scada"] = server.scada_alarms(j); j["scenario"] = sc; j["_fin"] = 1
        with open(rp + ".tmp", "w", encoding="utf-8") as f:
            json.dump(j, f, allow_nan=False)
        os.replace(rp + ".tmp", rp)
    old = server.read_json(server.INDEX_P) if os.path.exists(server.INDEX_P) else {}
    n = len(server.PRESETS)
    for k in old:                          # runs that are not presets keep a number after the presets
        if k not in idx:
            n += 1; idx[k] = n
    server._write_json(server.INDEX_P, idx)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--workers", type=int, default=2)
    ap.add_argument("--only", default="")
    ap.add_argument("--list", action="store_true")
    a = ap.parse_args()
    only = {x.strip() for x in a.only.split(",") if x.strip()}
    rows = plan(only)
    if a.list:
        for r in rows:
            print(f"{r['id']:5s} {'stored' if r['done'] else 'missing':8s} {r['T']:4.1f} s  {r['key']}")
        return
    todo = [r for r in rows if not r["done"]]
    print(f"[demo] {len(rows)} presets, {len(todo)} to run, fingerprint {server.FP}")
    if todo:
        for r in todo:
            os.makedirs(r["dir"], exist_ok=True)
            with open(os.path.join(r["dir"], "scenario.json"), "w", encoding="utf-8") as f:
                json.dump(r["sc"], f)
        todo.sort(key=lambda r: -r["T"])  # long runs first, so the workers finish together
        man = os.path.join(server.CACHE, "demo_manifest.json")
        with open(man, "w") as f:
            json.dump([{k: r[k] for k in ("id", "key", "dir")} for r in todo], f)
        t0 = time.time()
        cmd = [MATLAB, "-batch", f"cd('{os.path.join(ROOT, 'sr2', 'matlab').replace(os.sep, '/')}'); "
               f"addpath('{os.path.join(ROOT, 'sr2', 'batch').replace(os.sep, '/')}'); sr2_batch_app('{man.replace(os.sep, '/')}', {a.workers})"]
        subprocess.run(cmd, check=False)
        print(f"[demo] MATLAB finished in {(time.time() - t0) / 60:.1f} min")
    finalize()
    left = [r["id"] for r in plan(only) if not r["done"]]
    print("[demo] all presets stored" if not left else f"[demo] still missing: {', '.join(left)} (run the script again)")


if __name__ == "__main__":
    main()
