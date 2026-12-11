#!/usr/bin/env python3
"""Compare line-to-ground charging capacitance against OpenDSS, by increment.

Why increments and not absolute voltages
----------------------------------------
The wye baseline already agrees with OpenDSS to 4.028e-5 pu on all 32 energized
phases (``check_ieee13_opendss.py``). Turning on the line charging capacitance
of the only two line codes that carry a CMatrix in the official ledger
(mtx606 383.948 nF/mi, mtx607 c1=c0=236 nF/mi) moves phase voltages by about
1.8e-5 pu — smaller than that baseline difference. Comparing absolute values
would therefore be blind to the model: both "charging implemented" and
"charging ignored" land inside the same 3.0e-4 pu tolerance.

So this script compares the **increment** ``|V|_charged - |V|_plain`` on both
sides. The increment is a first-order effect of the element being switched on,
the two solvers are otherwise identical, and they agree on it to ~1e-9 pu.

What is compared
----------------
* OpenDSS: ``IEEE13-series-profile.dss`` (no CMatrix) vs
  ``IEEE13-series-charged.dss`` (mtx606/607 CMatrix enabled). Both compile and
  solve from identical topology, line matrices, loads and shunt capacitors.
* MoonBit: ``examples/ieee13_charging_demo`` prints ``off`` and ``on`` blocks
  from ``case_ieee13_series_profile()`` and
  ``case_ieee13_series_profile_charged()``.

The tolerances below are increment tolerances, not voltage tolerances: 2.0e-7 pu
on each phase increment, plus a floor check that the increment itself is at
least 1.0e-5 pu somewhere, so the comparison cannot pass vacuously when both
sides ignore the capacitance.
"""

from __future__ import annotations

import pathlib
import subprocess
import sys

import opendssdirect as dss

ROOT = pathlib.Path(__file__).resolve().parents[1]
PLAIN = ROOT / "cases" / "ieee13" / "IEEE13-series-profile.dss"
CHARGED = ROOT / "cases" / "ieee13" / "IEEE13-series-charged.dss"
BUSES = ("rg60", "632", "670", "671", "680", "633", "645", "646", "692", "675", "684", "611", "652")
INC_TOL_PU = 2.0e-7
INC_FLOOR_PU = 1.0e-5


def dss_snapshot(model: pathlib.Path) -> dict[str, dict[int, float]]:
    dss.Text.Command("compile " + str(model.resolve()))
    if not dss.Solution.Converged():
        raise RuntimeError(f"OpenDSS did not converge for {model.name}")
    result: dict[str, dict[int, float]] = {}
    for bus in BUSES:
        dss.Circuit.SetActiveBus(bus)
        nodes = dss.Bus.Nodes()
        values = dss.Bus.puVmagAngle()[0::2]
        result[bus] = dict(zip(nodes, values))
    return result


def moonbit_snapshots() -> tuple[dict[str, list[float]], dict[str, list[float]]]:
    run = subprocess.run(
        ["moon", "run", "examples/ieee13_charging_demo", "--target", "native"],
        cwd=ROOT, check=True, capture_output=True, text=True, encoding="utf-8",
    )
    plain: dict[str, list[float]] = {}
    charged: dict[str, list[float]] = {}
    for line in run.stdout.splitlines():
        fields = line.split()
        if len(fields) != 5:
            continue
        tag, bus = fields[0], fields[1]
        if bus not in BUSES:
            continue
        values = [float(v) for v in fields[2:]]
        if tag == "off":
            plain[bus] = values
        elif tag == "on":
            charged[bus] = values
    return plain, charged


def main() -> int:
    dss_plain, dss_charged = dss_snapshot(PLAIN), dss_snapshot(CHARGED)
    mb_plain, mb_charged = moonbit_snapshots()

    worst = 0.0
    worst_at = ""
    largest_increment = 0.0
    largest_at = ""
    compared = 0
    for bus in BUSES:
        if bus not in mb_plain or bus not in mb_charged:
            raise RuntimeError(f"MoonBit output missing {bus}")
        for node in (1, 2, 3):
            if node not in dss_plain[bus] or node not in dss_charged[bus]:
                continue
            if dss_plain[bus][node] == 0.0:
                continue  # open-lateral phase: no energized node on either side
            want = dss_charged[bus][node] - dss_plain[bus][node]
            got = mb_charged[bus][node - 1] - mb_plain[bus][node - 1]
            error = abs(got - want)
            compared += 1
            if abs(want) > largest_increment:
                largest_increment = abs(want)
                largest_at = f"{bus}.{node}"
            if error > worst:
                worst = error
                worst_at = f"{bus}.{node}"
            if error > INC_TOL_PU:
                print(
                    f"{bus} phase {node}: charging increment MoonBit={got:+.6e}, "
                    f"OpenDSS={want:+.6e}, |error|={error:.3e} pu",
                    file=sys.stderr,
                )
                return 1

    if largest_increment < INC_FLOOR_PU:
        print(
            f"line charging made no visible difference (max increment "
            f"{largest_increment:.3e} pu < floor {INC_FLOOR_PU:.1e}); the model "
            f"would not be exercised by this comparison",
            file=sys.stderr,
        )
        return 1

    print(
        f"IEEE 13 line charging increment: PASS ({compared} phases, "
        f"max |increment|={largest_increment:.3e} pu @{largest_at}, "
        f"max |d(increment)|={worst:.3e} pu @{worst_at}, tol {INC_TOL_PU:.1e} pu)"
    )
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except Exception as error:
        print(f"IEEE-13/OpenDSS line-charging comparison failed: {error}", file=sys.stderr)
        raise SystemExit(1)
