#!/usr/bin/env python3
"""IEEE 123 official-node imbalance subset (load S66c): OpenDSS vs this library.

Second ②③ E1 subset for M1a, after the balanced four-bus subset
{150, 150r, 149, 1} in `check_ieee123_subset.py`. This one carries a real
unbalanced source: the official single-phase spot load `S66c` (75 kW + j35 kvar,
Wye, Model=1, phase 3 at bus 66) at the end of its official upstream chain.

Selection rule (chosen by official properties and load size, not by VUF): among the official
IEEE 123 single-phase spot loads (`Phases=1`), take Wye, Model=1 (constant
power, the model this kernel solves), bus carrying all three phases, and an
upstream chain whose branches are all three-phase lines / the three-phase
regulator `reg1a` (no single-phase regulator bank, no 1/2-phase line). The
largest such load is S66c (75 kW); its chain has 17 official branches and 18
official buses. Every other line / load / transformer / capacitor / regcontrol
is disabled on the OpenDSS side; the MoonBit side builds exactly the same
18-bus network from the JSON this script dumps. No official data file is
changed (the case-insensitive filename alias is staged in a temp dir).

What is compared (tolerance 1e-3, unchanged from the balanced subset):
  * per-bus, per-node voltage (pu),
  * per-line, per-conductor current (pu),
  * per-line zero-sequence current I0 = (Ia + Ib + Ic)/3 (pu, magnitude+angle),
  * per-bus VUF = |V2|/|V1| * 100 (%).

Every Text.Command goes through run(): a failing command prints the command text
and exits 1. `--dump-only` writes opendss.json and stops (regenerate the MoonBit
case with `python scripts/gen_ieee123_imbalance.py`).
"""

from __future__ import annotations

import atexit
import cmath
import json
import math
import pathlib
import shutil
import subprocess
import sys
import tempfile

import opendssdirect as dss

ROOT = pathlib.Path(__file__).resolve().parents[1]
MASTER = ROOT / "cases" / "ieee123" / "IEEE123Master.dss"
OUTDIR = ROOT / "docs" / "evidence" / "2026-12-16-ieee123-imbalance"
OPEN_DSS_JSON = OUTDIR / "opendss.json"
MOONBIT_JSON = OUTDIR / "moonbit.json"
TOL_PU = 1.0e-3
S_BASE_KVA = 5000.0
V_BASE_KV = 4.16
Z_BASE = V_BASE_KV * V_BASE_KV / (S_BASE_KVA / 1000.0)
I_BASE_A = S_BASE_KVA / (math.sqrt(3.0) * V_BASE_KV)

SUBSET_BUSES = [
    "150", "150r", "149", "1", "7", "8", "13", "152", "52", "53",
    "54", "57", "60", "62", "63", "64", "65", "66",
]
# (kind, official element name, from bus, to bus) in radial source->load order
EDGES = [
    ("tx", "reg1a", "150", "150r"),
    ("line", "sw1", "150r", "149"),
    ("line", "l115", "149", "1"),
    ("line", "l3", "1", "7"),
    ("line", "l7", "7", "8"),
    ("line", "l10", "8", "13"),
    ("line", "sw2", "13", "152"),
    ("line", "l116", "152", "52"),
    ("line", "l52", "52", "53"),
    ("line", "l53", "53", "54"),
    ("line", "l55", "54", "57"),
    ("line", "l58", "57", "60"),
    ("line", "l61", "60", "62"),
    ("line", "l62", "62", "63"),
    ("line", "l63", "63", "64"),
    ("line", "l64", "64", "65"),
    ("line", "l65", "65", "66"),
]
SUBSET_LINES = [name for kind, name, _, _ in EDGES if kind == "line"]
SUBSET_LOAD = "s66c"
LOAD_BUS = "66"
LOAD_NODE = 3
KEEP = {"transformer.reg1a", "load.s66c", "vsource.source"} | {
    "line." + name for name in SUBSET_LINES
}


def run(cmd: str) -> None:
    try:
        dss.Text.Command(cmd)
    except Exception as exc:  # noqa: BLE001 - report the command text, then exit 1
        print("OpenDSS command failed: " + cmd, file=sys.stderr)
        print("  -> " + str(exc), file=sys.stderr)
        raise SystemExit(1)


def stage_model_dir() -> pathlib.Path:
    """Copy cases/ieee123 to a temp dir with a case-insensitive filename alias.

    IEEE123Master.dss line 31 has `Redirect IEEELinecodes.DSS` while the file
    is `IEEELineCodes.DSS`; Windows is case-insensitive, Linux (CI) is not.
    Staging a copy with `IEEELinecodes.DSS` added keeps the official data files
    untouched and makes the script work on both filesystems.
    """
    work = pathlib.Path(tempfile.mkdtemp(prefix="ieee123-"))
    atexit.register(shutil.rmtree, work, ignore_errors=True)
    src_dir = MASTER.parent
    for p in sorted(src_dir.iterdir()):
        if p.is_file() and p.suffix.lower() == ".dss":
            shutil.copyfile(p, work / p.name)
    alias = work / "IEEELinecodes.DSS"
    canonical = work / "IEEELineCodes.DSS"
    if not alias.exists() and canonical.exists():
        shutil.copyfile(canonical, alias)
    return work


def main() -> int:
    import platform

    print("opendssdirect %s | Python %s | %s" % (
        getattr(dss, "__version__", "unknown"), sys.version.split()[0], platform.platform()))
    run("compile " + str(stage_model_dir() / "IEEE123Master.dss"))
    run("set controlmode=off")
    run("solve")
    if not dss.Solution.Converged():
        print("full model did not converge", file=sys.stderr)
        return 1
    # disable everything outside the imbalance subset
    for el in list(dss.Circuit.AllElementNames()):
        low = el.lower()
        if low in KEEP:
            continue
        if low.startswith(("line.", "load.", "transformer.", "capacitor.", "regcontrol.")):
            run("disable " + el)
    run("solve")
    if not dss.Solution.Converged():
        print("imbalance subset did not converge", file=sys.stderr)
        return 1

    out = {"buses": {}, "lines": {}, "i0": {}, "vuf": {}, "edge_models": []}
    for name in SUBSET_BUSES:
        dss.Circuit.SetActiveBus(name)
        nodes = [int(n) for n in dss.Bus.Nodes()]
        vm = dss.Bus.puVmagAngle()
        per = {}
        for idx, node in enumerate(nodes):
            per[node] = [vm[2 * idx], vm[2 * idx + 1]]
        out["buses"][name] = per
        if all(k in per for k in (1, 2, 3)):
            va = cmath.rect(per[1][0], math.radians(per[1][1]))
            vb = cmath.rect(per[2][0], math.radians(per[2][1]))
            vc = cmath.rect(per[3][0], math.radians(per[3][1]))
            a = cmath.rect(1.0, math.radians(120.0))
            v1 = (va + a * vb + a * a * vc) / 3.0
            v2 = (va + a * a * vb + a * vc) / 3.0
            out["vuf"][name] = (abs(v2) / abs(v1) * 100.0) if abs(v1) > 1e-12 else 0.0

    edge_by_name = {name.lower(): (frm, to) for _, name, frm, to in EDGES}
    for name in SUBSET_LINES:
        frm, to = edge_by_name[name.lower()]
        dss.Circuit.SetActiveElement("line." + name)
        ncond = int(dss.CktElement.NumConductors())
        order = [int(x) for x in dss.CktElement.NodeOrder()]
        magang = dss.CktElement.CurrentsMagAng()
        bus_names = dss.CktElement.BusNames()
        first_bus = bus_names[0].split(".")[0].lower() if bus_names else ""
        sign = 1.0 if first_bus == frm else -1.0
        per = {}
        comp = {}
        for idx in range(ncond):
            node = order[idx]
            cur = cmath.rect(magang[2 * idx], math.radians(magang[2 * idx + 1])) * sign
            cur = cur / I_BASE_A
            per[node] = [abs(cur), math.degrees(cmath.phase(cur))]
            comp[node] = cur
        out["lines"][name] = per
        if ncond == 3 and all(k in comp for k in (1, 2, 3)):
            i0 = (comp[1] + comp[2] + comp[3]) / 3.0
            out["i0"][name] = [abs(i0), math.degrees(cmath.phase(i0))]

    for kind, name, frm, to in EDGES:
        if kind == "tx":
            out["edge_models"].append({
                "kind": "tx", "name": name, "from": frm, "to": to,
            })
            continue
        dss.Lines.Name(name)
        r = list(dss.Lines.RMatrix())
        x = list(dss.Lines.XMatrix())
        c = list(dss.Lines.CMatrix())
        n = int(round(math.sqrt(len(r))))
        if n != 3:
            print("line %s matrix is not 3x3" % name, file=sys.stderr)
            return 1
        out["edge_models"].append({
            "kind": "line", "name": name, "from": frm, "to": to,
            "length": float(dss.Lines.Length()),
            "rmatrix": [r[i * n:(i + 1) * n] for i in range(n)],
            "xmatrix": [x[i * n:(i + 1) * n] for i in range(n)],
            "cmatrix": [c[i * n:(i + 1) * n] for i in range(n)],
        })

    dss.Loads.Name(SUBSET_LOAD)
    dss.Circuit.SetActiveElement("load." + SUBSET_LOAD)
    load_bus_raw = dss.CktElement.BusNames()[0]
    try:
        load_kv = float(dss.Loads.kV())
    except Exception:  # noqa: BLE001 - fall back to the official line value
        load_kv = 2.4
    out["meta"] = {
        "source": "OpenDSS on cases/ieee123/IEEE123Master.dss with everything outside the imbalance subset disabled",
        "subset_buses": SUBSET_BUSES,
        "subset_lines": SUBSET_LINES,
        "subset_loads": [SUBSET_LOAD],
        "edges": [[kind, name, frm, to] for kind, name, frm, to in EDGES],
        "s_base_kva": S_BASE_KVA,
        "v_base_kv": V_BASE_KV,
        "z_base_ohm": Z_BASE,
        "i_base_a": I_BASE_A,
        "freq_hz": 60.0,
        "reg1a": {
            "sn_kva": 5000.0, "v1_kv": 4.16, "v2_kv": 4.16,
            "xhl_pct": 0.001, "pct_loadloss": 0.00001,
        },
        "load_s66c": {
            "name": SUBSET_LOAD,
            "bus": LOAD_BUS,
            "node": LOAD_NODE,
            "bus_raw": load_bus_raw,
            "kw": float(dss.Loads.kW()),
            "kvar": float(dss.Loads.kvar()),
            "kv": load_kv,
            "conn": "delta" if dss.Loads.IsDelta() else "wye",
            "model": int(dss.Loads.Model()),
        },
    }
    OUTDIR.mkdir(parents=True, exist_ok=True)
    OPEN_DSS_JSON.write_text(json.dumps(out, indent=1), encoding="utf-8")
    print("wrote " + str(OPEN_DSS_JSON))
    if "--dump-only" in sys.argv:
        return 0

    # run the MoonBit side
    run_m = subprocess.run(["moon", "run", "examples/ieee123_imbalance_demo", "--target", "native"],
                           cwd=ROOT, capture_output=True, text=True, encoding="utf-8")
    if run_m.returncode != 0:
        print("moon run failed:\n" + run_m.stdout + run_m.stderr, file=sys.stderr)
        return 1
    mv, mi, mi0, mvuf = {}, {}, {}, {}
    moon_iters = None
    for line in run_m.stdout.splitlines():
        f = line.split()
        if not f:
            continue
        if f[0] == "v" and len(f) == 5:
            mv.setdefault(f[1], {})[int(f[2])] = cmath.rect(float(f[3]), math.radians(float(f[4])))
        elif f[0] == "i" and len(f) == 5:
            mi.setdefault(f[1], {})[int(f[2])] = cmath.rect(float(f[3]), math.radians(float(f[4])))
        elif f[0] == "i0" and len(f) == 5:
            mi0[f[1]] = cmath.rect(float(f[3]), math.radians(float(f[4])))
        elif f[0] == "vuf" and len(f) == 3:
            mvuf[f[1]] = float(f[2])
        elif f[0] == "metric" and len(f) == 3 and f[1] == "iterations":
            moon_iters = int(f[2])

    moon_out = {
        "buses": {},
        "lines": {},
        "i0": {},
        "vuf": mvuf,
        "iterations": moon_iters,
    }
    for name in SUBSET_BUSES:
        moon_out["buses"][name] = {
            str(node): [abs(c), math.degrees(cmath.phase(c))]
            for node, c in sorted(mv.get(name, {}).items())
        }
    for name in SUBSET_LINES:
        moon_out["lines"][name] = {
            str(node): [abs(c), math.degrees(cmath.phase(c))]
            for node, c in sorted(mi.get(name, {}).items())
        }
    for name, c in mi0.items():
        moon_out["i0"][name] = [abs(c), math.degrees(cmath.phase(c))]
    MOONBIT_JSON.write_text(json.dumps(moon_out, indent=1), encoding="utf-8")
    print("wrote " + str(MOONBIT_JSON))

    worst_v = worst_i = worst_i0 = worst_vuf = 0.0
    where_v = where_i = where_i0 = where_vuf = ""
    for name in SUBSET_BUSES:
        for node, (mag, ang) in out["buses"][name].items():
            want = cmath.rect(mag, math.radians(ang))
            got = mv.get(name, {}).get(node)
            if got is None:
                print(f"moon output missing bus {name} node {node}", file=sys.stderr)
                return 1
            d = abs(got - want)
            if d > worst_v:
                worst_v, where_v = d, f"{name}.{node}"
    for name in SUBSET_LINES:
        for node, (mag, ang) in out["lines"][name].items():
            want = cmath.rect(mag, math.radians(ang))
            got = mi.get(name, {}).get(node)
            if got is None:
                print(f"moon output missing line {name} node {node}", file=sys.stderr)
                return 1
            d = abs(got - want)
            if d > worst_i:
                worst_i, where_i = d, f"{name}.{node}"
    for name, (mag, ang) in out["i0"].items():
        want = cmath.rect(mag, math.radians(ang))
        got = mi0.get(name)
        if got is None:
            print(f"moon output missing i0 {name}", file=sys.stderr)
            return 1
        d = abs(got - want)
        if d > worst_i0:
            worst_i0, where_i0 = d, name
    for name, vuf in out["vuf"].items():
        got = mvuf.get(name)
        if got is None:
            print(f"moon output missing vuf {name}", file=sys.stderr)
            return 1
        d = abs(got - vuf)
        if d > worst_vuf:
            worst_vuf, where_vuf = d, name

    max_vuf_bus = max(out["vuf"], key=lambda k: out["vuf"][k])
    print(f"subset buses={','.join(SUBSET_BUSES)} lines={','.join(SUBSET_LINES)} load={SUBSET_LOAD}")
    print(f"max |dV|   = {worst_v:.3e} pu  at {where_v}")
    print(f"max |dI|   = {worst_i:.3e} pu  at {where_i}")
    print(f"max |dI0|  = {worst_i0:.3e} pu  at {where_i0}")
    print(f"max |dVUF| = {worst_vuf:.3e} pp  at {where_vuf}")
    print(f"OpenDSS max VUF = {out['vuf'][max_vuf_bus]:.6f} % at {max_vuf_bus} (MoonBit {mvuf[max_vuf_bus]:.6f} %)")
    print("VUF per bus (OpenDSS / MoonBit / diff pp):")
    for name in SUBSET_BUSES:
        print("  VUF %-5s OpenDSS %.6f %% | MoonBit %.6f %% | diff %.3e" % (
            name, out["vuf"][name], mvuf[name], abs(mvuf[name] - out["vuf"][name])))
    print("I0 per line (OpenDSS / MoonBit, magnitude@angle pu):")
    for name in SUBSET_LINES:
        if name in out["i0"]:
            print("  I0 %-5s OpenDSS %.6f@%.3f pu | MoonBit %.6f@%.3f pu | diff %.3e pu" % (
                name, out["i0"][name][0], out["i0"][name][1],
                abs(mi0[name]), math.degrees(cmath.phase(mi0[name])),
                abs(mi0[name] - cmath.rect(out["i0"][name][0], math.radians(out["i0"][name][1])))))
    ok = max(worst_v, worst_i, worst_i0, worst_vuf) <= TOL_PU
    if not ok:
        print("IEEE 123 imbalance subset comparison: FAIL (tol %g)" % TOL_PU)
        return 1
    print("IEEE 123 imbalance subset comparison: PASS (tol %g pu; official-node subset with single-phase load S66c, not the full model)" % TOL_PU)
    print("note: reference solved by OpenDSS; same official nodes/lines/load, everything else disabled on both sides")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
