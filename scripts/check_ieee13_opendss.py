#!/usr/bin/env python3
"""Compare the documented IEEE-13 series-model profile with OpenDSS."""

from __future__ import annotations

import math
import pathlib
import subprocess
import sys

import opendssdirect as dss

ROOT = pathlib.Path(__file__).resolve().parents[1]
MODEL = ROOT / "cases" / "ieee13" / "IEEE13-series-profile.dss"
BUSES = ("rg60", "632", "670", "671", "680", "633", "645", "646", "692", "675", "684", "611", "652")


def opendss_voltages() -> dict[str, dict[int, float]]:
    dss.Text.Command("compile " + str(MODEL.resolve()))
    if not dss.Solution.Converged():
        raise RuntimeError("OpenDSS did not converge")
    result: dict[str, dict[int, float]] = {}
    for bus in BUSES:
        dss.Circuit.SetActiveBus(bus)
        nodes = dss.Bus.Nodes()
        values = dss.Bus.puVmagAngle()[0::2]
        result[bus] = dict(zip(nodes, values))
    return result


def moonbit_voltages() -> dict[str, list[float]]:
    run = subprocess.run(
        ["moon", "run", "examples/ieee13_demo", "--target", "native"],
        cwd=ROOT, check=True, capture_output=True, text=True, encoding="utf-8",
    )
    result: dict[str, list[float]] = {}
    for line in run.stdout.splitlines():
        fields = line.split()
        if len(fields) == 4 and fields[0] in BUSES:
            result[fields[0]] = [float(value) for value in fields[1:]]
    return result


def main() -> int:
    expected, actual = opendss_voltages(), moonbit_voltages()
    worst = 0.0
    compared = 0
    for bus in BUSES:
        if bus not in actual:
            raise RuntimeError(f"MoonBit output missing {bus}")
        for node, want in expected[bus].items():
            if node not in (1, 2, 3):
                continue
            got = actual[bus][node - 1]
            error = abs(got - want)
            worst = max(worst, error)
            compared += 1
            if not math.isclose(got, want, rel_tol=0.0, abs_tol=3.0e-4):
                print(f"{bus} phase {node}: MoonBit={got:.9f}, OpenDSS={want:.9f}, error={error:.3e}", file=sys.stderr)
                return 1
    print(f"IEEE 13-node series profile: PASS ({compared} voltages, max |error|={worst:.3e} pu)")
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except Exception as error:
        print(f"IEEE-13/OpenDSS comparison failed: {error}", file=sys.stderr)
        raise SystemExit(1)
