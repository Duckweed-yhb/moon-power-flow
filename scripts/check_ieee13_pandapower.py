#!/usr/bin/env python3
"""Attribution cross-check of the IEEE-13 wye baseline against pandapower 3-phase.

Status: KNOWN DIFFERENCE, not an accepted pass
----------------------------------------------
OpenDSS is the first independent reference implementation
(``check_ieee13_opendss.py`` and friends, agreement 4.0e-5 pu). This script
stands the same IEEE-13 wye baseline up a second time in pandapower
(``runpp_3ph``) and reports three numbers on the same 32 energized phases:

    unaligned   the model used before this revision: line series impedance taken
                as the *phase self impedance* (mean of the R/X matrix diagonal),
                zero sequence set equal to positive sequence
    aligned     series impedance taken as the *positive-sequence self impedance*
                of the 3x3 phase matrix, ``z1 = (Zaa+Zbb+Zcc - Zab-Zac-Zbc)/3``,
                with ``z0 = (Zaa+Zbb+Zcc + 2(Zab+Zac+Zbc))/3``
    residual    the part that pandapower cannot express at all

Taking the phase self impedance as ``z1`` overstates the positive-sequence
series impedance by 1/0.574 … 1/0.708 on the IEEE-13 line codes (mutual
coupling reduces it), which is where most of the former 7.8e-2 pu gap came
from. With the sequence impedance fixed the residual drops to ~1.2e-2 pu, and
what remains is structural:

* pandapower lines carry scalar sequence R/X only, so the off-diagonal entries
  of ``Z012`` (i.e. the untransposed coupling: |z12| = 0.073 Ω/mi against
  |z1| = 0.625 Ω/mi on mtx601) have no place to go. Those terms are exactly the
  phase-to-phase redistribution this feeder needs: the aligned residual is one
  sign on phase a and the opposite on b/c.
* there is no per-phase shunt element, so cap2 (611.3, single-phase 100 kvar)
  cannot be represented. Entering it as an asymmetric constant-Q load was
  measured too: it makes the residual *worse* (1.81e-2 pu), so it is omitted
  rather than approximated.
* pandapower has no open-phase switch concept, so phases the MoonBit baseline
  records as de-energized carry voltage on the pandapower side; they are
  skipped, not compared.

The OpenDSS tolerances (3.0e-4 pu / 0.02 deg) are therefore *not* met, and this
script does not claim they are. It exits 0 only while the residual stays inside
the documented attribution bound (2.0e-2 pu / 0.6 deg), so the attribution
itself becomes a regression guard: a future change that silently moved the
comparison away from this explanation would fail here.

The OpenDSS comparisons are not used to compensate for this gap; each reference
implementation is reported on its own terms.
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
# 归因上界：口径对齐后的残差不得越出这一条，否则说明归因不再成立。
RESIDUAL_MAG_PU = 2.0e-2
RESIDUAL_ANGLE_DEG = 0.6

FT_TO_KM = 0.0003048
MI_TO_KM = 1.609344

# 官方 mtx601..607 的相阻抗矩阵（Ω/mi），逐行照抄 cases/ieee13/IEEE13-series-profile.dss。
RMAT = {
    "601": [[0.3465, 0.1560, 0.1580], [0.1560, 0.3375, 0.1535], [0.1580, 0.1535, 0.3414]],
    "602": [[0.7526, 0.1580, 0.1560], [0.1580, 0.7475, 0.1535], [0.1560, 0.1535, 0.7436]],
    "603": [[1.3238, 0.2066], [0.2066, 1.3294]],
    "604": [[1.3238, 0.2066], [0.2066, 1.3294]],
    "605": [[1.3292]],
    "606": [[0.791721, 0.318476, 0.28345], [0.318476, 0.781649, 0.318476], [0.28345, 0.318476, 0.791721]],
    "607": [[1.3425]],
}
XMAT = {
    "601": [[1.0179, 0.5017, 0.4236], [0.5017, 1.0478, 0.3849], [0.4236, 0.3849, 1.0348]],
    "602": [[1.1814, 0.4236, 0.5017], [0.4236, 1.1983, 0.3849], [0.5017, 0.3849, 1.2112]],
    "603": [[1.3569, 0.4591], [0.4591, 1.3471]],
    "604": [[1.3569, 0.4591], [0.4591, 1.3471]],
    "605": [[1.3475]],
    "606": [[0.438352, 0.0276838, -0.0184204], [0.0276838, 0.396697, 0.0276838], [-0.0184204, 0.0276838, 0.438352]],
    "607": [[0.5124]],
}

# (from, to, linecode, feet)
LINES = (
    ("rg60", "632", "601", 2000),
    ("632", "670", "601", 667),
    ("670", "671", "601", 1333),
    ("671", "680", "601", 1000),
    ("632", "633", "602", 500),
    ("632", "645", "603", 500),
    ("645", "646", "603", 300),
    ("692", "675", "606", 500),
    ("671", "684", "604", 300),
    ("684", "611", "605", 300),
    ("684", "652", "607", 800),
)


def z_complex(code: str) -> list[list[complex]]:
    return [
        [complex(RMAT[code][i][j], XMAT[code][i][j]) for j in range(len(RMAT[code][i]))]
        for i in range(len(RMAT[code]))
    ]


def series_impedance(code: str, aligned: bool) -> tuple[complex, complex]:
    """(z_positive, z_zero) Ω/mi for one line code.

    ``aligned=False`` reproduces the former model: the phase self impedance
    (mean of the diagonal) used as the positive-sequence impedance, with the
    zero sequence set equal to it.
    """
    z = z_complex(code)
    n = len(z)
    diag = sum(z[i][i] for i in range(n)) / n
    if n == 1:
        return diag, diag
    off = (sum(sum(row) for row in z) - sum(z[i][i] for i in range(n))) / (n * (n - 1))
    if not aligned:
        return diag, diag
    if n == 3:
        total = sum(z[i][i] for i in range(3))
        mutual = sum(z[i][j] for i in range(3) for j in range(3) if i != j) / 2.0
        return (total - mutual) / 3.0, (total + 2.0 * mutual) / 3.0
    # 两相码：没有「正序」可言，保持自阻抗（与未对齐口径一致），只对三相码对齐。
    return diag, diag


def build_net(aligned: bool):
    net = pp.create_empty_network()
    for bus in BUSES:
        pp.create_bus(net, vn_kv=4.16, name=bus)

    eg = pp.create_ext_grid(net, bus=IDX["rg60"], vm_pu=1.0, va_degree=30.0)
    net.ext_grid.loc[eg, "s_sc_max_mva"] = 100000.0
    net.ext_grid.loc[eg, "rx_max"] = 0.1
    net.ext_grid.loc[eg, "x0x_max"] = 1.0
    net.ext_grid.loc[eg, "r0x0_max"] = 0.1

    for from_bus, to_bus, code, feet in LINES:
        z1, z0 = series_impedance(code, aligned)
        pp.create_line_from_parameters(
            net, IDX[from_bus], IDX[to_bus], length_km=feet * FT_TO_KM,
            r_ohm_per_km=z1.real / MI_TO_KM, x_ohm_per_km=z1.imag / MI_TO_KM,
            c_nf_per_km=0.0, max_i_ka=1.0,
            r0_ohm_per_km=z0.real / MI_TO_KM, x0_ohm_per_km=z0.imag / MI_TO_KM,
            c0_nf_per_km=0.0,
        )
    # 671 -> 692 near-zero impedance tie.
    pp.create_line_from_parameters(
        net, IDX["671"], IDX["692"], length_km=1.0,
        r_ohm_per_km=1e-4, x_ohm_per_km=1e-6, c_nf_per_km=0.0, max_i_ka=1.0,
        r0_ohm_per_km=1e-4, x0_ohm_per_km=1e-6, c0_nf_per_km=0.0,
    )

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

    # cap1: 675 three-phase 600 kvar balanced shunt. pandapower takes a
    # capacitor as negative reactive power (positive = inductive consumption).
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


def sweep(aligned: bool):
    """(max |dV|, max |dang|, worst magnitude bus, per-bus residuals)."""
    net = build_net(aligned)
    result = net.res_bus_3ph
    moon_mag, moon_ang = moonbit_outputs()

    worst_mag = 0.0
    worst_ang = 0.0
    worst_bus = ""
    residual: dict[str, list[float]] = {}
    compared = 0
    for i, bus in enumerate(BUSES):
        row = result.iloc[i]
        pp_mag = [row.vm_a_pu, row.vm_b_pu, row.vm_c_pu]
        pp_ang = [
            row.va_a_degree - SOURCE_ANGLE_DEG,
            row.va_b_degree - SOURCE_ANGLE_DEG,
            row.va_c_degree - SOURCE_ANGLE_DEG,
        ]
        residual[bus] = []
        for phase in range(3):
            # Skip de-energized open-lateral phases the baseline records as 0.
            if moon_mag[bus][phase] == 0.0:
                residual[bus].append(0.0)
                continue
            mag_err = moon_mag[bus][phase] - pp_mag[phase]
            ang_err = angle_diff_deg(
                math.degrees(moon_ang[bus][phase]), pp_ang[phase]
            )
            residual[bus].append(mag_err)
            compared += 1
            if abs(mag_err) > worst_mag:
                worst_mag = abs(mag_err)
                worst_bus = f"{bus}.{phase + 1}"
            worst_ang = max(worst_ang, ang_err)
    return worst_mag, worst_ang, worst_bus, residual, compared


def main() -> int:
    unaligned_mag, unaligned_ang, _, _, compared = sweep(False)
    aligned_mag, aligned_ang, worst_bus, residual, _ = sweep(True)

    print(
        f"IEEE 13 wye baseline vs pandapower 3-phase ({compared} energized phases)"
    )
    print(
        f"  unaligned (phase self impedance as z1): max |dV|={unaligned_mag:.3e} pu, "
        f"max |dang|={unaligned_ang:.3e} deg"
    )
    print(
        f"  aligned   (sequence z1 from the 3x3 matrix): max |dV|={aligned_mag:.3e} pu "
        f"@{worst_bus}, max |dang|={aligned_ang:.3e} deg"
    )
    print("  per-bus residual of the aligned model (MoonBit - pandapower, pu):")
    for bus in BUSES:
        cells = " ".join(
            "   ----   " if value == 0.0 else f"{value:+.3e}"
            for value in residual[bus]
        )
        print(f"    {bus:>5}  {cells}")

    if aligned_mag > RESIDUAL_MAG_PU or aligned_ang > RESIDUAL_ANGLE_DEG:
        print(
            f"pandapower attribution check: FAIL (aligned residual {aligned_mag:.3e} pu / "
            f"{aligned_ang:.3e} deg exceeds the documented attribution bound "
            f"{RESIDUAL_MAG_PU:.1e} pu / {RESIDUAL_ANGLE_DEG:.1e} deg; the written "
            f"explanation no longer holds)",
            file=sys.stderr,
        )
        return 1

    print(
        "pandapower cross-check: KNOWN-DIFFERENCE "
        f"(residual {aligned_mag:.3e} pu > OpenDSS tolerance {MAG_TOL_PU:.1e} pu; "
        "attributed to sequence-scalar lines and the missing per-phase shunt, "
        "see docs/VERIFICATION.md 3.2/6.2; NOT accepted as second-implementation "
        "evidence)"
    )
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except Exception as error:
        print(f"IEEE-13/pandapower comparison failed: {error}", file=sys.stderr)
        raise SystemExit(1)
