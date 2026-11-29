#!/usr/bin/env python3
"""Compare MoonBit against OpenDSS on the IEEE 4-bus Y-Y test feeder."""

from __future__ import annotations

import math
import pathlib
import subprocess
import sys

import opendssdirect as dss

ROOT = pathlib.Path(__file__).resolve().parents[1]
MODEL = ROOT / "cases" / "ieee4" / "4Bus-YY-Bal.DSS"
BUSES = ("sourcebus", "n2", "n3", "n4")


def opendss_voltages() -> dict[str, list[float]]:
    dss.Text.Command("compile " + str(MODEL.resolve()))
    if not dss.Solution.Converged():
        raise RuntimeError("OpenDSS did not converge")
    result = {}
    for bus in BUSES:
        dss.Circuit.SetActiveBus(bus)
        values = dss.Bus.puVmagAngle()
        result[bus] = values[0::2]
    return result


def moonbit_voltages() -> dict[str, list[float]]:
    run = subprocess.run(
        ["moon", "run", "examples/ieee4_demo", "--target", "native"],
        cwd=ROOT, check=True, capture_output=True, text=True, encoding="utf-8",
    )
    result = {}
    for line in run.stdout.splitlines():
        fields = line.split()
        if len(fields) == 4 and fields[0] in BUSES:
            result[fields[0]] = [float(value) for value in fields[1:]]
    return result


def main() -> int:
    expected, actual = opendss_voltages(), moonbit_voltages()
    worst = 0.0
    for bus in BUSES:
        if bus not in actual:
            print(f"MoonBit output missing {bus}", file=sys.stderr)
            return 1
        for phase, (got, want) in enumerate(zip(actual[bus], expected[bus]), 1):
            error = abs(got - want)
            worst = max(worst, error)
            if not math.isclose(got, want, rel_tol=0.0, abs_tol=1.5e-4):
                print(f"{bus} phase {phase}: MoonBit={got:.9f}, OpenDSS={want:.9f}, error={error:.3e}", file=sys.stderr)
                return 1
    print(f"IEEE 4-bus Y-Y OpenDSS comparison: PASS (12 voltages, max |error|={worst:.3e} pu)")
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except Exception as error:
        print(f"IEEE/OpenDSS comparison failed: {error}", file=sys.stderr)
        raise SystemExit(1)
