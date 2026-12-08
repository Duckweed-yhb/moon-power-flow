#!/usr/bin/env python3
"""Compare the IEEE-13 delta-profile feeder with OpenDSS (magnitude + angle).

This is the delta-enabled companion to ``check_ieee13_opendss.py`` and
``check_ieee13_angles_opendss.py``. Topology, line matrices, shunt capacitors
and wye loads match the wye baseline profile; the three official delta loads
(671 three-phase, 646 b-c two-terminal, 692 c-a two-terminal) are entered on
the OpenDSS side as ``conn=delta`` and on the MoonBit side via ``s_delta``.

Modeling boundaries are unchanged from the wye baseline: the three regulators
with RegControl (LDC), the 633→634 multi-base transformer and line shunt
capacitance are bypassed; load characteristics are flattened to constant
power (model=1) on both sides.

Reference frame: the DSS source declares ``angle=30`` (phase A at 30 deg),
while the MoonBit root phasor uses phase A at 0 deg. OpenDSS angles are
shifted back by ``SOURCE_ANGLE_DEG`` before comparison.
"""

from __future__ import annotations

import math
import pathlib
import subprocess
import sys

import opendssdirect as dss

ROOT = pathlib.Path(__file__).resolve().parents[1]
MODEL = ROOT / "cases" / "ieee13" / "IEEE13-series-delta.dss"
BUSES = (
    "rg60", "632", "670", "671", "680", "633", "645", "646",
    "692", "675", "684", "611", "652",
)
SOURCE_ANGLE_DEG = 30.0
MAG_TOL_PU = 3.0e-4
ANGLE_TOL_DEG = 0.02


def opendss_snapshot() -> dict[str, dict[int, tuple[float, float]]]:
    dss.Text.Command("compile " + str(MODEL.resolve()))
    if not dss.Solution.Converged():
        raise RuntimeError("OpenDSS delta variant did not converge")
    result: dict[str, dict[int, tuple[float, float]]] = {}
    for bus in BUSES:
        dss.Circuit.SetActiveBus(bus)
        nodes = dss.Bus.Nodes()
        vals = dss.Bus.puVmagAngle()
        result[bus] = dict(zip(nodes, zip(vals[0::2], vals[1::2])))
    return result


def moonbit_outputs() -> tuple[dict[str, list[float]], dict[str, list[float]]]:
    run = subprocess.run(
        ["moon", "run", "examples/ieee13_delta_demo", "--target", "native"],
        cwd=ROOT, check=True, capture_output=True, text=True, encoding="utf-8",
    )
    mag: dict[str, list[float]] = {}
    ang: dict[str, list[float]] = {}
    for line in run.stdout.splitlines():
        fields = line.split()
        if len(fields) == 4 and fields[0] in BUSES:
            mag[fields[0]] = [float(value) for value in fields[1:]]
        elif len(fields) == 5 and fields[0] == "ang" and fields[1] in BUSES:
            ang[fields[1]] = [float(value) for value in fields[2:]]
    return mag, ang


def ang_diff_deg(a: float, b: float) -> float:
    return abs((a - b + 180.0) % 360.0 - 180.0)


def main() -> int:
    reference = opendss_snapshot()
    moon_mag, moon_ang = moonbit_outputs()
    worst_mag = 0.0
    worst_ang = 0.0
    compared = 0
    for bus in BUSES:
        if bus not in moon_mag:
            raise RuntimeError(f"MoonBit output missing bus {bus}")
        for node, (od_mag, od_ang) in reference[bus].items():
            if node not in (1, 2, 3):
                continue
            mb_mag = moon_mag[bus][node - 1]
            mag_err = abs(mb_mag - od_mag)
            worst_mag = max(worst_mag, mag_err)
            mb_ang_deg = math.degrees(moon_ang[bus][node - 1])
            ang_err = ang_diff_deg(mb_ang_deg, od_ang - SOURCE_ANGLE_DEG)
            worst_ang = max(worst_ang, ang_err)
            compared += 1
            if mag_err > MAG_TOL_PU or ang_err > ANGLE_TOL_DEG:
                print(
                    f"{bus} phase {node}: MoonBit |V|={mb_mag:.9f} / ang="
                    f"{mb_ang_deg:.4f} deg, OpenDSS |V|={od_mag:.9f} / ang="
                    f"{od_ang - SOURCE_ANGLE_DEG:.4f} deg, "
                    f"|dV|={mag_err:.3e}, |dang|={ang_err:.3e}",
                    file=sys.stderr,
                )
                return 1
    print(
        f"IEEE 13 delta profile: PASS ({compared} phases, "
        f"max |dV|={worst_mag:.3e} pu, max |dang|={worst_ang:.3e} deg; "
        f"tol {MAG_TOL_PU} pu / {ANGLE_TOL_DEG} deg)"
    )
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except Exception as error:
        print(f"IEEE-13 delta/OpenDSS comparison failed: {error}", file=sys.stderr)
        raise SystemExit(1)
