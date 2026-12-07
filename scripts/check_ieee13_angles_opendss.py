#!/usr/bin/env python3
"""Compare per-phase voltage angles (not magnitudes) against OpenDSS.

Magnitude comparison lives in ``check_ieee13_opendss.py``; this script adds the
angle dimension on the same series-profile feeder, including the single-phase
load nodes 611 (phase c) and 652 (phase a) and the two-phase node 645.

Reference frame: the DSS source declares ``angle=30`` (phase A at 30 deg), while
the MoonBit root phasor uses phase A at 0 deg. OpenDSS reported angles are
shifted back by ``SOURCE_ANGLE_DEG`` before comparison, so both sides share the
same root reference.

Angle tolerance: 0.02 deg (~3.5e-4 rad). It follows from the magnitude
tolerance 3.0e-4 p.u. divided by the lowest nominal connected voltage
(~0.87 p.u.): |delta theta| <= delta|V|/|V| ~= 3.45e-4 rad ~= 0.0198 deg,
rounded up to 0.02 deg. The same modeling-boundary basis as the magnitude
check applies: the two shunt capacitors are included on both sides; the
regulator, the 634 transformer and line shunt capacitance are omitted, and
delta-wye loads are converted to equal-total-power wye).
"""

from __future__ import annotations

import math
import pathlib
import subprocess
import sys

import opendssdirect as dss

ROOT = pathlib.Path(__file__).resolve().parents[1]
MODEL = ROOT / "cases" / "ieee13" / "IEEE13-series-profile.dss"
BUSES = (
    "rg60", "632", "670", "671", "680", "633", "645", "646",
    "692", "675", "684", "611", "652",
)
SOURCE_ANGLE_DEG = 30.0
ANGLE_TOL_DEG = 0.02


def ang_diff_deg(a: float, b: float) -> float:
    """Absolute wrapped angle difference in degrees, in [0, 180]."""
    return abs((a - b + 180.0) % 360.0 - 180.0)


def opendss_angles() -> dict[str, dict[int, float]]:
    dss.Text.Command("compile " + str(MODEL.resolve()))
    if not dss.Solution.Converged():
        raise RuntimeError("OpenDSS did not converge")
    result: dict[str, dict[int, float]] = {}
    for bus in BUSES:
        dss.Circuit.SetActiveBus(bus)
        nodes = dss.Bus.Nodes()
        angles = dss.Bus.puVmagAngle()[1::2]
        result[bus] = {
            node: angle - SOURCE_ANGLE_DEG for node, angle in zip(nodes, angles)
        }
    return result


def moonbit_angles() -> dict[str, list[float]]:
    run = subprocess.run(
        ["moon", "run", "examples/ieee13_demo", "--target", "native"],
        cwd=ROOT, check=True, capture_output=True, text=True, encoding="utf-8",
    )
    result: dict[str, list[float]] = {}
    for line in run.stdout.splitlines():
        fields = line.split()
        # Angle lines start with the literal `ang` marker; magnitude lines use
        # the bus name as the first field, so the two cannot collide.
        if len(fields) == 5 and fields[0] == "ang" and fields[1] in BUSES:
            result[fields[1]] = [float(value) for value in fields[2:]]
    return result


def main() -> int:
    reference = opendss_angles()
    actual = moonbit_angles()
    worst = 0.0
    compared = 0
    for bus in BUSES:
        if bus not in actual:
            raise RuntimeError(f"unexpected MoonBit output: missing angle line for {bus}")
        for node, want in reference[bus].items():
            if node not in (1, 2, 3):
                continue
            got_rad = actual[bus][node - 1]
            got_deg = math.degrees(got_rad)
            error = ang_diff_deg(got_deg, want)
            worst = max(worst, error)
            compared += 1
            if error > ANGLE_TOL_DEG:
                print(
                    f"{bus} phase {node}: MoonBit={got_deg:.4f} deg, "
                    f"OpenDSS={want:.4f} deg, error={error:.3e} deg",
                    file=sys.stderr,
                )
                return 1
    print(
        f"IEEE 13-node angle comparison: PASS ({compared} phases, "
        f"max |angle error|={worst:.3e} deg, tol {ANGLE_TOL_DEG} deg)"
    )
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except Exception as error:
        print(f"IEEE-13 angle/OpenDSS comparison failed: {error}", file=sys.stderr)
        raise SystemExit(1)
