#!/usr/bin/env python3
"""Compare the IEEE-13 xfm1 cross-base profile with OpenDSS (magnitude + angle).

This is the multi-base companion to ``check_ieee13_opendss.py``. Topology, line
matrices, shunt capacitors and wye loads match the wye baseline profile; the
633->634 4.16/0.48 kV 500 kVA wye-wye transformer (xfm1) and the three 634 wye
loads are now enabled on both sides.

Two voltage zones are declared: 4.16 kV upstream and 0.48 kV downstream, with a
shared 5 MVA three-phase capacity base. OpenDSS ``Bus.puVmagAngle`` at 634 is
already on the 0.48 kV base, so the comparison is like-for-like without any
rescaling on either side.

Nameplate reading: OpenDSS ``%Rs`` is per winding. xfm1 declares
``%Rs=[0.55, 0.55]``, so the total series resistance is 1.1%, not 0.55%;
``XHL=2.0`` is the total H-L leakage reactance. The MoonBit side sums the two
winding resistances in ``TxNameplate::from_windings``.

The third variant (``wye-asym-winding``) keeps the same topology but declares
``%Rs=[0.55, 0.85]`` (total 1.4%). Because the official nameplate has two equal
windings, the equal-nameplate variants alone cannot tell "sum both windings"
from "take one winding"; this variant can. Measured on the OpenDSS side, the
result depends only on the series total: ``%Rs=[0.55,0.55]``, ``[1.1,0.0]`` and
``[0.0,1.1]`` give bit-identical voltages, and different per-winding kVA bases
(``kVAs=[500,250]``) change nothing either.

Modeling boundaries unchanged from the wye baseline: the three regulators with
RegControl (LDC) and line shunt capacitance are bypassed; loads are flattened to
constant power (model=1) on both sides.

Reference frame: the DSS source declares ``angle=30`` (phase A at 30 deg), while
the MoonBit root phasor uses phase A at 0 deg. OpenDSS angles are shifted back by
``SOURCE_ANGLE_DEG`` before comparison.
"""

from __future__ import annotations

import math
import pathlib
import subprocess
import sys

import opendssdirect as dss

ROOT = pathlib.Path(__file__).resolve().parents[1]
# 两个变体共用同一套容差与解析逻辑：星形负荷基线 + 671/646/692 三角负荷变体。
VARIANTS = (
    ("wye", "IEEE13-series-xfm1.dss", "ieee13_xfm1_demo"),
    ("delta", "IEEE13-series-xfm1-delta.dss", "ieee13_xfm1_delta_demo"),
    # 逐绕组 %R 不相等（0.55 / 0.85，串联总 1.4）：官方铭牌两绕组恰好相等，
    # 只比对等值铭牌区分不了「求和」与「只取一个绕组」。
    ("wye-asym-winding", "IEEE13-series-xfm1-asym.dss", "ieee13_xfm1_asym_demo"),
)
BUSES = (
    "rg60", "632", "670", "671", "680", "633", "645", "646",
    "692", "675", "684", "611", "652", "634",
)
SOURCE_ANGLE_DEG = 30.0
MAG_TOL_PU = 3.0e-4
ANGLE_TOL_DEG = 0.02
# 副边相电压物理读数容差（kV）。两侧都用 0.48/sqrt(3) kV LN 基准。
KV_TOL = 3.0e-5


def opendss_snapshot(model: pathlib.Path) -> dict[str, dict[int, tuple[float, float]]]:
    dss.Text.Command("compile " + str(model.resolve()))
    if not dss.Solution.Converged():
        raise RuntimeError(f"OpenDSS did not converge for {model.name}")
    result: dict[str, dict[int, tuple[float, float]]] = {}
    for bus in BUSES:
        dss.Circuit.SetActiveBus(bus)
        nodes = dss.Bus.Nodes()
        vals = dss.Bus.puVmagAngle()
        result[bus] = dict(zip(nodes, zip(vals[0::2], vals[1::2])))
    return result


def opendss_634_kv() -> list[float]:
    """634 逐相电压幅值（kV LN），由 OpenDSS 实际基准换算，不用硬编码常数。"""
    dss.Circuit.SetActiveBus("634")
    base_ln_kv = dss.Bus.kVBase()
    nodes = dss.Bus.Nodes()
    vals = dss.Bus.puVmagAngle()
    by_node = dict(zip(nodes, vals[0::2]))
    return [by_node[n] * base_ln_kv for n in (1, 2, 3)]


def moonbit_outputs(demo: str) -> tuple[dict, dict, list[float]]:
    run = subprocess.run(
        ["moon", "run", "examples/" + demo, "--target", "native"],
        cwd=ROOT, check=True, capture_output=True, text=True, encoding="utf-8",
    )
    mag: dict[str, list[float]] = {}
    ang: dict[str, list[float]] = {}
    kv634: list[float] = []
    for line in run.stdout.splitlines():
        fields = line.split()
        if len(fields) == 4 and fields[0] in BUSES:
            mag[fields[0]] = [float(v) for v in fields[1:]]
        elif len(fields) == 5 and fields[0] == "ang" and fields[1] in BUSES:
            ang[fields[1]] = [float(v) for v in fields[2:]]
        elif len(fields) == 4 and fields[0] == "kv634":
            kv634 = [float(v) for v in fields[1:]]
    return mag, ang, kv634


def ang_diff_deg(a: float, b: float) -> float:
    return abs((a - b + 180.0) % 360.0 - 180.0)


def check_variant(label: str, dss_name: str, demo: str) -> int:
    reference = opendss_snapshot(ROOT / "cases" / "ieee13" / dss_name)
    ref_kv = opendss_634_kv()
    moon_mag, moon_ang, moon_kv = moonbit_outputs(demo)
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
                    f"[{label}] {bus} phase {node}: MoonBit |V|={mb_mag:.9f} / ang="
                    f"{mb_ang_deg:.4f} deg, OpenDSS |V|={od_mag:.9f} / ang="
                    f"{od_ang - SOURCE_ANGLE_DEG:.4f} deg, "
                    f"|dV|={mag_err:.3e}, |dang|={ang_err:.3e}",
                    file=sys.stderr,
                )
                return 1

    if len(moon_kv) != 3:
        raise RuntimeError("MoonBit output missing kv634 physical readout")
    worst_kv = 0.0
    for i in range(3):
        err = abs(moon_kv[i] - ref_kv[i])
        worst_kv = max(worst_kv, err)
        if err > KV_TOL:
            print(
                f"[{label}] 634 phase {i + 1} kV LN: MoonBit={moon_kv[i]:.9f}, "
                f"OpenDSS={ref_kv[i]:.9f}, |dkV|={err:.3e}",
                file=sys.stderr,
            )
            return 1

    print(
        f"IEEE 13 xfm1 cross-base [{label}]: PASS ({compared} phases, "
        f"max |dV|={worst_mag:.3e} pu, max |dang|={worst_ang:.3e} deg; "
        f"tol {MAG_TOL_PU} pu / {ANGLE_TOL_DEG} deg)"
    )
    print(
        f"634 physical readout [{label}]: PASS (max |dkV|={worst_kv:.3e} kV LN, "
        f"tol {KV_TOL} kV)"
    )
    return 0


def main() -> int:
    for label, dss_name, demo in VARIANTS:
        if check_variant(label, dss_name, demo) != 0:
            return 1
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except Exception as error:
        print(f"IEEE-13 xfm1/OpenDSS comparison failed: {error}", file=sys.stderr)
        raise SystemExit(1)