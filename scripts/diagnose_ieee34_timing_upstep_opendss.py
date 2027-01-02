#!/usr/bin/env python3
"""DIAGNOSTIC RECORD (not an acceptance gate):
IEEE 34 Mod 2 stepped profile probe against OpenDSS 0.9.4.

This script reproduces the exploratory up-step curves that showed event
differences in the earlier hardening round, prints both sides' complete event
lists, compares the control voltage / band margin at the first-divergence
states, and runs two controlled perturbations around the band boundary.

It is a diagnostic aid only: it is NOT wired into CI as an acceptance gate and
does not change the accepted down-step curve (scripts/
check_ieee34_timing_step_opendss.py) or any archived evidence.

Root cause found and fixed in 0.6.21 candidate: the timed-control pending queue
must model OpenDSS RegControl/ControlQueue TIMEDRIVEN behavior:
  * Sample in-band clears PendingTapChange and deletes the handle-tracked
    Delay action (`ControlActionHandle`), setting `Armed := FALSE`;
  * DoPendingAction after a tap always pushes a TapDelay follow-up action
    without saving its handle; an in-band reset cannot delete that queued item.
If a controller briefly returns to band and then goes out of band again before
that TapDelay follow-up fires (e.g. another controller acts in between),
OpenDSS still executes the stale follow-up action; the old simplified
`pending_since`/`blocked_until` implementation restarted Delay and differed.
"""

from __future__ import annotations

import cmath
import math
import pathlib
import subprocess
import sys

import opendssdirect as dss

ROOT = pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import ieee34_loader as L  # noqa: E402

DEMO = "examples/ieee34_timed_upstep_probe"
CONTROLLERS = ["creg1a", "creg1b", "creg1c", "creg2a", "creg2b", "creg2c"]
HORIZON_SEC = 120
DT_SEC = 1.0

PROFILES = [
    (
        "upstep_A",
        [(0.0, 1.0), (30.0, 1.06), (75.0, 0.94)],
        True,
    ),
    (
        "upstep_B",
        [(0.0, 1.0), (30.0, 1.03), (75.0, 0.90)],
        True,
    ),
    (
        "perturb_1.062_no_inband",
        [(0.0, 1.0), (30.0, 1.062), (75.0, 0.94)],
        False,
    ),
    (
        "perturb_1.058_narrow_inband",
        [(0.0, 1.0), (30.0, 1.058), (75.0, 0.94)],
        False,
    ),
]
BAND = {
    "creg1a": (121.0, 123.0),
    "creg1b": (121.0, 123.0),
    "creg1c": (121.0, 123.0),
    "creg2a": (123.0, 125.0),
    "creg2b": (123.0, 125.0),
    "creg2c": (123.0, 125.0),
}


def profile_at(steps: list[tuple[float, float]], t: float) -> float:
    value = steps[0][1]
    for start, mult in steps:
        if t >= start:
            value = mult
        else:
            break
    return value


def library_run(steps: list[tuple[float, float]]) -> dict:
    args = [
        "moon", "run", DEMO, "--target", "native",
        f"{steps[1][0]:g}", f"{steps[1][1]:g}",
        f"{steps[2][0]:g}", f"{steps[2][1]:g}",
    ]
    proc = subprocess.run(
        args, cwd=ROOT, check=True, capture_output=True, text=True, encoding="utf-8",
    )
    events = []
    taps = {}
    meta = {}
    snaps = {}
    params = ""
    for line in proc.stdout.splitlines():
        if line.startswith("params "):
            params = line[len("params "):].strip()
        elif line.startswith("event "):
            f = line.split()
            kv = dict(tok.split("=", 1) for tok in f[1:] if "=" in tok)
            events.append({
                "t": float(kv["t"]),
                "controller": kv["controller"],
                "from": int(kv["from"]),
                "to": int(kv["to"]),
            })
        elif line.startswith("tap "):
            f = line.split()
            taps[f[1]] = int(f[2])
        elif line.startswith("meta "):
            meta = dict(tok.split("=", 1) for tok in line.split()[1:] if "=" in tok)
        elif line.startswith("snapshot "):
            parts = line.split(" | ")
            t = int(round(float(parts[0].split("=")[1])))
            d = {}
            for part in parts[1:]:
                kv = dict(tok.split("=", 1) for tok in part.split(" ") if "=" in tok)
                name = part.split(" ")[0]
                d[name] = {
                    "tap": int(kv["tap"]),
                    "v_comp": float(kv["v_comp"]),
                    "in_band": kv["in_band"] == "true",
                    "stop": kv.get("stop", ""),
                }
            snaps[t] = d
    return {
        "events": events, "taps": taps, "meta": meta,
        "snaps": snaps, "params": params,
    }


def read_taps() -> dict[str, int]:
    out = {}
    for name in CONTROLLERS:
        dss.RegControls.Name(name)
        out[name] = int(dss.RegControls.TapNumber())
    return out


def controller_params(name: str) -> dict:
    dss.RegControls.Name(name)
    return {
        "name": name,
        "reg": dss.RegControls.Transformer(),
        "tap": int(dss.RegControls.TapNumber()),
        "ctr": float(dss.RegControls.CTPrimary()),
        "ptr": float(dss.RegControls.PTRatio()),
        "vreg": float(dss.RegControls.ForwardVreg()),
        "band": float(dss.RegControls.ForwardBand()),
        "r": float(dss.RegControls.ForwardR()),
        "x": float(dss.RegControls.ForwardX()),
        "wdg": int(dss.RegControls.Winding()),
    }


def winding_quantities(c: dict) -> tuple[complex, complex]:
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
    return vterm, i_wdg


def vcontrol_for(name: str) -> dict:
    c = controller_params(name)
    vterm, i_wdg = winding_quantities(c)
    vpt = vterm / c["ptr"]
    z = complex(c["r"], c["x"])
    vctl = vpt + z * (i_wdg / c["ctr"])
    mag = abs(vctl)
    lo = c["vreg"] - c["band"] / 2.0
    hi = c["vreg"] + c["band"] / 2.0
    return {
        "tap": c["tap"],
        "v_comp": mag,
        "lo": lo,
        "hi": hi,
        "margin": min(mag - lo, hi - mag),
    }


def prepare_time_mode(steps: list[tuple[float, float]]) -> tuple[int, float]:
    L.compile_official()
    dss.LoadShape.Name("default")
    npts = HORIZON_SEC + 1
    dss.Text.Command(f"LoadShape.default.npts={npts}")
    dss.Text.Command("LoadShape.default.sinterval=1")
    pm = [profile_at(steps, float(k)) for k in range(1, HORIZON_SEC + 1)]
    pm.append(profile_at(steps, 0.0))
    dss.LoadShape.PMult(pm)
    if int(dss.LoadShape.Npts()) != npts:
        raise RuntimeError(f"LoadShape.default npts mismatch: {dss.LoadShape.Npts()}")
    if abs(float(dss.LoadShape.SInterval()) - DT_SEC) > 1.0e-12:
        raise RuntimeError(
            f"LoadShape.default sinterval mismatch: {dss.LoadShape.SInterval()}"
        )
    pm_read = [float(x) for x in dss.LoadShape.PMult()]
    if len(pm_read) != npts:
        raise RuntimeError("LoadShape.default PMult length mismatch")
    for k, expected in enumerate(pm, start=1):
        if abs(pm_read[k - 1] - expected) > 1.0e-12:
            raise RuntimeError(
                f"LoadShape.default PMult readback mismatch at point {k}"
            )
    for cmd in [
        "set mode=daily",
        "set stepsize=1s",
        "set number=1",
        "set controlmode=time",
    ]:
        dss.Text.Command(cmd)
    mode = int(dss.Solution.Mode())
    cm = int(dss.Solution.ControlMode())
    step = float(dss.Solution.StepSize())
    number = int(dss.Solution.Number())
    if mode != 1 or cm != 2 or abs(step - DT_SEC) > 1.0e-12 or number != 1:
        raise RuntimeError(
            "OpenDSS time-mode readback mismatch "
            f"(mode={mode}, controlmode={cm}, stepsize={step}, number={number})"
        )
    return npts, float(dss.LoadShape.SInterval())


def open_dss_run(
    steps: list[tuple[float, float]], snap_ticks: set[int]
) -> dict:
    prepare_time_mode(steps)
    dss.Solution.SolveNoControl()
    dss.Solution.SampleDoControlActions()
    if abs(float(dss.Solution.Seconds())) > 1.0e-9:
        raise RuntimeError(
            f"prearm advanced time to {dss.Solution.Seconds()} s, expected 0"
        )
    t0_power = float(dss.Circuit.TotalPower()[0])
    prev = read_taps()
    if any(v != 0 for v in prev.values()):
        raise RuntimeError(f"unexpected initial taps: {prev}")
    events = []
    snaps = {}
    converged_all = True
    max_iter = 0
    for _ in range(HORIZON_SEC):
        dss.Solution.Solve()
        if not dss.Solution.Converged():
            converged_all = False
            raise RuntimeError("OpenDSS time-mode solve did not converge")
        try:
            max_iter = max(max_iter, int(dss.Solution.Iterations()))
        except Exception:  # noqa: BLE001
            pass
        t = float(dss.Solution.Seconds())
        ti = int(round(t))
        cur = read_taps()
        for name in CONTROLLERS:
            if cur[name] != prev[name]:
                events.append({
                    "t": t,
                    "controller": name,
                    "from": prev[name],
                    "to": cur[name],
                })
                if abs(cur[name] - prev[name]) != 1:
                    raise RuntimeError(
                        f"{name}: expected one-tap change, got "
                        f"{prev[name]}->{cur[name]} at t={t}"
                    )
        prev = cur
        if ti in snap_ticks:
            snaps[ti] = {name: vcontrol_for(name) for name in CONTROLLERS}
    if prev != read_taps():
        raise RuntimeError("tap parse mismatch at end")
    max_iterations = None
    max_control_iterations = None
    try:
        max_iterations = int(dss.Solution.MaxIterations())
    except Exception:  # noqa: BLE001
        pass
    try:
        max_control_iterations = int(dss.Solution.MaxControlIterations())
    except Exception:  # noqa: BLE001
        pass
    tolerance_note = "not exposed by opendssdirect 0.9.4 (model uses OpenDSS default)"
    return {
        "events": events,
        "taps": prev,
        "snaps": snaps,
        "t0_power": t0_power,
        "converged_all": converged_all,
        "observed_max_solver_iterations": max_iter,
        "tolerance": tolerance_note,
        "max_iterations": max_iterations,
        "max_control_iterations": max_control_iterations,
    }


def find_first_mismatch(odss: list[dict], lib: list[dict]):
    n = min(len(odss), len(lib))
    for i in range(n):
        a, b = odss[i], lib[i]
        if (
            abs(a["t"] - b["t"]) > 1.0e-9
            or a["controller"] != b["controller"]
            or a["from"] != b["from"]
            or a["to"] != b["to"]
        ):
            return i, a, b
    if len(odss) != len(lib):
        return n, (odss[n] if n < len(odss) else None), (lib[n] if n < len(lib) else None)
    return None, None, None


def print_state_comparison(lib: dict, odss: dict) -> None:
    # Library snapshot horizon=t evaluates at tick t before acting (last tick
    # only evaluates). OpenDSS snapshots are taken after Solve(t), i.e. after
    # same-tick control actions and re-solve.
    #   library snapshot t=42  == OpenDSS post-Solve t=41 (creg1a raised at 41)
    #   library snapshot t=43  == OpenDSS post-Solve t=42 (creg2s raised at 42)
    pairs = [
        ("pre-t42 (lib snap t=42 vs ODSS post-Solve t=41)", 42, 41),
        ("pre-t43 (lib snap t=43 vs ODSS post-Solve t=42)", 43, 42),
        ("post-t43? (lib snap t=57 vs ODSS post-Solve t=57)", 57, 57),
    ]
    print("\nSTATE / BAND MARGIN TABLE (profile upstep_A):")
    for label, lt, ot in pairs:
        if lt not in lib["snaps"] or ot not in odss["snaps"]:
            continue
        print(f"  {label}")
        for name in CONTROLLERS:
            lv = lib["snaps"][lt][name]
            ov = odss["snaps"][ot][name]
            lo, hi = BAND[name]
            lmargin = min(lv["v_comp"] - lo, hi - lv["v_comp"])
            omargin = min(ov["v_comp"] - lo, hi - ov["v_comp"])
            print(
                f"    {name}: tap lib={lv['tap']} odss={ov['tap']} | "
                f"lib_v={lv['v_comp']:.9f} odss_v={ov['v_comp']:.9f} "
                f"diff={lv['v_comp'] - ov['v_comp']:+.9f} V | "
                f"band=[{lo:.1f},{hi:.1f}] margin lib={lmargin:+.9f} V "
                f"odss={omargin:+.9f} V"
            )


def main() -> int:
    print("DIAGNOSTIC RECORD (non-acceptance gate): IEEE 34 up-step queue probe")
    print("OpenDSS:", dss.Basic.Version().strip())
    print(
        "profile parameters: piecewise-constant t=0 mult=1.0, then (t1,m1), "
        "(t2,m2), hold to 120 s; dt=1 s; tol=1e-10; max_iter=300"
    )
    all_ok = True
    for label, steps, full_events in PROFILES:
        print("\n===" , label, steps, "===")
        lib = library_run(steps)
        snap_ticks = {41, 42, 43, 57} if label == "upstep_A" else set()
        odss = open_dss_run(steps, snap_ticks)
        print("library:", lib["params"])
        print(
            f"library meta: events={len(lib['events'])} taps={lib['taps']} "
            f"meta={lib['meta']}"
        )
        print(
            f"OpenDSS: events={len(odss['events'])} taps={odss['taps']} "
            f"converged_all={odss['converged_all']} "
            f"tolerance={odss['tolerance']} max_iterations={odss['max_iterations']} "
            f"max_control_iterations={odss['max_control_iterations']} "
            f"observed_max_solver_iterations={odss['observed_max_solver_iterations']} "
            f"prearmed_t0_total_P={odss['t0_power']:.6f} kW"
        )
        idx, a, b = find_first_mismatch(odss["events"], lib["events"])
        if idx is None:
            print("first mismatch: none")
        else:
            print(f"first mismatch: event[{idx}] OpenDSS={a} library={b}")
        exact = idx is None
        taps_ok = odss["taps"] == lib["taps"]
        print(
            "DIAGNOSTIC strict exact (time + controller + from/to tap, zero "
            f"offset): {exact} ({len(odss['events'])}/{len(lib['events'])} events); "
            f"final taps identical: {taps_ok}"
        )
        if not (exact and taps_ok):
            all_ok = False
        if full_events:
            n = max(len(odss["events"]), len(lib["events"]))
            for i in range(n):
                a = odss["events"][i] if i < len(odss["events"]) else None
                b = lib["events"][i] if i < len(lib["events"]) else None
                same = (
                    a is not None and b is not None
                    and abs(a["t"] - b["t"]) <= 1.0e-9
                    and a["controller"] == b["controller"]
                    and a["from"] == b["from"] and a["to"] == b["to"]
                )
                print(
                    f"  event[{i:02d}] {'MATCH' if same else 'DIFF '} "
                    f"OpenDSS={a} library={b}"
                )
        if label == "upstep_A":
            print_state_comparison(lib, odss)
    print("\nDIAGNOSTIC result:", "all profiles exact match" if all_ok else "mismatch present")
    return 0 if all_ok else 1


if __name__ == "__main__":
    try:
        sys.stdout.reconfigure(encoding="utf-8")
        sys.stderr.reconfigure(encoding="utf-8")
    except Exception:  # noqa: BLE001
        pass
    try:
        raise SystemExit(main())
    except Exception as error:  # noqa: BLE001
        print(f"up-step diagnostic failed: {error}", file=sys.stderr)
        raise SystemExit(1)
