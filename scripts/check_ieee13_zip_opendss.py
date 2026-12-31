#!/usr/bin/env python3
"""Compare the IEEE-13 official ZIP profile with OpenDSS.

This is the voltage-sensitive companion to ``check_ieee13_delta_opendss.py``.
Topology, line matrices, shunt capacitors and delta connections match the
delta variant; on both sides the four loads that the official ledger
``cases/ieee13/IEEE13-official.dss`` marks as model=2 / model=5 use the same
voltage-dependent laws:

- 646 delta b-c (230/132 kVA): model=2 constant impedance, V0 = line voltage;
- 692 delta c-a (170/151 kVA): model=5 constant current,   V0 = line voltage;
- 611 wye c    (170/80 kVA):  model=5 constant current,   V0 = 2.4 kV LN;
- 652 wye a    (128/86 kVA):  model=2 constant impedance, V0 = 2.4 kV LN.

All other loads stay at model=1 constant power, identical to the other IEEE 13
profiles.  OpenDSS load model/kW/kvar/kV are read back from opendssdirect and
asserted against the official ledger values before comparing voltages.

Pass criterion (SCOPE §5 M6): per-phase voltage magnitude ``|dV| <= 3.0e-4 p.u.``.
The per-phase angle difference is reported for information.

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
MODEL = ROOT / "cases" / "ieee13" / "IEEE13-series-zip.dss"
FLAT_MODEL = ROOT / "cases" / "ieee13" / "IEEE13-series-delta.dss"
BUSES = (
    "rg60", "632", "670", "671", "680", "633", "645", "646",
    "692", "675", "684", "611", "652",
)
SOURCE_ANGLE_DEG = 30.0
MAG_TOL_PU = 3.0e-4
ANGLE_TOL_DEG = 0.02
# Non-vacuity guard: the ZIP profile must differ measurably from the flattened
# constant-power delta profile on both sides (actual effect ~4.3e-3 p.u.).
ZIP_EFFECT_MIN_PU = 1.0e-5
EXPECTED_LOADS = {
    "646": {"model": 2, "kv": 4.16, "kw": 230.0, "kvar": 132.0},
    "692": {"model": 5, "kv": 4.16, "kw": 170.0, "kvar": 151.0},
    "611c": {"model": 5, "kv": 2.4, "kw": 170.0, "kvar": 80.0},
    "652a": {"model": 2, "kv": 2.4, "kw": 128.0, "kvar": 86.0},
}


def opendss_buses() -> dict[str, dict[int, tuple[float, float]]]:
    result: dict[str, dict[int, tuple[float, float]]] = {}
    for bus in BUSES:
        dss.Circuit.SetActiveBus(bus)
        nodes = dss.Bus.Nodes()
        vals = dss.Bus.puVmagAngle()
        result[bus] = dict(zip(nodes, zip(vals[0::2], vals[1::2])))
    return result


def opendss_flat_snapshot() -> dict[str, dict[int, tuple[float, float]]]:
    dss.Text.Command("compile " + str(FLAT_MODEL.resolve()))
    if not dss.Solution.Converged():
        raise RuntimeError("OpenDSS flattened delta profile did not converge")
    return opendss_buses()


def opendss_snapshot() -> dict[str, dict[int, tuple[float, float]]]:
    dss.Text.Command("compile " + str(MODEL.resolve()))
    if not dss.Solution.Converged():
        raise RuntimeError("OpenDSS official ZIP profile did not converge")
    readback = []
    for name, expected in EXPECTED_LOADS.items():
        dss.Loads.Name(name)
        dss.Circuit.SetActiveElement("load." + name)
        model = int(dss.Loads.Model())
        kv = float(dss.Loads.kV())
        kw = float(dss.Loads.kW())
        kvar = float(dss.Loads.kvar())
        if model != expected["model"]:
            raise RuntimeError(
                f"OpenDSS load {name} model readback={model}, expected "
                f"{expected['model']}"
            )
        if (
            abs(kv - expected["kv"]) > 1.0e-9
            or abs(kw - expected["kw"]) > 1.0e-9
            or abs(kvar - expected["kvar"]) > 1.0e-9
        ):
            raise RuntimeError(
                f"OpenDSS load {name} readback kv/kw/kvar="
                f"{kv}/{kw}/{kvar}, expected {expected}"
            )
        readback.append(f"{name}=model{model}({kv}kV,{kw}kW,{kvar}kvar)")
    print("OpenDSS load readback: " + ", ".join(readback))
    return opendss_buses()


def moonbit_outputs(
    demo: str,
) -> tuple[dict[str, list[float]], dict[str, list[float]]]:
    run = subprocess.run(
        ["moon", "run", demo, "--target", "native"],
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


def max_zip_effect(
    zip_snap: dict[str, dict[str, float]] | dict[str, dict[int, float]],
    flat_snap: dict[str, dict[str, float]] | dict[str, dict[int, float]],
) -> tuple[float, str]:
    worst = 0.0
    loc = ""
    for bus in BUSES:
        for node in (1, 2, 3):
            if node in zip_snap[bus] and node in flat_snap[bus]:
                diff = abs(zip_snap[bus][node] - flat_snap[bus][node])
                if diff > worst:
                    worst = diff
                    loc = f"{bus}.{node}"
    return worst, loc


def main() -> int:
    reference = opendss_snapshot()
    flat_od = opendss_flat_snapshot()
    od_effect, od_effect_loc = max_zip_effect(
        {b: {n: v[0] for n, v in reference[b].items()} for b in BUSES},
        {b: {n: v[0] for n, v in flat_od[b].items()} for b in BUSES},
    )
    moon_mag, moon_ang = moonbit_outputs("examples/ieee13_zip_demo")
    flat_mag, _ = moonbit_outputs("examples/ieee13_delta_demo")
    mb_effect, mb_effect_loc = max_zip_effect(
        {b: dict(enumerate(moon_mag[b], start=1)) for b in BUSES},
        {b: dict(enumerate(flat_mag[b], start=1)) for b in BUSES},
    )
    print(
        f"ZIP vs flattened constant-power delta profile: "
        f"OpenDSS max |dV|={od_effect:.3e} pu @{od_effect_loc}, "
        f"MoonBit max |dV|={mb_effect:.3e} pu @{mb_effect_loc} "
        f"(must exceed {ZIP_EFFECT_MIN_PU:.1e} pu)"
    )
    if od_effect <= ZIP_EFFECT_MIN_PU or mb_effect <= ZIP_EFFECT_MIN_PU:
        print(
            "ZIP profile is indistinguishable from the flattened profile; "
            "refusing to report a vacuous PASS",
            file=sys.stderr,
        )
        return 1
    worst_mag = 0.0
    worst_loc = ""
    worst_detail = ""
    worst_ang = 0.0
    compared = 0
    failures: list[str] = []
    for bus in BUSES:
        if bus not in moon_mag:
            raise RuntimeError(f"MoonBit output missing bus {bus}")
        for node, (od_mag, od_ang) in reference[bus].items():
            if node not in (1, 2, 3):
                continue
            mb_mag = moon_mag[bus][node - 1]
            mag_err = abs(mb_mag - od_mag)
            mb_ang_deg = math.degrees(moon_ang[bus][node - 1])
            ang_err = ang_diff_deg(mb_ang_deg, od_ang - SOURCE_ANGLE_DEG)
            if mag_err > worst_mag:
                worst_mag = mag_err
                worst_loc = f"{bus}.{node}"
                worst_detail = (
                    f"MoonBit |V|={mb_mag:.9f}, OpenDSS |V|={od_mag:.9f}"
                )
            worst_ang = max(worst_ang, ang_err)
            compared += 1
            if mag_err > MAG_TOL_PU:
                failures.append(
                    f"{bus}.{node}: MoonBit |V|={mb_mag:.9f}, "
                    f"OpenDSS |V|={od_mag:.9f}, |dV|={mag_err:.3e}"
                )
    if failures:
        for line in failures:
            print(line, file=sys.stderr)
        print(
            f"IEEE 13 official ZIP profile: FAIL ({compared} phases, "
            f"max |dV|={worst_mag:.3e} pu @{worst_loc} [{worst_detail}], "
            f"max |dang|={worst_ang:.3e} deg; tol {MAG_TOL_PU} pu)"
        )
        return 1
    print(
        f"IEEE 13 official ZIP profile: PASS ({compared} phases, "
        f"max |dV|={worst_mag:.3e} pu @{worst_loc} [{worst_detail}], "
        f"max |dang|={worst_ang:.3e} deg; tol {MAG_TOL_PU} pu / "
        f"{ANGLE_TOL_DEG} deg info)"
    )
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except Exception as error:
        print(f"IEEE-13 ZIP/OpenDSS comparison failed: {error}", file=sys.stderr)
        raise SystemExit(1)
