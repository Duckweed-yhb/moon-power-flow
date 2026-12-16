#!/usr/bin/env python3
"""IEEE 123 (official three-wire model) — OpenDSS-side baseline.

Stage 1 of M1 ②③: compile and solve the official `cases/ieee123/IEEE123Master.dss`
(tshort/OpenDSS `Distrib/IEEETestCases/123Bus/`, three-wire, nphases=3) with
OpenDSS and dump what a later two-sided comparison will be compared against:

  * per-bus, per-node voltage (pu magnitude / angle),
  * per-line, per-conductor current (A),
  * per-line zero-sequence current I0 = (Ia + Ib + Ic) / 3 for three-phase lines,
  * per-bus VUF = |V2| / |V1| * 100 for buses that carry all three phases.

Control mode note: this opendssdirect build silently rejects `controlmode=on`
(see the IEEE 13 RegControl note in docs/VERIFICATION.md), so the baseline runs
with `controlmode=off` — the four regulators stay at their default tap. That is
recorded in the baseline README; it is a property of the reference run, not a
relaxation of anything.

Every Text.Command goes through `run()`, which prints the failing command and
exits 1 instead of raising a bare DSSException.
"""

from __future__ import annotations

import atexit
import cmath
import math
import pathlib
import shutil
import sys
import tempfile

import opendssdirect as dss

ROOT = pathlib.Path(__file__).resolve().parents[1]
MASTER = ROOT / "cases" / "ieee123" / "IEEE123Master.dss"
OUTDIR = ROOT / "docs" / "evidence" / "2026-12-17-ieee123-baseline"
OUTFILE = OUTDIR / "01_opendss_baseline.txt"


def run(cmd: str) -> None:
    try:
        dss.Text.Command(cmd)
    except Exception as exc:  # noqa: BLE001 - report the command text, then exit 1
        print("OpenDSS command failed: " + cmd, file=sys.stderr)
        print("  -> " + str(exc), file=sys.stderr)
        raise SystemExit(1)


def stage_model_dir() -> pathlib.Path:
    """Copy cases/ieee123 to a temp dir with a case-insensitive filename alias.

    IEEE123Master.dss line 31 says `Redirect IEEELinecodes.DSS` while the file
    is named `IEEELineCodes.DSS`. Windows is case-insensitive so the compile
    works there; on Linux (CI) the redirect misses the file. Staging a copy with
    `IEEELinecodes.DSS` added keeps the official data untouched and makes the
    script work on both filesystems.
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


def fmt_c(value: complex) -> str:
    return "%.6f@%.3f" % (abs(value), math.degrees(cmath.phase(value)))


def main() -> int:
    import platform

    env_line = "opendssdirect %s | Python %s | %s" % (
        getattr(dss, "__version__", "unknown"),
        sys.version.split()[0],
        platform.platform(),
    )
    print(env_line)

    lines_out = []
    lines_out.append("# IEEE 123 OpenDSS baseline (three-wire official model)")
    lines_out.append("environment: " + env_line)
    lines_out.append("model: cases/ieee123/IEEE123Master.dss (tshort/OpenDSS Distrib/IEEETestCases/123Bus)")
    lines_out.append("commands: compile <master>; set controlmode=off; solve")
    lines_out.append("note: controlmode=off in this build -> regulators stay at default tap")

    run("compile " + str(stage_model_dir() / "IEEE123Master.dss"))
    run("set controlmode=off")
    run("solve")
    converged = bool(dss.Solution.Converged())
    iters = int(dss.Solution.Iterations())
    lines_out.append("converged: %s  iterations: %d" % (converged, iters))
    print("converged=%s iterations=%d" % (converged, iters))
    if not converged:
        print("OpenDSS did not converge on the IEEE 123 master", file=sys.stderr)
        return 1

    default_kv = 4.16
    i_base = 4160.0 / math.sqrt(3.0) / 1.0  # not used; currents reported in A

    # --- buses ---------------------------------------------------------------
    bus_names = sorted(dss.Circuit.AllBusNames())
    lines_out.append("")
    lines_out.append("## BUS VOLTAGES (per node, pu magnitude @ angle deg)")
    vuf_rows = []
    for name in bus_names:
        dss.Circuit.SetActiveBus(name)
        nodes = list(dss.Bus.Nodes())
        vm = dss.Bus.puVmagAngle()
        parts = []
        per_node = {}
        for idx, node in enumerate(nodes):
            mag = vm[2 * idx]
            ang = vm[2 * idx + 1]
            per_node[int(node)] = cmath.rect(mag, math.radians(ang))
            parts.append("%d.%d=%.6f@%.3f" % (0, int(node), mag, ang))
        lines_out.append("bus %s %s" % (name.lower(), " ".join(parts)))
        if all(k in per_node for k in (1, 2, 3)):
            va, vb, vc = per_node[1], per_node[2], per_node[3]
            a = cmath.rect(1.0, math.radians(120.0))
            v1 = (va + a * vb + a * a * vc) / 3.0
            v2 = (va + a * a * vb + a * vc) / 3.0
            vuf = (abs(v2) / abs(v1) * 100.0) if abs(v1) > 1e-12 else 0.0
            vuf_rows.append((name.lower(), vuf))
    lines_out.append("buses_total %d  buses_with_three_phases %d" % (len(bus_names), len(vuf_rows)))
    print("buses=%d three_phase=%d" % (len(bus_names), len(vuf_rows)))

    # --- lines ---------------------------------------------------------------
    elems = list(dss.Circuit.AllElementNames())
    line_names = sorted(e for e in elems if e.lower().startswith("line."))
    lines_out.append("")
    lines_out.append("## LINE CURRENTS (per conductor, A magnitude @ angle deg)")
    i0_rows = []
    n3 = 0
    for el in line_names:
        dss.Circuit.SetActiveElement(el)
        ncond = int(dss.CktElement.NumConductors())
        node_order = [int(x) for x in dss.CktElement.NodeOrder()]
        magang = dss.CktElement.CurrentsMagAng()
        parts = []
        currents = {}
        for idx in range(ncond):
            cur = cmath.rect(magang[2 * idx], math.radians(magang[2 * idx + 1]))
            currents[node_order[idx]] = cur
            parts.append("%d=%s" % (node_order[idx], fmt_c(cur)))
        short = el.split(".", 1)[1].lower()
        lines_out.append("line %s ncond=%d %s" % (short, ncond, " ".join(parts)))
        if ncond == 3 and all(k in currents for k in (1, 2, 3)):
            i0 = (currents[1] + currents[2] + currents[3]) / 3.0
            i0_rows.append((short, i0))
            n3 += 1
    lines_out.append("lines_total %d  three_phase_lines %d" % (len(line_names), n3))
    print("lines=%d three_phase=%d" % (len(line_names), n3))

    lines_out.append("")
    lines_out.append("## ZERO-SEQUENCE CURRENT I0 = (Ia+Ib+Ic)/3, three-phase lines only (A magnitude @ angle deg)")
    for name, i0 in i0_rows:
        lines_out.append("i0 %s %s" % (name, fmt_c(i0)))
    if i0_rows:
        worst = max(i0_rows, key=lambda kv: abs(kv[1]))
        lines_out.append("i0_max_abs_A %.9f  at %s" % (abs(worst[1]), worst[0]))
        print("i0 max |I0| = %.6f A at %s" % (abs(worst[1]), worst[0]))

    lines_out.append("")
    lines_out.append("## VUF (%) for buses with phases 1,2,3")
    for name, vuf in vuf_rows:
        lines_out.append("vuf %s %.6f" % (name, vuf))
    if vuf_rows:
        worst_v = max(vuf_rows, key=lambda kv: kv[1])
        lines_out.append("vuf_max %.6f  at %s" % (worst_v[1], worst_v[0]))
        print("VUF max = %.6f %% at %s" % (worst_v[1], worst_v[0]))

    OUTDIR.mkdir(parents=True, exist_ok=True)
    OUTFILE.write_text("\n".join(lines_out) + "\n", encoding="utf-8")
    print("wrote " + str(OUTFILE) + " (" + str(len(lines_out)) + " lines)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
