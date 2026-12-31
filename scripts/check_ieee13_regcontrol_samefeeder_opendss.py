#!/usr/bin/env python3
"""M8: same-feeder OpenDSS RegControl comparison against the MoonBit LDC loop.

The original fifth comparison (``check_ieee13_regcontrol_opendss.py``) compares
two different downstream networks: the full official feeder on the OpenDSS side
and the flattened series-model regulator profile on the MoonBit side. Its
2-tap / 0.02 pu bound is therefore only a regression bound and the verdict is
``KNOWN-DIFFERENCE`` (docs/VERIFICATION.md §3.6).

This script implements the falsifiable substitute criterion written in
docs/SCOPE.md §5 M8 using a new same-feeder DSS variant,
``cases/ieee13/IEEE13-series-regcontrol.dss``. That variant is the network the
MoonBit side actually solves (``case_ieee13_reg_profile(1.0)``):

* source at 650, ideal;
* three single-phase regulators 650.x -> rg60.x, 2.4 kV / 1666 kVA,
  XHL=0.01, %LoadLoss=0.01, initial tap 1.0 (TapNumber = 0);
* xfm1 and the 634 load bypassed (bus 633 is a leaf);
* 671 / 692 delta loads flattened to equal-total-power wye, 646 unloaded as in
  the existing star baseline;
* line charging off, cap1 / cap2 included;
* the same three RegControls with the ledger parameters
  ``VReg=122 Band=2 PTRatio=20 CTPrim=700 R=3 X=9`` and
  ``controlmode=static``.

Acceptance criterion (SCOPE §5 M8, fixed here, not tuned to the data):
stop-tap difference **0 taps** on all three phases and controlled-bus
(rg60) ``|dV| <= 3.0e-4 p.u.``. Any violation exits 1. The old full-feeder
comparison and its verdict are left untouched.
"""

from __future__ import annotations

import pathlib
import sys

import opendssdirect as dss

import check_ieee13_regcontrol_opendss as fifth

ROOT = pathlib.Path(__file__).resolve().parents[1]
VARIANT = ROOT / "cases" / "ieee13" / "IEEE13-series-regcontrol.dss"
REGS = ("reg1", "reg2", "reg3")
TAP_TOL = 0
V_TOL_PU = 3.0e-4


def opendss_same_feeder_stop():
    dss.Text.Command("compile " + str(VARIANT.resolve()))
    if dss.Solution.ControlMode() != 0:
        raise RuntimeError(
            "variant controlmode is not static (expected 0, got "
            f"{dss.Solution.ControlMode()}); the controllers would not act"
        )
    if not dss.Solution.Converged():
        raise RuntimeError("same-feeder OpenDSS variant did not converge")

    taps = {}
    dss.RegControls.First()
    while True:
        name = dss.RegControls.Name()
        taps[name] = dss.RegControls.TapNumber()
        if not dss.RegControls.Next():
            break
    missing = [r for r in REGS if r not in taps]
    if missing:
        raise RuntimeError(f"variant missing RegControls: {missing}")

    dss.Circuit.SetActiveBus("rg60")
    vals = dss.Bus.puVmagAngle()
    v = [vals[0], vals[2], vals[4]]
    return [taps[r] for r in REGS], v


def main() -> int:
    dss_taps, dss_v = opendss_same_feeder_stop()
    mb_taps, mb_v, mb_band, mb_sweeps = fifth.moonbit_stop()

    print("variant:", VARIANT.relative_to(ROOT).as_posix())
    print(
        "OpenDSS  same-feeder RegControl (controlmode=static): taps=",
        dss_taps,
        " rg60_pu=",
        [f"{x:.6f}" for x in dss_v],
    )
    print(
        "MoonBit  LDC closed loop (case_ieee13_reg_profile(1.0)): taps=",
        mb_taps,
        " rg60_pu=",
        [f"{x:.6f}" for x in mb_v],
        " in_band=",
        "|".join(mb_band),
        " sweeps=",
        mb_sweeps,
    )

    if mb_band != ["in", "in", "in"]:
        print(f"MoonBit loop did not bring all phases into band: {mb_band}", file=sys.stderr)
        return 1

    worst_tap = 0
    worst_v = 0.0
    for phase in range(3):
        dtap = abs(mb_taps[phase] - dss_taps[phase])
        dv = abs(mb_v[phase] - dss_v[phase])
        worst_tap = max(worst_tap, dtap)
        worst_v = max(worst_v, dv)
        if dtap > TAP_TOL or dv > V_TOL_PU:
            print(
                f"phase {phase + 1}: tap MoonBit={mb_taps[phase]} vs OpenDSS="
                f"{dss_taps[phase]} (|d|={dtap}), rg60 |V| MoonBit={mb_v[phase]:.6f} "
                f"vs OpenDSS={dss_v[phase]:.6f} (|dV|={dv:.3e} pu; tol {V_TOL_PU} pu)",
                file=sys.stderr,
            )
            return 1

    print(
        f"M8 same-feeder RegControl criterion: PASS - stop-tap diff={worst_tap} taps "
        f"(criterion 0), max |dV| at rg60={worst_v:.3e} pu (criterion {V_TOL_PU} pu), "
        f"all 3 phases in band, {mb_sweeps} MoonBit sweeps"
    )
    print(
        "Boundary: this variant is the MoonBit series-model network (xfm1 and the "
        "634 load bypassed, 671/692 delta loads flattened to wye, 646 unloaded, "
        "line charging off); the original full-official-feeder comparison and its "
        "KNOWN-DIFFERENCE verdict are unchanged (docs/VERIFICATION.md 3.6)."
    )
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except Exception as error:
        print(f"IEEE-13 same-feeder RegControl comparison failed: {error}", file=sys.stderr)
        raise SystemExit(1)
