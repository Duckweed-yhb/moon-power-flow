#!/usr/bin/env python3
"""Fifth comparison: OpenDSS with RegControl versus this library's LDC closed loop.

Both sides run the ledger parameters from ``cases/ieee13/IEEE13-official.dss``
(``VReg=122 Band=2 PTRatio=20 CTPrim=700 R=3 X=9``) with the default 32-tap,
5/8%-per-step regulator range, and both report where the three single-phase
regulators come to rest.

One finding is asserted before anything is compared: the ledger's own last
line is ``Solve mode=snapshot controlmode=on``, and in the opendssdirect build
used here ``set controlmode=on`` is silently rejected — ``dss.Solution.ControlMode()``
reads back -1 (OFF) and the regulators never move. ``static`` is accepted
(reads back 0). This script therefore sets ``controlmode=static`` explicitly and
fails loudly if the control mode did not take, so the comparison cannot pass on
a solution where the controllers were asleep.

What is compared, and what is not
---------------------------------
* Compared: per-phase stop tap (integers) and the controlled-bus voltage
  (rg60, per-unit) after regulation.
* Not compared phase-for-phase in the feeder downstream of rg60: the two models
  are not the same network. The MoonBit side uses the series-model regulator
  profile (source at 650, one three-phase equal-tap branch, 633->634 xfm1 and
  its 500 kVA load bypassed, 671/646/692 delta loads flattened to wye), while
  the OpenDSS side is the full official feeder (three single-phase regulators,
  xfm1 and the 634 load present, official delta loads). The downstream load
  difference is why the MoonBit stop sits 1-2 taps lower: less load behind the
  regulator means less compensation is needed.

Verdict: KNOWN-DIFFERENCE, not PASS
-----------------------------------
The two sides do not run the same downstream network, so a stop-tap difference
measures that network difference, not the controller's accuracy. The numbers
below (2 taps / 0.02 pu) are a REGRESSION bound: exceeding them fails the run,
and staying inside only means the result has not drifted away from the written
explanation. The bound was introduced in c0a5868 and just covers the measured
2-tap difference, so it cannot serve as an acceptance threshold. The falsifiable
substitute criterion is a same-feeder OpenDSS variant (xfm1 and the 634 load
bypassed, delta loads flattened, i.e. the network the MoonBit side actually
solves) with a 0-tap requirement; since 0.6.17 it is implemented separately by
``check_ieee13_regcontrol_samefeeder_opendss.py`` on
``cases/ieee13/IEEE13-series-regcontrol.dss`` (docs/VERIFICATION.md section
3.6.3). This full-feeder script and its KNOWN-DIFFERENCE verdict are unchanged.
"""

from __future__ import annotations

import pathlib
import re
import subprocess
import sys

import opendssdirect as dss

ROOT = pathlib.Path(__file__).resolve().parents[1]
OFFICIAL = ROOT / "cases" / "ieee13" / "IEEE13-official.dss"
DEMO = "examples/ieee13_ldc_demo"

REGRESSION_TAP_TAPS = 2
REGRESSION_V_PU = 0.02
SOURCE_ANGLE_DEG = 30.0


def opendss_stop():
    dss.Text.Command("compile " + str(OFFICIAL.resolve()))
    dss.Text.Command("set controlmode=static")
    dss.Text.Command("set maxcontroliter=100")
    dss.Solution.Solve()
    if dss.Solution.ControlMode() != 0:
        raise RuntimeError(
            "OpenDSS control mode did not take (expected static=0, got "
            f"{dss.Solution.ControlMode()}); the regulators would not act and the "
            "comparison would be meaningless"
        )
    if not dss.Solution.Converged():
        raise RuntimeError("OpenDSS did not converge with controlmode=static")

    taps = []
    dss.RegControls.First()
    while True:
        taps.append(dss.RegControls.TapNumber())
        if not dss.RegControls.Next():
            break

    dss.Circuit.SetActiveBus("rg60")
    vals = dss.Bus.puVmagAngle()
    v = [vals[0], vals[2], vals[4]]
    return taps, v


def moonbit_stop():
    run = subprocess.run(
        ["moon", "run", DEMO, "--target", "native"],
        cwd=ROOT, check=True, capture_output=True, text=True, encoding="utf-8",
    )
    taps = None
    in_band = None
    sweeps = None
    v = None
    for line in run.stdout.splitlines():
        fields = line.split()
        if len(fields) < 3 or fields[0] != "ldc" or fields[1] != "ledger":
            continue
        for field in fields[2:]:
            if field.startswith("taps="):
                taps = [int(x) for x in field[len("taps="):].split(",")]
            elif field.startswith("in_band="):
                in_band = field[len("in_band="):].split("|")
            elif field.startswith("sweeps="):
                sweeps = int(field[len("sweeps="):])
        if line is None:
            continue
    for line in run.stdout.splitlines():
        fields = line.split()
        if len(fields) == 6 and fields[0] == "v" and fields[1] == "ledger" and fields[2] == "rg60":
            v = [float(x) for x in fields[3:]]
    if taps is None or v is None or sweeps is None or in_band is None:
        raise RuntimeError("could not parse the MoonBit stop from the demo output")
    return taps, v, in_band, sweeps


def main() -> int:
    dss_taps, dss_v = opendss_stop()
    mb_taps, mb_v, mb_band, mb_sweeps = moonbit_stop()

    print("OpenDSS  RegControl (controlmode=static): taps=", dss_taps,
          " rg60_pu=", [round(x, 6) for x in dss_v])
    print("MoonBit  LDC closed loop:                 taps=", mb_taps,
          " rg60_pu=", [round(x, 6) for x in mb_v],
          " in_band=", "|".join(mb_band), " sweeps=", mb_sweeps)

    if mb_band != ["in", "in", "in"]:
        print(
            "MoonBit loop did not bring all three phases into the compensation "
            f"band: {mb_band}",
            file=sys.stderr,
        )
        return 1

    worst_tap = 0
    worst_v = 0.0
    for phase in range(3):
        dtap = abs(mb_taps[phase] - dss_taps[phase])
        dv = abs(mb_v[phase] - dss_v[phase])
        worst_tap = max(worst_tap, dtap)
        worst_v = max(worst_v, dv)
        if dtap > REGRESSION_TAP_TAPS or dv > REGRESSION_V_PU:
            print(
                f"phase {phase + 1}: tap MoonBit={mb_taps[phase]} vs OpenDSS="
                f"{dss_taps[phase]} (|d|={dtap}), rg60 |V| MoonBit={mb_v[phase]:.6f} "
                f"vs OpenDSS={dss_v[phase]:.6f} (|dV|={dv:.3e} pu)",
                file=sys.stderr,
            )
            return 1

    print(
        f"RegControl cross-check: KNOWN-DIFFERENCE (not a pass) - 3 phases, "
        f"max |dtap|={worst_tap} (regression bound {REGRESSION_TAP_TAPS}), "
        f"max |dV| at rg60={worst_v:.3e} pu (bound {REGRESSION_V_PU} pu); "
        f"MoonBit settled in {mb_sweeps} sweeps"
    )
    print(
        "Note: downstream of rg60 the two models differ (xfm1 + 634 load bypassed "
        "and delta loads flattened on the MoonBit side), which is why the stop "
        "differs by 1-2 taps rather than 0. Because of that difference tap equality "
        "is not a well-posed test here, and the 2-tap bound (introduced in c0a5868) "
        "just covers the measured difference; it is a regression bound, not an "
        "acceptance threshold. Substitute criterion: a same-feeder DSS variant with "
        "a 0-tap requirement, implemented by check_ieee13_regcontrol_samefeeder_opendss.py "
        "(docs/VERIFICATION.md 3.6.3)."
    )
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except Exception as error:
        print(f"IEEE-13/RegControl comparison failed: {error}", file=sys.stderr)
        raise SystemExit(1)
