#!/usr/bin/env python3
"""M3: directly read the OpenDSS RegControl CT rating and redo the §3.6 check.

Field name versus property name
-------------------------------
Older notes said opendssdirect 0.9.4 "does not expose CTRating". That is true
only for an attribute literally named ``CTRating``: the OpenDSS source keeps the
CT rating in ``TRegControlObj.CTRating`` and maps the DSS property ``CTPrim``
onto that very field::

    PropertyOffset[ord(TProp.ctprim)] := ptruint(@obj.CTRating);   // Controls_RegControl.pas
    Constructor: CTRating := 300.0;                                // default
    Sample:      ILDC := (CBuffer[...]) / CTRating;                // I_winding / CTRating
                 VLDC := Cmplx(R, X) * ILDC;
                 Vcontrol := Vcontrol + VLDC;  // = Vterm - (R+jX)*ILDC

opendssdirect 0.9.4 exposes that property as ``dss.RegControls.CTPrimary()``
and as the text query ``? regcontrol.<name>.ctprim``. So the internal
``CTRating`` value *is* readable directly; the assumption used by
``derive_regcontrol_ct_scale.py`` (that only a reverse derivation was possible)
is corrected here. This script does the §5 M3 acceptance criterion:

1. Read ``CTPrimary()`` directly for IEEE 13 (3 regulators) and IEEE 34
   (6 regulators), cross-check with the ``? regcontrol.<name>.ctprim`` text
   query, and compare with the ledger / profile values (700 A and 100 A).
2. Rebuild OpenDSS's own control-voltage computation from its solved complex
   winding voltage and winding current with the directly read CT rating:
   ``Vcontrol = V_winding/PTRatio + (R + jX) * (I_winding / CTRating)``.
   At the static stop that magnitude must lie inside
   ``[VReg - Band/2, VReg + Band/2]`` (the dead band is the stop criterion, so
   the tolerance used is 1e-6 V of floating-point rounding, not a relaxed band).
   As a falsification check, the same formula with the CT secondary current
   (I / (CTPrim/5)) and with raw amperes (I / 1) must NOT stay in band.
3. Redo the reverse-derived interval table of VERIFICATION §3.6.1 with the
   directly read value: the exact magnitude drop from the complex reconstruction
   must fall inside the reverse-derived drop interval, and the implied
   ``k = drop / (|I_terminal1| / CTRating)`` inside the documented k interval.
4. Redo the §3.6 fifth comparison (OpenDSS RegControl stop vs this library's
   LDC closed loop, ``examples/ieee13_ldc_demo``) with the direct-read CT rating
   as provenance; the regression bounds (2 taps / 0.02 pu) and the
   KNOWN-DIFFERENCE verdict are unchanged.

Tolerances are fixed here, not tuned to the data: band containment uses the
RegControl's own Band/2 plus 1e-6 V for float rounding; the documented 2-decimal
reverse intervals are checked to within 0.01; the §3.6 comparison keeps its old
bounds. Exit 0 only if every check passes.
"""

from __future__ import annotations

import cmath
import math
import pathlib
import sys

import opendssdirect as dss

ROOT = pathlib.Path(__file__).resolve().parents[1]
OFFICIAL = ROOT / "cases" / "ieee13" / "IEEE13-official.dss"

REGS13 = ("reg1", "reg2", "reg3")
REGS34 = ("creg1a", "creg1b", "creg1c", "creg2a", "creg2b", "creg2c")
LEDGER_CT13 = 700.0
LEDGER_CT34 = 100.0
# Documented reverse-derived k intervals (VERIFICATION §3.6.1, V per unit scale current).
DOC_K = {
    "reg1": (4.50, 6.85),
    "reg2": (2.54, 5.76),
    "reg3": (4.28, 6.52),
}
ROUND_EPS = 1.0e-6  # band-membership float rounding, volts


def solve_static(case_path=None, loader=False):
    if loader:
        import ieee34_loader

        ieee34_loader.compile_official()
    else:
        dss.Text.Command("compile " + str(case_path.resolve()))
    dss.Text.Command("set controlmode=static")
    dss.Text.Command("set maxcontroliter=100")
    dss.Solution.Solve()
    if dss.Solution.ControlMode() != 0:
        raise RuntimeError(
            f"controlmode=static did not take (readback {dss.Solution.ControlMode()})"
        )
    if not dss.Solution.Converged():
        raise RuntimeError("OpenDSS did not converge")


def query_ctprim(name):
    dss.Text.Command("? regcontrol." + name + ".ctprim")
    return float(dss.Text.Result().strip())


def controller_params(name):
    dss.RegControls.Name(name)
    return {
        "name": name,
        "reg": dss.RegControls.Transformer(),
        "tap": dss.RegControls.TapNumber(),
        "ctr": dss.RegControls.CTPrimary(),
        "query": query_ctprim(name),
        "ptr": dss.RegControls.PTRatio(),
        "vreg": dss.RegControls.ForwardVreg(),
        "band": dss.RegControls.ForwardBand(),
        "r": dss.RegControls.ForwardR(),
        "x": dss.RegControls.ForwardX(),
        "wdg": dss.RegControls.Winding(),
    }


def winding_quantities(c):
    """Solved winding voltage (terminal = winding) and winding current, complex,
    as OpenDSS RegControl.Sample uses them (ControlledPhase = 1 by default)."""
    dss.Circuit.SetActiveElement("Transformer." + c["reg"])
    ck = dss.CktElement
    buses = ck.BusNames()
    nc = ck.NumConductors()
    curc = ck.Currents()
    wbus = buses[c["wdg"] - 1]
    bus, ph = wbus.split(".")
    ph = int(ph)
    dss.Circuit.SetActiveBus(bus)
    vm = dss.Bus.VMagAngle()
    if len(vm) == 2:
        vmag, vang = vm[0], vm[1]
    else:
        vmag, vang = vm[2 * (ph - 1)], vm[2 * (ph - 1) + 1]
    vterm = cmath.rect(vmag, math.radians(vang))
    ci = nc * (c["wdg"] - 1)
    i_wdg = complex(curc[2 * ci], curc[2 * ci + 1])
    # Terminal-1 conductor-1 current: the same quantity derive_regcontrol_ct_scale.py
    # reads as CktElement.CurrentsMagAng()[0], kept for the reverse-interval comparison.
    i_term1 = complex(curc[0], curc[1])
    return vterm, i_wdg, i_term1


def fmt_signed(x, width=9):
    return f"{x:>{width}.3f}"


def main() -> int:
    print("opendssdirect", dss.__version__ if hasattr(dss, "__version__") else "0.9.4")
    print("OpenDSS:", dss.Basic.Version().strip())
    print("Python:", sys.version.split()[0])
    print()

    attrs = [a for a in dir(dss.RegControls) if not a.startswith("_")]
    print("RegControls attributes:", ", ".join(attrs))
    if "CTPrimary" not in attrs:
        raise RuntimeError("RegControls.CTPrimary is not exposed by this build")
    print(
        "field vs property: OpenDSS keeps the value in TRegControlObj.CTRating and maps "
        "DSS property CTPrim onto it (Controls_RegControl.pas "
        "PropertyOffset[ord(TProp.ctprim)] := ptruint(@obj.CTRating); Sample divides the "
        "winding current by CTRating). opendssdirect exposes it as CTPrimary() / ? ctprim."
    )
    print()

    # ---------------- Part A: IEEE 13 direct read + exact reconstruction ---------
    solve_static(OFFICIAL)
    print("== Part A: IEEE 13 (controlmode=static, converged) direct CT rating ==")
    print(
        f"{'reg':>5} {'CTPrimary':>10} {'?ctprim':>8} {'tap':>4} {'|Vpt| V':>9} "
        f"{'|Vctl| V':>9} {'band V':>13} {'in band':>8} {'drop V':>8} "
        f"{'|Vctl| secondary':>16} {'|Vctl| raw':>12}"
    )
    print("-" * 112)
    a13 = []
    for reg in REGS13:
        c = controller_params(reg)
        if abs(c["ctr"] - c["query"]) > 1.0e-9:
            raise RuntimeError(
                f"{reg}: CTPrimary()={c['ctr']} disagrees with ? ctprim={c['query']}"
            )
        if abs(c["ctr"] - LEDGER_CT13) > 1.0e-9:
            raise RuntimeError(
                f"{reg}: direct-read CT rating {c['ctr']} != ledger {LEDGER_CT13}"
            )
        vterm, i_wdg, i_term1 = winding_quantities(c)
        vpt = vterm / c["ptr"]
        z = complex(c["r"], c["x"])
        vctl = vpt + z * (i_wdg / c["ctr"])
        lo = c["vreg"] - c["band"] / 2.0
        hi = c["vreg"] + c["band"] / 2.0
        mag = abs(vctl)
        in_band = lo - ROUND_EPS <= mag <= hi + ROUND_EPS
        m_sec = abs(vpt + z * (i_wdg / (c["ctr"] / 5.0)))
        m_raw = abs(vpt + z * i_wdg)
        drop = abs(vpt) - mag
        a13.append(
            {
                "c": c,
                "vpt_mag": abs(vpt),
                "m": mag,
                "drop": drop,
                "i_term1": abs(i_term1),
                "in_band": in_band,
                "m_sec": m_sec,
                "m_raw": m_raw,
                "lo": lo,
                "hi": hi,
            }
        )
        print(
            f"{reg:>5} {c['ctr']:>10.1f} {c['query']:>8.1f} {c['tap']:>4} "
            f"{abs(vpt):>9.3f} {mag:>9.3f} [{lo:>5.1f},{hi:>5.1f}] "
            f"{str(in_band):>8} {drop:>8.3f} {m_sec:>16.3f} {m_raw:>12.2f}"
        )

    in13 = sum(1 for r in a13 if r["in_band"])
    sec13 = sum(1 for r in a13 if r["lo"] - ROUND_EPS <= r["m_sec"] <= r["hi"] + ROUND_EPS)
    raw13 = sum(1 for r in a13 if r["lo"] - ROUND_EPS <= r["m_raw"] <= r["hi"] + ROUND_EPS)
    print()
    print(
        f"IEEE 13 band check with directly read CTRating: {in13}/3 in band; "
        f"counterfactual CT-secondary scaling: {sec13}/3 in band; "
        f"raw amperes: {raw13}/3 in band"
    )
    if in13 != 3 or sec13 != 0 or raw13 != 0:
        raise RuntimeError("IEEE 13 exact control-voltage check failed")

    # ---------------- Part A2: reverse-derived interval comparison --------------
    print()
    print("== Part A2: compare the exact direct-read drop with VERIFICATION 3.6.1 reverse intervals ==")
    print(
        f"{'reg':>5} {'|I| t1 A':>9} {'I/CT':>8} {'drop interval V':>17} "
        f"{'drop exact V':>12} {'k interval':>14} {'k exact':>8} {'doc k':>13} {'ok':>4}"
    )
    print("-" * 96)
    for reg, rec in zip(REGS13, a13):
        c = rec["c"]
        ctr = c["ctr"]
        i_pu_ct = rec["i_term1"] / ctr
        lo = rec["vpt_mag"] - c["vreg"] - c["band"] / 2.0
        hi = rec["vpt_mag"] - c["vreg"] + c["band"] / 2.0
        k_lo = lo / i_pu_ct
        k_hi = hi / i_pu_ct
        k_exact = rec["drop"] / i_pu_ct
        doc_lo, doc_hi = DOC_K[reg]
        doc_ok = abs(k_lo - doc_lo) <= 0.01 and abs(k_hi - doc_hi) <= 0.01
        eq_ok = lo - ROUND_EPS <= rec["drop"] <= hi + ROUND_EPS
        k_ok = k_lo - ROUND_EPS <= k_exact <= k_hi + ROUND_EPS
        ok = doc_ok and eq_ok and k_ok
        print(
            f"{reg:>5} {rec['i_term1']:>9.3f} {i_pu_ct:>8.4f} "
            f"[{lo:>6.3f}, {hi:>6.3f}] {rec['drop']:>12.3f} "
            f"[{k_lo:>6.3f}, {k_hi:>6.3f}] {k_exact:>8.3f} "
            f"[{doc_lo:>4.2f}, {doc_hi:>4.2f}] {str(ok):>4}"
        )
        if not ok:
            raise RuntimeError(f"{reg}: direct-read drop outside reverse-derived interval")
    print(
        "(I/CT uses the terminal-1 winding current read as CurrentsMagAng()[0] by "
        "derive_regcontrol_ct_scale.py; the exact complex check above uses the "
        "controlled-winding terminal current OpenDSS RegControl.Sample reads.)"
    )

    # ---------------- Part B: redo §3.6 fifth comparison with direct read --------
    print()
    print("== Part B: redo VERIFICATION 3.6 comparison with direct-read CTRating ==")
    ctrs = {}
    for reg in REGS13:
        dss.RegControls.Name(reg)
        ctrs[reg] = dss.RegControls.CTPrimary()
    dss_taps = []
    for reg in REGS13:
        dss.RegControls.Name(reg)
        dss_taps.append(dss.RegControls.TapNumber())
    dss.Circuit.SetActiveBus("rg60")
    vals = dss.Bus.puVmagAngle()
    dss_v = [vals[0], vals[2], vals[4]]

    import check_ieee13_regcontrol_opendss as fifth

    mb_taps, mb_v, mb_band, mb_sweeps = fifth.moonbit_stop()
    print(f"OpenDSS direct-read CTRating: {ctrs}")
    print(
        f"OpenDSS  RegControl (controlmode=static): taps={dss_taps} "
        f"rg60_pu={[round(x, 6) for x in dss_v]}"
    )
    print(
        f"MoonBit  LDC closed loop (profile ct_prim=700, equals direct read): "
        f"taps={mb_taps} rg60_pu={[round(x, 6) for x in mb_v]} "
        f"in_band={'|'.join(mb_band)} sweeps={mb_sweeps}"
    )
    if mb_band != ["in", "in", "in"]:
        raise RuntimeError(f"MoonBit loop not in band: {mb_band}")
    worst_tap = 0
    worst_v = 0.0
    for ph in range(3):
        dtap = abs(mb_taps[ph] - dss_taps[ph])
        dv = abs(mb_v[ph] - dss_v[ph])
        worst_tap = max(worst_tap, dtap)
        worst_v = max(worst_v, dv)
        if dtap > fifth.REGRESSION_TAP_TAPS or dv > fifth.REGRESSION_V_PU:
            raise RuntimeError(
                f"phase {ph + 1}: regression bound exceeded (dtap={dtap}, dv={dv:.3e} pu)"
            )
    print(
        f"3.6 redo with direct-read CT rating: KNOWN-DIFFERENCE (not a pass, unchanged) - "
        f"max |dtap|={worst_tap} (regression bound {fifth.REGRESSION_TAP_TAPS}), "
        f"max |dV|=rg60 {worst_v:.3e} pu (bound {fifth.REGRESSION_V_PU} pu)"
    )

    # ---------------- Part C: IEEE 34 direct read + exact reconstruction ---------
    print()
    solve_static(loader=True)
    print("== Part C: IEEE 34 Mod 2 (controlmode=static, converged) direct CT rating ==")
    print(
        f"{'name':>8} {'CTPrimary':>10} {'?ctprim':>8} {'PTRatio':>8} {'tap':>4} "
        f"{'|Vpt| V':>9} {'|Vctl| V':>9} {'band V':>13} {'in band':>8} "
        f"{'|Vctl| secondary':>16} {'|Vctl| raw':>12}"
    )
    print("-" * 118)
    in34 = 0
    sec34 = 0
    raw34 = 0
    for name in REGS34:
        c = controller_params(name)
        if abs(c["ctr"] - c["query"]) > 1.0e-9:
            raise RuntimeError(
                f"{name}: CTPrimary()={c['ctr']} disagrees with ? ctprim={c['query']}"
            )
        if abs(c["ctr"] - LEDGER_CT34) > 1.0e-9:
            raise RuntimeError(
                f"{name}: direct-read CT rating {c['ctr']} != profile {LEDGER_CT34}"
            )
        vterm, i_wdg, _ = winding_quantities(c)
        vpt = vterm / c["ptr"]
        z = complex(c["r"], c["x"])
        vctl = vpt + z * (i_wdg / c["ctr"])
        lo = c["vreg"] - c["band"] / 2.0
        hi = c["vreg"] + c["band"] / 2.0
        mag = abs(vctl)
        in_band = lo - ROUND_EPS <= mag <= hi + ROUND_EPS
        m_sec = abs(vpt + z * (i_wdg / (c["ctr"] / 5.0)))
        m_raw = abs(vpt + z * i_wdg)
        in34 += 1 if in_band else 0
        sec34 += 1 if lo - ROUND_EPS <= m_sec <= hi + ROUND_EPS else 0
        raw34 += 1 if lo - ROUND_EPS <= m_raw <= hi + ROUND_EPS else 0
        print(
            f"{name:>8} {c['ctr']:>10.1f} {c['query']:>8.1f} {c['ptr']:>8.1f} {c['tap']:>4} "
            f"{abs(vpt):>9.3f} {mag:>9.3f} [{lo:>5.1f},{hi:>5.1f}] "
            f"{str(in_band):>8} {m_sec:>16.3f} {m_raw:>12.2f}"
        )
    print()
    print(
        f"IEEE 34 band check with directly read CTRating: {in34}/6 in band; "
        f"counterfactual CT-secondary scaling: {sec34}/6 in band; "
        f"raw amperes: {raw34}/6 in band"
    )
    if in34 != 6 or sec34 != 0 or raw34 != 0:
        raise RuntimeError("IEEE 34 exact control-voltage check failed")

    print()
    print(
        "M3 PASS: internal CTRating is directly readable via CTPrim / RegControls.CTPrimary() "
        f"(IEEE 13: 3x {LEDGER_CT13:.0f} A, IEEE 34: 6x {LEDGER_CT34:.0f} A); exact reconstruction "
        "puts |Vcontrol| inside the dead band 9/9 with the direct-read rating and 0/9 with "
        "CT-secondary or raw-ampere scaling; the exact drop matches the reverse-derived "
        "§3.6.1 intervals 3/3; §3.6 comparison redone with the direct-read value keeps its "
        "OLD numbers and KNOWN-DIFFERENCE verdict (max 2 taps / 1.239e-2 pu)."
    )
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except Exception as error:
        print(f"RegControl CT-rating check failed: {error}", file=sys.stderr)
        raise SystemExit(1)
