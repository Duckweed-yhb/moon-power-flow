#!/usr/bin/env python3
"""Cross-check the IEEE 33-bus (Baran & Wu) case against pandapower's own solution.

The fixture `cases/ieee33/case33bw.json` is *produced by* pandapower 3.5.6
(`pandapower.networks.case33bw()`), so this is not an independent implementation
of the feeder data: the network comes from one place for both sides on purpose,
which is what makes the comparison a test of the *solver* rather than of the
data transcription. The file also stores the pandapower solution it computed
(`runpp`, balanced positive sequence) next to the data, and
`dist/case33.mbt` is generated from that file, so a data drift is impossible
without regenerating the MoonBit case.

What is compared
----------------
* per-bus voltage magnitude (33 buses, p.u. on the 12.66 kV base) — the MoonBit
  kernel runs the feeder as three identical phases; a balanced feeder makes that
  equal to pandapower's single-phase positive-sequence result;
* total active loss (MW) and the slack injection (MW).

This is a balanced case: it says nothing about unbalanced behaviour, and the
MoonBit side is compared per phase (all three phases are identical by
construction, which the script also asserts).

Tolerances: 5e-6 pu per bus and 1e-5 MW on loss/injection. They are not tuned to
the current run; a 1e-6-level agreement is what two constant-power solutions of
the same network should give, and the measured spread is reported either way.
"""

from __future__ import annotations

import json
import pathlib
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parents[1]
FIXTURE = ROOT / "cases" / "ieee33" / "case33bw.json"
DEMO = "examples/ieee33_demo"

VM_TOL = 5.0e-6
P_TOL_MW = 1.0e-5


def moonbit_run():
    run = subprocess.run(
        ["moon", "run", DEMO, "--target", "native"],
        cwd=ROOT, check=True, capture_output=True, text=True, encoding="utf-8",
    )
    mags: dict[int, list[float]] = {}
    metrics: dict[str, float] = {}
    for line in run.stdout.splitlines():
        fields = line.split()
        if len(fields) == 4 and fields[0].isdigit():
            mags[int(fields[0])] = [float(v) for v in fields[1:]]
        elif len(fields) == 3 and fields[0] == "metric":
            metrics[fields[1]] = float(fields[2])
    if not mags or not metrics:
        raise RuntimeError("could not parse the ieee33 demo output")
    return mags, metrics


def main() -> int:
    doc = json.loads(FIXTURE.read_text(encoding="utf-8"))
    ref_vm = doc["pandapower_solution"]["vm_pu"]
    ref_loss = doc["pandapower_solution"]["p_loss_mw"]
    ref_ext = doc["pandapower_solution"]["p_ext_mw"]
    n_bus = len(doc["buses"])

    mags, metrics = moonbit_run()
    if len(mags) != n_bus:
        raise RuntimeError(f"expected {n_bus} buses from the demo, got {len(mags)}")

    # 三相相同：平衡算例下这是构造保证，顺手断言。
    for bus, v in mags.items():
        if not (abs(v[0] - v[1]) < 1e-12 and abs(v[1] - v[2]) < 1e-12):
            print(f"bus {bus}: phases differ on a balanced case: {v}", file=sys.stderr)
            return 1

    worst = 0.0
    worst_bus = 0
    for i, want in enumerate(ref_vm):
        bus = i + 1
        got = mags[bus][0]
        err = abs(got - want)
        if err > worst:
            worst = err
            worst_bus = bus
        if err > VM_TOL:
            print(
                f"bus {bus}: MoonBit |V|={got:.9f}, pandapower={want:.9f}, "
                f"|dV|={err:.3e} pu",
                file=sys.stderr,
            )
            return 1

    loss_err = abs(metrics["loss_mw"] - ref_loss)
    ext_err = abs(metrics["root_injection_mw"] - ref_ext)
    if loss_err > P_TOL_MW or ext_err > P_TOL_MW:
        print(
            f"loss/injection: MoonBit {metrics['loss_mw']:.9f} / "
            f"{metrics['root_injection_mw']:.9f} MW vs pandapower {ref_loss:.9f} / "
            f"{ref_ext:.9f} MW (|d|={loss_err:.3e} / {ext_err:.3e})",
            file=sys.stderr,
        )
        return 1

    # 自洽：需求 = 数据表总负荷、平衡残差微小
    demand_ref = sum(b["p_mw"] for b in doc["buses"])
    if abs(metrics["demand_mw"] - demand_ref) > 1e-9:
        print(
            f"demand mismatch: {metrics['demand_mw']:.9f} vs fixture {demand_ref:.9f} MW",
            file=sys.stderr,
        )
        return 1
    if abs(metrics["balance_residual_mw"]) > 1e-9:
        print(
            f"power balance residual {metrics['balance_residual_mw']:.3e} MW too large",
            file=sys.stderr,
        )
        return 1

    print(
        f"IEEE 33-bus vs pandapower: PASS ({n_bus} buses, max |dV|={worst:.3e} pu "
        f"@{worst_bus}, tol {VM_TOL:.0e}; loss {metrics['loss_mw']:.6f} vs "
        f"{ref_loss:.6f} MW, |d|={loss_err:.3e}; slack {ext_err:.3e} MW; "
        f"iterations={int(metrics['iterations'])})"
    )
    print(
        "Scope: balanced feeder only (three identical phases). Unbalanced behaviour "
        "is not covered by this case."
    )
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except Exception as error:
        print(f"IEEE-33/pandapower comparison failed: {error}", file=sys.stderr)
        raise SystemExit(1)
