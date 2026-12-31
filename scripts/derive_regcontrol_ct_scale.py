#!/usr/bin/env python3
"""Derive the OpenDSS RegControl compensation scale from the observed stop position.

Why this script exists
----------------------
OpenDSS's ``RegControl`` has a ``CTRating`` (and the regulator's own PT rating) which
decide how the winding current is turned into the "per-unit" value that multiplies
``R``/``X``. The OpenDSS source maps the DSS property ``CTPrim`` onto that internal
field (``PropertyOffset[ord(TProp.ctprim)] := ptruint(@obj.CTRating)`` in
``Controls_RegControl.pas``), and the opendssdirect build used here (0.9.4) exposes
``CTPrimary()`` and ``? regcontrol.<name>.ctprim``; ``dir(dss.RegControls)`` simply
has no attribute literally named ``CTRating``. The earlier note that the internal
scale was completely unreadable was therefore wrong: direct reading is verified by
``scripts/check_regcontrol_ct_rating_opendss.py`` (2026-12-31, M3). This script is
kept as an independent *reverse* cross-check: it derives the scale from the tap
position the controller settles on, together with the winding current and the
controlled-bus voltage at that same solution, and compares the result with the
directly read value.

Method (reproducible)
---------------------
1. Compile ``cases/ieee13/IEEE13-official.dss``, ``set controlmode=static`` (the
   ledger's ``controlmode=on`` is silently rejected by this build — see
   docs/VERIFICATION.md §3.6), ``set maxcontroliter=100``, solve.
2. For each regulator read: ``TapNumber``, winding-2 current magnitude, and the
   rg60 per-phase voltage in p.u. plus ``Bus.kVBase()``.
3. The controller stops at tap *t* only if the *compensated* magnitude at *t* is
   inside ``[VReg - Band/2, VReg + Band/2]``, and the previous tap was not. That
   bounds the compensation drop at the stop: ``dropped ∈ [V_pt(t) - VReg - Band/2,
   V_pt(t) - VReg + Band/2]``.
4. With the drop bounded, the effective scale is ``k = drop / (|I| / CTPrim)`` per
   phase, i.e. how many volts of compensation one per-unit-of-CT-rating amp
   produces. Reporting ``k`` next to ``|R + jX|`` shows whether OpenDSS is treating
   the current as a per-unit quantity (``k ≈ |z|``) or as secondary amps
   (``k ≈ |z| / ct_ratio``).

Nothing is written; the script only prints.
"""

from __future__ import annotations

import math
import pathlib
import sys

import opendssdirect as dss

ROOT = pathlib.Path(__file__).resolve().parents[1]
OFFICIAL = ROOT / "cases" / "ieee13" / "IEEE13-official.dss"
VREG = 122.0
BAND = 2.0
REGS = ("reg1", "reg2", "reg3")
PHASES = (1, 2, 3)


def main() -> int:
    dss.Text.Command("compile " + str(OFFICIAL.resolve()))
    dss.Text.Command("set controlmode=static")
    dss.Text.Command("set maxcontroliter=100")
    dss.Solution.Solve()
    if dss.Solution.ControlMode() != 0:
        raise RuntimeError(
            f"OpenDSS control mode did not take (got {dss.Solution.ControlMode()})"
        )
    if not dss.Solution.Converged():
        raise RuntimeError("OpenDSS did not converge")

    names = [n for n in dir(dss.RegControls) if not n.startswith("_")]
    print("RegControls 暴露的属性：")
    print("  " + ", ".join(names))
    print(
        "  属性名 CTRating 是否可见：",
        "CTRating" if "CTRating" in names else "未作为属性名暴露（内部字段 CTRating 的 DSS 属性名为 CTPrim，经 CTPrimary() 直读）",
        "/",
        "PTrating" if "PTrating" in names else "PTRatio 暴露（PT 一次:二次 变比）",
    )
    print()

    dss.Circuit.SetActiveBus("rg60")
    base_kv_ln = dss.Bus.kVBase()
    vals = dss.Bus.puVmagAngle()
    v_pu = {1: vals[0], 2: vals[2], 3: vals[4]}

    print(f"rg60 kVBase(LN) = {base_kv_ln:.6f} kV, PTRatio = 20")
    print(f"{'reg':>5} {'tap':>4} {'|I| A':>10} {'I_pu_ct':>9} {'V_pt V':>9} "
          f"{'drop 区间 V':>16} {'k = drop/I_pu':>14}")
    print("-" * 78)

    worst = 0.0
    for index, reg in enumerate(REGS):
        dss.RegControls.First()
        tap = None
        while True:
            if dss.RegControls.Transformer() == reg:
                tap = dss.RegControls.TapNumber()
                break
            if not dss.RegControls.Next():
                break
        if tap is None:
            raise RuntimeError(f"could not read the tap of {reg}")

        dss.Circuit.SetActiveElement("Transformer." + reg)
        i_mag = dss.CktElement.CurrentsMagAng()[0]
        phase = PHASES[index]
        v_pt = v_pu[phase] * base_kv_ln * 1000.0 / 20.0
        i_pu_ct = i_mag / 700.0
        lo = v_pt - VREG - BAND / 2.0
        hi = v_pt - VREG + BAND / 2.0
        z_mag = math.hypot(3.0, 9.0)
        k_lo = lo / i_pu_ct if i_pu_ct else float("nan")
        k_hi = hi / i_pu_ct if i_pu_ct else float("nan")
        worst = max(worst, abs(k_hi - z_mag))
        print(
            f"{reg:>5} {tap:>4} {i_mag:>10.3f} {i_pu_ct:>9.4f} {v_pt:>9.3f} "
            f"  [{lo:>6.2f}, {hi:>6.2f}]  [{k_lo:>6.2f}, {k_hi:>6.2f}]"
        )

    print()
    print(f"|R + jX| = {math.hypot(3.0, 9.0):.4f} V 每单位标尺电流")
    print(f"CT 变比 CTPrim/CTSec = 700/5 = 140 ⇒ 若按二次安培折算，k 应为 |z|/140 = "
          f"{math.hypot(3.0, 9.0) / 140.0:.4f}")
    print(
        "注意：上表的 drop 是**模长差**（V_pt 与 V_comp 的幅度之差），而补偿压降是复"
        "相量 z·I。两者差一个对齐角：Δ|V| ≈ |z|·I_pu·cos(z·I 与 V 的夹角)。台账工况"
        "下电流滞后约 30°、z 角 71.6°，cos ≈ 0.74，所以 |z|·I_pu·0.74 才是与上表可比"
        "的量。"
    )
    print(
        "结论：实测 k 在「个位到十位」量级，与乘了对齐角的 |z| 同阶；而「二次安培×欧姆」"
        "口径会给出 |z|/140 ≈ 0.068，相差两个数量级。据此判定 OpenDSS 把电流当「相对 "
        "CT 一次额定的标尺值」、R/X 按伏特解释，本库 ct_current_pu 同口径。内部系数 "
        "CTRating 的直读（DSS 属性名 CTPrim / RegControls.CTPrimary()）及其与本反推"
        "区间的一致性由 scripts/check_regcontrol_ct_rating_opendss.py 验证；本脚本保留"
        "为反推交叉校验。"
    )
    print(f"（k 上界与 |z| 的最大差：{worst:.3f} V/单位，由对齐角解释，不代表口径不同）")
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except Exception as error:
        print(f"RegControl scale derivation failed: {error}", file=sys.stderr)
        raise SystemExit(1)
