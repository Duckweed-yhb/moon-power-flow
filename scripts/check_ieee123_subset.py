#!/usr/bin/env python3
"""IEEE 123 official-node subset {150, 150r, 149, 1}: OpenDSS reference vs this library.

Route A of M1 ②③: the subset is four OFFICIAL buses of `cases/ieee123/IEEE123Master.dss`
(source bus 150, regulator output 150r, 149, and bus 1), three OFFICIAL branches
(transformer reg1a, switch line sw1, line l115) and one OFFICIAL load (S1a at bus 1:
40 kW + j20 kvar on phase a). Every other line / load / transformer / capacitor /
regcontrol is disabled on the OpenDSS side, and the MoonBit side builds exactly the
same four-bus network from the JSON this script dumps.

What is compared (tolerance 1e-3 pu, wider than the IEEE 13 3e-4 because the subset
still carries a regulator transformer, a switch line, a linecode matrix line and an
unbalanced single-phase load, and because I0 is a /3 combination of three currents):
  * per-bus, per-node voltage (pu),
  * per-line, per-conductor current (pu),
  * per-line zero-sequence current I0 = (Ia + Ib + Ic)/3 (pu),
  * per-bus VUF = |V2|/|V1| * 100 (%).

Every Text.Command goes through run(): a failing command prints the command text and
exits 1.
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
OUTDIR = ROOT / "docs" / "evidence" / "2026-12-16-ieee123-baseline"
SUBSET_JSON = OUTDIR / "subset.json"
TOL_PU = 1.0e-3
S_BASE_KVA = 5000.0
V_BASE_KV = 4.16
Z_BASE = V_BASE_KV * V_BASE_KV / (S_BASE_KVA / 1000.0)
I_BASE_A = S_BASE_KVA / (math.sqrt(3.0) * V_BASE_KV)

SUBSET_BUSES = ["150", "150r", "149", "1"]
SUBSET_LINES = ["sw1", "l115"]
KEEP = {"line.sw1", "line.l115", "load.s1a", "transformer.reg1a", "vsource.source"}


def run(cmd: str) -> None:
    try:
        dss.Text.Command(cmd)
    except Exception as exc:  # noqa: BLE001
        print("OpenDSS command failed: " + cmd, file=sys.stderr)
        print("  -> " + str(exc), file=sys.stderr)
        raise SystemExit(1)


def stage_model_dir() -> pathlib.Path:
    """Copy cases/ieee123 to a temp dir with a case-insensitive filename alias.

    IEEE123Master.dss line 31 has `Redirect IEEELinecodes.DSS` while the file
    is `IEEELineCodes.DSS`; stage a copy with `IEEELinecodes.DSS` added so the
    script also compiles on case-sensitive filesystems (Linux CI) without
    touching the official model files in the repository.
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
    # disable everything outside the subset
    for el in list(dss.Circuit.AllElementNames()):
        low = el.lower()
        if low in KEEP:
            continue
        if low.startswith(("line.", "load.", "transformer.", "capacitor.", "regcontrol.")):
            run("disable " + el)
    run("solve")
    if not dss.Solution.Converged():
        print("subset model did not converge", file=sys.stderr)
        return 1

    out = {"buses": {}, "lines": {}, "i0": {}, "vuf": {}}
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

    for name in SUBSET_LINES:
        dss.Circuit.SetActiveElement("line." + name)
        ncond = int(dss.CktElement.NumConductors())
        order = [int(x) for x in dss.CktElement.NodeOrder()]
        magang = dss.CktElement.CurrentsMagAng()
        per = {}
        comp = {}
        for idx in range(ncond):
            node = order[idx]
            mag = magang[2 * idx] / I_BASE_A
            ang = magang[2 * idx + 1]
            per[node] = [mag, ang]
            comp[node] = cmath.rect(mag, math.radians(ang))
        out["lines"][name] = per
        if ncond == 3 and all(k in comp for k in (1, 2, 3)):
            i0 = (comp[1] + comp[2] + comp[3]) / 3.0
            out["i0"][name] = [abs(i0), math.degrees(cmath.phase(i0))]

    # the l115 and sw1 series impedances as OpenDSS sees them (ohms per unit length),
    # for the MoonBit generator: total ohms = RMatrix/XMatrix * Length
    try:
        dss.Lines.Name("l115")
        r = list(dss.Lines.RMatrix())
        x = list(dss.Lines.XMatrix())
        n = int(round(math.sqrt(len(r))))
        out["l115_rmat"] = [r[i * n:(i + 1) * n] for i in range(n)]
        out["l115_xmat"] = [x[i * n:(i + 1) * n] for i in range(n)]
        l115_length = float(dss.Lines.Length())
        dss.Lines.Name("sw1")
        r = list(dss.Lines.RMatrix())
        x = list(dss.Lines.XMatrix())
        n = int(round(math.sqrt(len(r))))
        out["sw1_rmat"] = [r[i * n:(i + 1) * n] for i in range(n)]
        out["sw1_xmat"] = [x[i * n:(i + 1) * n] for i in range(n)]
        sw1_length = float(dss.Lines.Length())
    except Exception as exc:  # noqa: BLE001
        print("could not read line matrices: " + str(exc), file=sys.stderr)
        return 1
    out["meta"] = {
        "source": "OpenDSS on cases/ieee123/IEEE123Master.dss with everything outside the subset disabled",
        "subset_buses": SUBSET_BUSES, "subset_lines": SUBSET_LINES, "subset_loads": ["s1a"],
        "s_base_kva": S_BASE_KVA, "v_base_kv": V_BASE_KV, "z_base_ohm": Z_BASE, "i_base_a": I_BASE_A,
        "reg1a": {"sn_kva": 5000.0, "v1_kv": 4.16, "v2_kv": 4.16, "xhl_pct": 0.001, "pct_loadloss": 0.00001},
        "load_s1a": {"bus": "1", "phase": "a", "kw": 40.0, "kvar": 20.0, "kv": 2.4},
        "l115_length": l115_length,
        "sw1_length": sw1_length,
    }
    OUTDIR.mkdir(parents=True, exist_ok=True)
    SUBSET_JSON.write_text(json.dumps(out, indent=1), encoding="utf-8")
    print("wrote " + str(SUBSET_JSON))

    # run the MoonBit side
    run_m = subprocess.run(["moon", "run", "examples/ieee123_subset_demo", "--target", "native"],
                           cwd=ROOT, capture_output=True, text=True, encoding="utf-8")
    if run_m.returncode != 0:
        print("moon run failed:\n" + run_m.stdout + run_m.stderr, file=sys.stderr)
        return 1
    mv, mi, mi0, mvuf = {}, {}, {}, {}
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

    print(f"subset buses={','.join(SUBSET_BUSES)} lines={','.join(SUBSET_LINES)}")
    print(f"max |dV|   = {worst_v:.3e} pu  at {where_v}")
    print(f"max |dI|   = {worst_i:.3e} pu  at {where_i}")
    print(f"max |dI0|  = {worst_i0:.3e} pu  at {where_i0}")
    print(f"max |dVUF| = {worst_vuf:.3e} pp  at {where_vuf}")
    for name in SUBSET_LINES:
        if name in out["i0"]:
            print("  I0 %-5s OpenDSS %.6f@%.3f pu | MoonBit %.6f@%.3f pu" % (
                name, out["i0"][name][0], out["i0"][name][1],
                abs(mi0[name]) if name in mi0 else float("nan"),
                math.degrees(cmath.phase(mi0[name])) if name in mi0 else float("nan")))
    for name in out["vuf"]:
        print("  VUF %-5s OpenDSS %.6f %% | MoonBit %.6f %%" % (name, out["vuf"][name], mvuf[name]))
    ok = max(worst_v, worst_i, worst_i0, worst_vuf) <= TOL_PU
    if not ok:
        print("IEEE 123 subset comparison: FAIL (tol %g)" % TOL_PU)
        return 1
    print("IEEE 123 subset comparison: PASS (tol %g pu; official-node subset, not the full model)" % TOL_PU)
    print("note: reference solved by OpenDSS; same official nodes/lines/load, everything else disabled on both sides")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
