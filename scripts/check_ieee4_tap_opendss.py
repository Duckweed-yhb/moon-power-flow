#!/usr/bin/env python3
"""Compare a non-unit transformer tap against OpenDSS on the IEEE 4-bus feeder."""

from __future__ import annotations

import pathlib
import subprocess
import sys

import opendssdirect as dss

ROOT = pathlib.Path(__file__).resolve().parents[1]
MODEL = ROOT / "cases" / "ieee4" / "4Bus-YY-Tap105.DSS"
BUSES = ("sourcebus", "n2", "n3", "n4")


def opendss_voltages() -> dict[str, list[float]]:
    dss.Basic.ClearAll()
    dss.run_command(f'redirect "{MODEL}"')
    if not dss.Solution.Converged():
        raise RuntimeError("OpenDSS did not converge")
    result: dict[str, list[float]] = {}
    for bus in BUSES:
        dss.Circuit.SetActiveBus(bus)
        values = dss.Bus.puVmagAngle()
        result[bus] = [values[i] for i in range(0, len(values), 2)]
    return result


def moonbit_voltages() -> dict[str, list[float]]:
    process = subprocess.run(
        ["moon", "run", "examples/ieee4_tap_demo", "--target", "native"],
        cwd=ROOT, check=True, capture_output=True, text=True, encoding="utf-8",
    )
    result: dict[str, list[float]] = {}
    for line in process.stdout.splitlines():
        fields = line.split()
        if len(fields) == 4 and fields[0] in BUSES:
            result[fields[0]] = [float(value) for value in fields[1:]]
    if set(result) != set(BUSES):
        raise RuntimeError(f"unexpected MoonBit output: {process.stdout}")
    return result


def main() -> int:
    reference = opendss_voltages()
    actual = moonbit_voltages()
    worst = 0.0
    for bus in BUSES:
        if len(reference[bus]) != 3:
            raise RuntimeError(f"expected three phases at {bus}: {reference[bus]}")
        for phase, (got, want) in enumerate(zip(actual[bus], reference[bus]), start=1):
            error = abs(got - want)
            worst = max(worst, error)
            if error > 2.0e-4:
                print(
                    f"{bus} phase {phase}: MoonBit={got:.9f}, "
                    f"OpenDSS={want:.9f}, error={error:.3e}", file=sys.stderr,
                )
    if worst > 2.0e-4:
        raise RuntimeError(f"maximum voltage error {worst:.3e} pu exceeds 2e-4 pu")
    print(
        "IEEE 4-bus tap=1.05 OpenDSS comparison: "
        f"PASS (12 voltages, max |error|={worst:.3e} pu)"
    )
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except (RuntimeError, subprocess.SubprocessError) as error:
        print(f"IEEE tap/OpenDSS comparison failed: {error}", file=sys.stderr)
        raise SystemExit(1)
