#!/usr/bin/env python3
"""Best-effort pandapower cross-check of the IEEE-13 wye baseline profile.

Purpose
-------
OpenDSS is the first independent reference implementation (see
``check_ieee13_opendss.py`` / ``check_ieee13_angles_opendss.py``). This
script stands up the same IEEE-13 wye baseline a second time in pandapower
3-phase (``runpp_3ph``) and compares per-phase voltage magnitude and angle
against the MoonBit ``examples/ieee13_demo`` output, on the same 32
energized phases, with the same tolerances: magnitude 3.0e-4 p.u., angle
0.02 deg.

Status (2026-12-08, local run)
------------------------------
The best-effort pandapower model **does not meet the tolerance**. Over the
32 energized phases the worst magnitude error is about 1.34e-1 p.u. and the
worst angle error about 3.33 deg; pandapower voltages sit systematically
low. This is therefore NOT accepted as a second-implementation evidence
point. The script returns exit code 1 when any energized phase exceeds the
tolerance; it does not loosen the tolerance and does not record the run as
passing.

Modeling boundaries that keep this from being a faithful same-input
realization (see ``docs/VERIFICATION.md`` §6.2):

* pandapower lines are sequence-domain scalar R/X; the IEEE-13 explicit
  3x3 phase-impedance mutuals (off-diagonal terms of the DSS R/X matrices)
  cannot be entered and are dropped in this model.
* there is no asymmetric shunt element, so the 611.3 single-phase 100 kvar
  capacitor (cap2) cannot be represented and is omitted; cap1 (675, 600 kvar
  three-phase) is entered as a balanced shunt.
* pandapower has no per-phase open-lateral switch concept; a busbar behind
  an open phase still carries energized voltage on that phase, so the
  comparison skips phases the MoonBit baseline records as de-energized
  (magnitude 0).
* pandapower solves the positive/negative/zero sequence networks and
  reconstructs phase quantities; it is a different numerical path from the
  phase-domain forward/backward sweep in this library and from OpenDSS.

This script is intentionally NOT wired into the CI examples job: a known
tolerance violation must not gate CI.
"""

from __future__ import annotations

import math
import pathlib
import subprocess
import sys

import pandapower as pp

ROOT = pathlib.Path(__file__).resolve().parents[1]

BUSES = (
    "rg60", "632", "670", "671", "680", "633", "645", "646",
    "692", "675", "684", "611", "652",
)
IDX = {bus: i for i, bus in enumerate(BUSES)}
SOURCE_ANGLE_DEG = 30.0
MAG_TOL_PU = 3.0e-4
ANGLE_TOL_DEG = 0.02

FT_TO_KM = 0.0003048
MI_TO_KM = 1.609344


def build_pandapower_net():
    """Reconstruct the IEEE-13 wye baseline in pandapower 3-phase."""
    net = pp.create_empty_network()
    for bus in BUSES:
        pp.create_bus(net, vn_kv=4.16, name=bus)

    eg = pp.create_ext_grid(net, bus=IDX["rg60"], vm_pu=1.0, va_degree=30.0)
    net.ext_grid.loc[eg, "s_sc_max_mva"] = 100000.0
    net.ext_grid.loc[eg, "rx_max"] = 0.1
    net.ext_grid.loc[eg, "x0x_max"] = 1.0
    net.ext_grid.loc[eg, "r0x0_max"] = 0.1

    def line(from_bus, to_bus, r_diag, x_diag, feet):
        # Scalar positive-sequence self impedance: mean diagonal. The
        # off-diagonal mutuals have no pandapower line column and are dropped.
        r_km = (sum(r_diag) / len(r_diag)) / MI_TO_KM
        x_km = (sum(x_diag) / len(x_diag)) / MI_TO_KM
        pp.create_line_from_parameters(
            net, IDX[from_bus], IDX[to_bus], length_km=feet * FT_TO_KM,
            r_ohm_per_km=r_km, x_ohm_per_km=x_km, c_nf_per_km=0.0,
            max_i_ka=1.0, r0_ohm_per_km=r_km, x0_ohm_per_km=x_km,
            c0_nf_per_km=0.0,
        )

    # LineCode self impedances (Ω/mi) transcribed from the official DSS.
    r601 = [0.3465, 0.3375, 0.3414]
    x601 = [1.0179, 1.0478, 1.0348]
    r602 = [0.7526, 0.7475, 0.7436]
    x602 = [1.1814, 1.1983, 1.2112]
    r603 = [1.3238, 1.3294]
    x603 = [1.3569, 1.3471]
    r606 = [0.791721, 0.781649, 0.791721]
    x606 = [0.438352, 0.396697, 0.438352]

    line("rg60", "632", r601, x601, 2000)
    line("632", "670", r601, x601, 667)
    line("670", "671", r601, x601, 1333)
    line("671", "680", r601, x601, 1000)
    line("632", "633", r602, x602, 500)
    line("632", "645", r603, x603, 500)
    line("645", "646", r603, x603, 300)
    # 671 -> 692 near-zero impedance tie.
    pp.create_line_from_parameters(
        net, IDX["671"], IDX["692"], length_km=1.0,
        r_ohm_per_km=1e-4, x_ohm_per_km=1e-6, c_nf_per_km=0.0, max_i_ka=1.0,
        r0_ohm_per_km=1e-4, x0_ohm_per_km=1e-6, c0_nf_per_km=0.0,
    )
    line("692", "675", r606, x606, 500)
    line("671", "684", r603, x603, 300)
    line("684", "611", [1.3292], [1.3475], 300)
    line("684", "652", [1.3425], [0.5124], 800)

    def asym_load(bus, pa=0.0, pb=0.0, pc=0.0, qa=0.0, qb=0.0, qc=0.0):
        pp.create_asymmetric_load(
            net, bus=IDX[bus], p_a_mw=pa, p_b_mw=pb, p_c_mw=pc,
            q_a_mvar=qa, q_b_mvar=qb, q_c_mvar=qc, type="wye",
        )

    # Per-phase wye loads, transcribed from the baseline DSS (kW / kvar).
    asym_load("670", 0.017, 0.066, 0.117, 0.010, 0.038, 0.068)
    asym_load("645", pb=0.170, qb=0.125)
    asym_load("671", 0.385, 0.385, 0.385, 0.220, 0.220, 0.220)
    asym_load("692", 170 / 3 / 1000, 170 / 3 / 1000, 170 / 3 / 1000,
              151 / 3 / 1000, 151 / 3 / 1000, 151 / 3 / 1000)
    asym_load("675", 0.485, 0.068, 0.290, 0.190, 0.060, 0.212)
    asym_load("611", pc=0.170, qc=0.080)
    asym_load("652", pa=0.128, qa=0.086)

    # cap1: 675 three-phase 600 kvar balanced shunt. In pandapower a shunt's
    # reactive power is negative for a capacitor (positive = inductive
    # consumption); see create_shunt_as_capacitor. cap2 (611.3 single-phase
    # 100 kvar) has no asymmetric shunt element and is omitted.
    pp.create_shunt(net, bus=IDX["675"], q_mvar=-0.600, p_mw=0.0)

    pp.runpp_3ph(net)
    return net


def moonbit_outputs():
    run = subprocess.run(
        ["moon", "run", "examples/ieee13_demo", "--target", "native"],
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


def angle_diff_deg(a: float, b: float) -> float:
    return abs((a - b + 180.0) % 360.0 - 180.0)


def main() -> int:
    net = build_pandapower_net()
    result = net.res_bus_3ph
    moon_mag, moon_ang = moonbit_outputs()

    worst_mag = 0.0
    worst_ang = 0.0
    compared = 0
    over: list[str] = []

    for i, bus in enumerate(BUSES):
        row = result.iloc[i]
        pp_mag = [row.vm_a_pu, row.vm_b_pu, row.vm_c_pu]
        pp_ang = [
            row.va_a_degree - SOURCE_ANGLE_DEG,
            row.va_b_degree - SOURCE_ANGLE_DEG,
            row.va_c_degree - SOURCE_ANGLE_DEG,
        ]
        for phase in range(3):
            # Skip de-energized open-lateral phases the baseline records as 0.
            if moon_mag[bus][phase] == 0.0:
                continue
            mag_err = abs(moon_mag[bus][phase] - pp_mag[phase])
            ang_err = angle_diff_deg(math.degrees(moon_ang[bus][phase]), pp_ang[phase])
            worst_mag = max(worst_mag, mag_err)
            worst_ang = max(worst_ang, ang_err)
            compared += 1
            if mag_err > MAG_TOL_PU or ang_err > ANGLE_TOL_DEG:
                over.append(
                    f"{bus} phase {phase + 1}: MoonBit={moon_mag[bus][phase]:.5f}, "
                    f"pandapower={pp_mag[phase]:.5f}, |dV|={mag_err:.3e}, "
                    f"|dang|={ang_err:.3e} deg"
                )

    print(
        f"IEEE 13 wye baseline vs pandapower: {compared} energized phases, "
        f"max |dV|={worst_mag:.3e} pu, max |dang|={worst_ang:.3e} deg "
        f"(tol {MAG_TOL_PU} pu / {ANGLE_TOL_DEG} deg)"
    )
    if over:
        print(f"pandapower cross-check: FAIL ({len(over)} phases outside tolerance)", file=sys.stderr)
        for line in over:
            print("  " + line, file=sys.stderr)
        return 1
    print("pandapower cross-check: PASS")
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except Exception as error:
        print(f"IEEE-13/pandapower comparison failed: {error}", file=sys.stderr)
        raise SystemExit(1)
