#!/usr/bin/env python3
"""M5: external comparison of the OLTC controller against OpenDSS RegControl.

The synthetic two-bus feeder (original, not an IEEE test feeder) is shared by
``examples/oltc_opendss_demo`` (MoonBit) and the DSS files in ``cases/oltc/``
(OpenDSS side):

* source at bus 1 / ``sourcebus`` (100 kVA three-phase, 230 V LN =
  0.39837168 kV LL base; source pu 1.0 or 1.05 depending on scenario);
* one three-phase transformer with leakage ``0.03 + j0.05 p.u.``
  (OpenDSS ``XHL=5.0``, ``%Rs=[1.5, 1.5]`` = 3% total);
* balanced constant-power load ``0.28 + j0.09 p.u.`` = 28 kW + j9 kvar
  (OpenDSS ``conn=wye model=1``);
* OLTC: integer taps -6..+6 at 2% per step (ratio 0.88..1.12), initial tap 0
  (OpenDSS ``NumTaps=12 MinTap=0.88 MaxTap=1.12 taps=[1.0, 1.0]``);
* OpenDSS ``RegControl.oltc``: ``winding=2``, ``PTRatio=1``, no LDC
  (``R=0 X=0``), ``MaxTapChange=1`` (one tap per control action, matching the
  MoonBit one-tap-per-move loop), ``controlmode=static``; the deadband is the
  same as MoonBit: ``VReg = target_pu * 230 V`` and
  ``Band = 2 * band_pu * 230 V`` because OpenDSS compares
  ``|V - VReg| > Band / 2``.

Scenarios (each also exercises a controller aspect):
    raise            under-voltage -> raises to tap +2, in band
    raise_one_move   target 1.01 +/- 0.01, max_moves=1 -> exactly one move to +1
    lower            source 1.05 pu -> lowers to tap -2, in band
    limit_high       target 1.15 unreachable -> both stop at upper limit +6
    limit_low        source 1.05, target 0.80 unreachable -> both stop at -6

The MoonBit-side move budget ``max_moves`` has no direct OpenDSS RegControl
counterpart (OpenDSS stops on deadband / tap limits / maxcontroliter); it is
set to 12 for the normal and limit scenarios and to exactly 1 for the
``raise_one_move`` scenario, whose stop is still inside the same deadband as
OpenDSS. Exhaustion semantics are locked by the white-box tests in
``dist/oltc_test.mbt``.

Acceptance criterion (SCOPE §5 M5, fixed here, not loosened):
final tap difference 0 and controlled-bus voltage difference <= 0.02 p.u.
in every scenario. Any violation exits 1.
"""

from __future__ import annotations

import pathlib
import subprocess
import sys

import opendssdirect as dss

ROOT = pathlib.Path(__file__).resolve().parents[1]
CASE_DIR = ROOT / "cases" / "oltc"
DEMO = "examples/oltc_opendss_demo"

TAP_TOL = 0
V_TOL_PU = 0.02

# tag -> (DSS file, expected MoonBit stop tag)
SCENARIOS = (
    ("raise", "oltc_raise.dss", "InBand"),
    ("raise_one_move", "oltc_raise_one_move.dss", "InBand"),
    ("lower", "oltc_lower.dss", "InBand"),
    ("limit_high", "oltc_limit_high.dss", "AtUpperLimit"),
    ("limit_low", "oltc_limit_low.dss", "AtLowerLimit"),
)


def moonbit_scenarios():
    run = subprocess.run(
        ["moon", "run", DEMO, "--target", "native"],
        cwd=ROOT, check=True, capture_output=True, text=True, encoding="utf-8",
    )
    parsed = {}
    for line in run.stdout.splitlines():
        fields = line.split()
        if len(fields) < 3 or fields[0] != "oltc":
            continue
        tag = fields[1]
        kv = {}
        for field in fields[2:]:
            if "=" in field:
                k, v = field.split("=", 1)
                kv[k] = v
        parsed[tag] = {
            "tap": int(kv["tap"]),
            "v": float(kv["v"]),
            "reached": kv["reached"] == "true",
            "moves": int(kv["moves"]),
            "solves": int(kv["solves"]),
            "stopped": kv["stopped"],
            "target": float(kv["target"]),
            "band": float(kv["band"]),
            "max_moves": int(kv["max_moves"]),
        }
    missing = [tag for tag, _, _ in SCENARIOS if tag not in parsed]
    if missing:
        raise RuntimeError(f"MoonBit demo missing scenarios: {missing}")
    return parsed


def opendss_scenario(dss_path: pathlib.Path):
    dss.Text.Command("compile " + str(dss_path.resolve()))
    if dss.Solution.ControlMode() != 0:
        raise RuntimeError(
            f"{dss_path.name}: controlmode is not static "
            f"(got {dss.Solution.ControlMode()})"
        )
    if not dss.Solution.Converged():
        raise RuntimeError(f"{dss_path.name}: OpenDSS did not converge")
    if dss.RegControls.Count() != 1:
        raise RuntimeError(f"{dss_path.name}: expected exactly 1 RegControl")
    dss.RegControls.Name("oltc")
    tap = dss.RegControls.TapNumber()
    max_tap_change = dss.RegControls.MaxTapChange()
    if max_tap_change != 1:
        raise RuntimeError(
            f"{dss_path.name}: MaxTapChange={max_tap_change}, expected 1"
        )
    dss.Transformers.Name("tx")
    num_taps = dss.Transformers.NumTaps()
    min_tap = dss.Transformers.MinTap()
    max_tap = dss.Transformers.MaxTap()
    if num_taps != 12 or abs(min_tap - 0.88) > 1e-9 or abs(max_tap - 1.12) > 1e-9:
        raise RuntimeError(
            f"{dss_path.name}: transformer tap range differs from -6..+6 at 2% "
            f"(NumTaps={num_taps}, MinTap={min_tap}, MaxTap={max_tap})"
        )
    dss.Circuit.SetActiveBus("bus2")
    vals = dss.Bus.puVmagAngle()
    v = [vals[0], vals[2], vals[4]]
    return tap, v, max_tap_change


def main() -> int:
    mb = moonbit_scenarios()
    print("OpenDSS version:", dss.Basic.Version().strip())
    print(f"MoonBit demo: {DEMO} (run_oltc, constant-power load)")
    print()

    worst_tap = 0
    worst_v = 0.0
    for tag, dss_name, expected_stop in SCENARIOS:
        m = mb[tag]
        dss_tap, dss_v, max_tap_change = opendss_scenario(CASE_DIR / dss_name)
        dtap = abs(dss_tap - m["tap"])
        dv = max(abs(dss_v[i] - m["v"]) for i in range(3))
        worst_tap = max(worst_tap, dtap)
        worst_v = max(worst_v, dv)

        print(
            f"{tag:>14}: OpenDSS tap={dss_tap:+d} v={[f'{x:.9f}' for x in dss_v]} | "
            f"MoonBit tap={m['tap']:+d} v={m['v']:.9f} reached={m['reached']} "
            f"moves={m['moves']} solves={m['solves']} stopped={m['stopped']} "
            f"max_moves={m['max_moves']} | |dtap|={dtap} |dV|={dv:.3e} pu"
        )

        if m["stopped"] != expected_stop:
            print(
                f"{tag}: MoonBit stop {m['stopped']} != expected {expected_stop}",
                file=sys.stderr,
            )
            return 1
        if tag == "raise_one_move":
            if m["moves"] != 1 or m["max_moves"] != 1:
                print(
                    f"raise_one_move: expected exactly 1 move with max_moves=1, "
                    f"got moves={m['moves']} max_moves={m['max_moves']}",
                    file=sys.stderr,
                )
                return 1
        if tag in ("limit_high", "limit_low"):
            if m["reached"]:
                print(f"{tag}: limit scenario must not be in band", file=sys.stderr)
                return 1
        if dtap > TAP_TOL or dv > V_TOL_PU:
            print(
                f"{tag}: tap OpenDSS={dss_tap} vs MoonBit={m['tap']} (|d|={dtap}), "
                f"voltage OpenDSS={dss_v[0]:.9f} vs MoonBit={m['v']:.9f} "
                f"(|dV|={dv:.3e} pu; tol {V_TOL_PU} pu)",
                file=sys.stderr,
            )
            return 1

    print()
    print(
        f"M5 OLTC criterion: PASS - {len(SCENARIOS)} scenarios, "
        f"max |dtap|={worst_tap} (criterion {TAP_TOL}), "
        f"max |dV|={worst_v:.3e} pu (criterion {V_TOL_PU} pu); "
        f"deadband / limits / max-moves scenario exercised, MaxTapChange=1"
    )
    print(
        "Boundary: synthetic balanced two-bus feeder, constant-power load, "
        "no LDC (R=X=0), controlmode=static; OpenDSS has no per-controller "
        "total-move budget, so max_moves is set ample (12) or exactly the "
        "needed 1 (raise_one_move); budget exhaustion is covered by "
        "dist/oltc_test.mbt white-box tests."
    )
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except Exception as error:
        print(f"OLTC OpenDSS comparison failed: {error}", file=sys.stderr)
        raise SystemExit(1)
