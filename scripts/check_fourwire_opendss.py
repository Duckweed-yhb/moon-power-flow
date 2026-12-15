#!/usr/bin/env python3
"""Explicit four-wire case: OpenDSS reference vs this library's `sweep4`.

Both sides read the SAME case file
``docs/evidence/2026-12-16-four-wire-reference/four_wire_case.json`` (the 4x4 R/X
matrices are in that JSON and nowhere else): OpenDSS builds a 4-conductor line model
from it, and `dist/fourwire_case.mbt` (generated from it by
`scripts/gen_fourwire_case.py`) feeds the MoonBit side.

What is compared: per-bus, per-conductor voltage (a, b, c, neutral) in pu, and
per-line, per-conductor current (a, b, c, neutral) in pu — the neutral conductor
current is the point of the exercise. Tolerance 3e-4 pu on each quantity.

Root neutral grounding note (2026-12-16): the reference used to ground `src.4`
through a `reactor` element. On Windows that element intermittently raised
`DSSException (#303) ... System error, (OS Code 6)`, and the same run could
pass or fail on repeat; the grounding element is now a one-conductor `line`
with `r1=1e-6` to ground instead. Every `Text.Command` is guarded: a failing
command prints the command text and exits 1 rather than raising a bare
exception.
"""

from __future__ import annotations

import cmath
import json
import math
import pathlib
import subprocess
import sys

import opendssdirect as dss

ROOT = pathlib.Path(__file__).resolve().parents[1]
CASE = ROOT / "docs" / "evidence" / "2026-12-16-four-wire-reference" / "four_wire_case.json"
TOL_PU = 3.0e-4


def lower_tri(matrix):
    parts = []
    for i in range(len(matrix)):
        parts.append(" ".join(f"{matrix[i][j]:.12g}" for j in range(i + 1)))
    return "[" + " | ".join(parts) + "]"


def build_dss(case):
    base = case["base"]
    v_ll = float(base["v_ll_kv"])
    v_ln = v_ll / math.sqrt(3.0)
    cmds = [
        "clear",
        "new circuit.fw bus1=src basekv=%.6f pu=%.6f phases=3 r1=0 x1=0.0001 r0=0 x0=0.0001"
        % (v_ll, float(case["source_bus"]["vm_pu"])),
    ]
    for line in case["lines"]:
        cmds.append(
            "new line.%s phases=4 bus1=src.1.2.3.4 bus2=b1.1.2.3.4 rmatrix=%s xmatrix=%s cmatrix=[0 | 0 0 | 0 0 0 | 0 0 0 0] length=1 units=none"
            % (line["name"], lower_tri(line["r_ohm"]), lower_tri(line["x_ohm"]))
            if int(line["from"]) == 0
            else "new line.%s phases=4 bus1=b1.1.2.3.4 bus2=b2.1.2.3.4 rmatrix=%s xmatrix=%s cmatrix=[0 | 0 0 | 0 0 0 | 0 0 0 0] length=1 units=none"
            % (line["name"], lower_tri(line["r_ohm"]), lower_tri(line["x_ohm"]))
        )
    # solid ground at the root neutral (node .4) through a tiny impedance. A
    # one-conductor line, not a `reactor`: the reactor element intermittently raised
    # OS Code 6 on Windows and made the script non-reproducible.
    cmds.append("new line.gnd phases=1 bus1=src.4 bus2=src.0 r1=1e-6 x1=0 length=1 units=none")
    for k, load in enumerate(case["loads"]):
        bus = "b1" if int(load["bus"]) == 1 else "b2"
        phase = {"a": 1, "b": 2, "c": 3}[load["phase"]]
        cmds.append(
            "new load.LD%d phases=1 bus1=%s.%d.4 kV=%.6f kW=%.6f kvar=%.6f model=1 vminpu=0.5 vmaxpu=1.5"
            % (k + 1, bus, phase, v_ln, float(load["p_kw"]), float(load["q_kvar"]))
        )
    cmds.append("set voltagebases=[%.6f]" % v_ll)
    cmds.append("calcvoltagebases")
    cmds.append("set controlmode=off")
    cmds.append("solve")
    for c in cmds:
        try:
            dss.Text.Command(c)
        except Exception as exc:  # noqa: BLE001 - report the command text, then exit 1
            print("OpenDSS command failed: " + c, file=sys.stderr)
            print("  -> " + str(exc), file=sys.stderr)
            raise SystemExit(1)
    if not dss.Solution.Converged():
        raise RuntimeError("OpenDSS did not converge on the four-wire case")
    return cmds


def dss_results(case):
    v_ll = float(case["base"]["v_ll_kv"])
    s_kva = float(case["base"]["s_kva"])
    i_base = s_kva / (math.sqrt(3.0) * v_ll)  # amps
    buses = {}
    for name in ["src", "b1", "b2"]:
        dss.Circuit.SetActiveBus(name)
        nodes = list(dss.Bus.Nodes())
        vm = dss.Bus.puVmagAngle()
        # vm is [mag, angle, mag, angle, ...] per node of this bus (0 = ground is not listed)
        per = {}
        for idx, node in enumerate(nodes):
            per[int(node)] = cmath.rect(vm[2 * idx], math.radians(vm[2 * idx + 1]))
        buses[name] = per
    lines = {}
    for line in case["lines"]:
        el = "line." + line["name"]
        dss.Circuit.SetActiveElement(el)
        magang = dss.CktElement.CurrentsMagAng()
        nodes = list(dss.CktElement.NodeOrder())
        ncond = int(dss.CktElement.NumConductors())
        per = {}
        for idx in range(ncond):
            node = int(nodes[idx])
            cur = cmath.rect(magang[2 * idx] / i_base, math.radians(magang[2 * idx + 1]))
            per[node] = cur
        lines[line["name"]] = per
    return buses, lines


def moonbit_results():
    run = subprocess.run(
        ["moon", "run", "examples/fourwire_demo", "--target", "native"],
        cwd=ROOT, capture_output=True, text=True, encoding="utf-8",
    )
    if run.returncode != 0:
        raise RuntimeError("moon run failed:\n" + run.stdout + run.stderr)
    v = {}
    i = {}
    for line in run.stdout.splitlines():
        f = line.split()
        if len(f) == 10 and f[0] in ("v", "i"):
            idx = int(f[1])
            quads = []
            for k in range(4):
                mag = float(f[2 + 2 * k])
                ang = float(f[3 + 2 * k])
                quads.append(cmath.rect(mag, math.radians(ang)))
            if f[0] == "v":
                v[idx] = quads
            else:
                i[idx] = quads
    if len(v) != 3 or len(i) != 2:
        raise RuntimeError("could not parse moon output:\n" + run.stdout)
    return v, i


def main() -> int:
    import platform
    print("opendssdirect %s | Python %s | %s" % (
        getattr(dss, "__version__", "unknown"), sys.version.split()[0], platform.platform()))
    case = json.loads(CASE.read_text(encoding="utf-8"))
    build_dss(case)
    buses, lines = dss_results(case)
    mv, mi = moonbit_results()

    bus_names = {0: "src", 1: "b1", 2: "b2"}
    worst_v = 0.0
    worst_v_at = ""
    for bus_id, name in bus_names.items():
        for k, node in enumerate([1, 2, 3, 4]):
            got = mv[bus_id][k]
            want = buses[name].get(node)
            if want is None:
                print(f"bus {name} node {node} missing in OpenDSS output", file=sys.stderr)
                return 1
            d = abs(got - want)
            if d > worst_v:
                worst_v = d
                worst_v_at = f"{name}.{node}"
    worst_i = 0.0
    worst_i_at = ""
    print("line  conductor  |I|_moon      |I|_dss       |dI| (pu)")
    for k, line in enumerate(case["lines"]):
        for c_idx, node in enumerate([1, 2, 3, 4]):
            got = mi[k][c_idx]
            want = lines[line["name"]][node]
            d = abs(got - want)
            label = ["a", "b", "c", "n"][c_idx]
            print(f"{line['name']:<4}  {label:<9}  {abs(got):.9f}  {abs(want):.9f}  {d:.3e}")
            if d > worst_i:
                worst_i = d
                worst_i_at = f"{line['name']}.{label}"
    print(f"max |dV| = {worst_v:.3e} pu at {worst_v_at}")
    print(f"max |dI| = {worst_i:.3e} pu at {worst_i_at} (tol {TOL_PU:g} pu)")
    if worst_v > TOL_PU or worst_i > TOL_PU:
        print("four-wire OpenDSS comparison: FAIL")
        return 1
    print("four-wire OpenDSS comparison: PASS (3 buses x 4 conductors, 2 lines x 4 conductors)")
    print("note: reference solved by OpenDSS; the network data was constructed by this repository")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
