#!/usr/bin/env python3
"""M2 strict IEEE 34 Mod 2 timed-control comparison with a stepped load profile.

Library side: ``examples/ieee34_timed_step_demo`` runs
``run_regcontrol_timed_with_profile`` with ``dt=1s``, ``horizon=120s``,
``max_tap_operations=100``, ``tol=1e-10``, ``max_iter=300`` and the
``ieee34_regcontrol_specs()`` parameters.  The explicit load profile is a
piecewise-constant (stepped) multiplier: 1.0 on ``[0, 40)``, 0.93 on
``[40, 80)``, 0.86 on ``[80, 120]``.  Unlike the constant snapshot baseline
(60 events, 13/5/5/12/13/12) and the linear ramp (46 events,
10/4/3/10/9/10), this profile drops in two steps, producing a distinct event
sequence (53 events) and final tap position (11/4/4/9/10/11).

OpenDSS side (opendssdirect 0.9.4, no stubs):
  * compile ``cases/ieee34/ieee34Mod2.dss`` through ``ieee34_loader`` (every
    load already has ``daily=default``);
  * replace ``LoadShape.default`` with a 1-second-resolution daily shape:
    ``npts=121``, ``sinterval=1``, ``PMult`` sampled from the same stepped
    profile.  OpenDSS daily shape indexing (measured, see
    ``docs/evidence/2027-01-m2-load-profile/``): at time t seconds the shape
    uses ``Round(t / (SInterval))`` with the value at index
    ``(idx - 1) mod Npts``; in particular t=0 reads the **last** point.  We
    therefore store ``[f(1), ..., f(120), f(0)]`` so that t=0..120 on the
    prearmed timeline carry exactly f(t); for a piecewise-constant profile
    this also puts the step value at the first sample of each segment;
  * order matters: ``set mode=daily``, ``set stepsize=1s``, ``set number=1``,
    ``set controlmode=time`` (``Set_Mode`` resets ControlMode);
  * time origin: as in ``check_ieee34_timing_opendss.py`` we pre-arm controls
    at t=0 with ``SolveNoControl() + SampleDoControlActions()`` (no time
    advance) and then run the daily loop of 120 one-second ``Solve()`` steps,
    so OpenDSS timestamps are measured from t=0 like the library's
    ``tick * dt`` definition.

Strict acceptance (SCOPE §5 M2 wording): every event (time + controller +
from/to tap) must match event-by-event with zero time offset, no tolerance
relaxation, no dropped events, and final taps must be identical.  This script
exits 0 only when both sides match exactly.
"""

from __future__ import annotations

import pathlib
import subprocess
import sys

import opendssdirect as dss

ROOT = pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import ieee34_loader as L  # noqa: E402

DEMO = "examples/ieee34_timed_step_demo"
CONTROLLERS = ["creg1a", "creg1b", "creg1c", "creg2a", "creg2b", "creg2c"]
HORIZON_SEC = 120
DT_SEC = 1.0
# Stepped (piecewise-constant) profile: 1.0, step down to 0.93 at t=40 s,
# step down to 0.86 at t=80 s, hold to 120 s.
PROFILE_STEPS = [
    (0.0, 1.0),
    (40.0, 0.93),
    (80.0, 0.86),
]


def profile_at(t: float) -> float:
    value = PROFILE_STEPS[0][1]
    for start, mult in PROFILE_STEPS:
        if t >= start:
            value = mult
        else:
            break
    return value


def library_run() -> dict:
    proc = subprocess.run(
        ["moon", "run", DEMO, "--target", "native"],
        cwd=ROOT, check=True, capture_output=True, text=True, encoding="utf-8",
    )
    events = []
    taps = {}
    meta = {}
    for line in proc.stdout.splitlines():
        f = line.split()
        if not f:
            continue
        if f[0] == "event":
            kv = dict(tok.split("=", 1) for tok in f[1:] if "=" in tok)
            events.append({
                "t": float(kv["t"]),
                "controller": kv["controller"],
                "from": int(kv["from"]),
                "to": int(kv["to"]),
            })
        elif f[0] == "tap" and len(f) >= 3:
            taps[f[1]] = int(f[2])
        elif f[0] == "meta":
            meta = dict(tok.split("=", 1) for tok in f[1:] if "=" in tok)
    if not events or len(taps) != len(CONTROLLERS) or not meta:
        raise RuntimeError("could not parse MoonBit timed step demo output")
    return {"events": events, "taps": taps, "meta": meta}


def read_taps() -> dict[str, int]:
    out = {}
    for name in CONTROLLERS:
        dss.RegControls.Name(name)
        out[name] = int(dss.RegControls.TapNumber())
    return out


def prepare_time_mode() -> tuple[int, float, float]:
    L.compile_official()
    dss.LoadShape.Name("default")
    # Resample default daily shape at 1s resolution: t=1..120 -> f(1..120),
    # t=0 (daily index wrap) -> f(0), so prearmed t=0 carries f(0).
    npts = HORIZON_SEC + 1
    dss.Text.Command(f"LoadShape.default.npts={npts}")
    dss.Text.Command("LoadShape.default.sinterval=1")
    pm = [profile_at(float(k)) for k in range(1, HORIZON_SEC + 1)]
    pm.append(profile_at(0.0))
    dss.LoadShape.PMult(pm)
    if int(dss.LoadShape.Npts()) != npts:
        raise RuntimeError(f"LoadShape.default npts mismatch: {dss.LoadShape.Npts()}")
    if abs(float(dss.LoadShape.SInterval()) - DT_SEC) > 1.0e-12:
        raise RuntimeError(
            f"LoadShape.default sinterval mismatch: {dss.LoadShape.SInterval()}"
        )
    pm_read = [float(x) for x in dss.LoadShape.PMult()]
    if len(pm_read) != npts:
        raise RuntimeError(
            f"LoadShape.default PMult length mismatch: {len(pm_read)} vs {npts}"
        )
    for k, expected in enumerate(pm, start=1):
        if abs(pm_read[k - 1] - expected) > 1.0e-12:
            raise RuntimeError(
                "LoadShape.default PMult readback mismatch at point "
                f"{k}: {pm_read[k - 1]} vs {expected}"
            )
    for k in [40, 80, 120]:
        if abs(pm_read[k - 1] - profile_at(float(k))) > 1.0e-12:
            raise RuntimeError(
                f"LoadShape.default step value mismatch at t={k}: "
                f"{pm_read[k - 1]} vs {profile_at(float(k))}"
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
    return npts, float(dss.LoadShape.SInterval()), float(pm[0])


def open_dss_events() -> tuple[list[dict], float, dict[float, float]]:
    npts, _, _ = prepare_time_mode()
    dss.Solution.SolveNoControl()
    dss.Solution.SampleDoControlActions()
    if abs(float(dss.Solution.Seconds())) > 1.0e-9:
        raise RuntimeError(
            f"prearm advanced time to {dss.Solution.Seconds()} s, expected 0"
        )
    t0_power = float(dss.Circuit.TotalPower()[0])
    powers = {0.0: t0_power}
    prev = read_taps()
    if any(v != 0 for v in prev.values()):
        raise RuntimeError(f"unexpected initial taps: {prev}")
    events: list[dict] = []
    for _ in range(HORIZON_SEC):
        dss.Solution.Solve()
        if not dss.Solution.Converged():
            raise RuntimeError("OpenDSS time-mode solve did not converge")
        t = float(dss.Solution.Seconds())
        if abs(t - round(t)) < 1.0e-9 and int(round(t)) in (1, 40, 80, 120):
            powers[float(int(round(t)))] = float(dss.Circuit.TotalPower()[0])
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
    if prev != read_taps():
        raise RuntimeError("tap parse mismatch at end")
    return events, t0_power, powers


def strict_exact(odss: list[dict], lib: list[dict]) -> bool:
    if len(odss) != len(lib):
        return False
    for a, b in zip(odss, lib):
        if (
            abs(a["t"] - b["t"]) > 1.0e-9
            or a["controller"] != b["controller"]
            or a["from"] != b["from"]
            or a["to"] != b["to"]
        ):
            return False
    return True


def final_taps_from_events(events: list[dict]) -> dict[str, int]:
    out = {name: 0 for name in CONTROLLERS}
    for e in events:
        out[e["controller"]] = e["to"]
    return out


def main() -> int:
    lib = library_run()
    print("OpenDSS version:", dss.Basic.Version().strip())
    print(
        "profile: piecewise constant t=0s mult=1.0, step to 0.93 at t=40s, "
        "step to 0.86 at t=80s, hold to 120s (sample t=0..120, dt=1s)"
    )
    print(
        f"library timed step run: events={len(lib['events'])} "
        f"taps={lib['taps']} meta={lib['meta']}"
    )

    odss_events, t0_power, powers = open_dss_events()
    final_taps = read_taps()
    print(
        "OpenDSS daily shape: npts=121 sinterval=1s PMult=[f(1)..f(120),f(0)] "
        f"readback verified (t=40 -> 0.93, t=80 -> 0.86); "
        f"prearmed t=0 total P={t0_power:.6f} kW"
    )
    if powers:
        sampled = ", ".join(
            f"t={int(t)}s P={powers[t]:.6f} kW" for t in sorted(powers)
        )
        print(f"OpenDSS sampled total P: {sampled}")
    print(
        f"OpenDSS prearmed t=0 daily timeline: events={len(odss_events)} "
        f"final taps={final_taps}"
    )

    events_ok = strict_exact(odss_events, lib["events"])
    taps_ok = final_taps == lib["taps"]
    event_final_taps = final_taps_from_events(odss_events)
    print(
        "prearmed t=0 strict exact (time + controller + from/to tap, zero offset): "
        f"{events_ok} ({len(odss_events)}/{len(lib['events'])} events)"
    )
    print(f"final taps identical: {taps_ok} ({lib['taps']})")
    if event_final_taps != final_taps:
        print(
            f"WARNING: final taps from events differ: {event_final_taps}",
            file=sys.stderr,
        )

    mismatches = []
    if len(odss_events) == len(lib["events"]):
        for i, (a, b) in enumerate(zip(odss_events, lib["events"])):
            if (
                abs(a["t"] - b["t"]) > 1.0e-9
                or a["controller"] != b["controller"]
                or a["from"] != b["from"]
                or a["to"] != b["to"]
            ):
                mismatches.append((i, a, b))
    else:
        mismatches.append(
            (-1, {"t": len(odss_events)}, {"t": len(lib["events"])})
        )
    for i, a, b in mismatches[:10]:
        print(f"  MISMATCH event[{i}]: OpenDSS={a} library={b}", file=sys.stderr)

    if not (events_ok and taps_ok):
        print("M2 timing step criterion: FAIL", file=sys.stderr)
        return 1

    print(
        f"M2 IEEE 34 timing step criterion: PASS - {len(lib['events'])}/"
        f"{len(lib['events'])} events identical (time + controller + from/to "
        "tap, zero offset, prearmed t=0 daily timeline, piecewise-constant "
        "load profile 1.0 -> 0.93 at 40 s -> 0.86 at 80 s), final taps "
        f"{'/'.join(str(lib['taps'][name]) for name in CONTROLLERS)} (library) / "
        f"{'/'.join(str(final_taps[name]) for name in CONTROLLERS)} (OpenDSS) identical"
    )
    return 0


if __name__ == "__main__":
    try:
        sys.stdout.reconfigure(encoding="utf-8")
        sys.stderr.reconfigure(encoding="utf-8")
    except Exception:  # noqa: BLE001
        pass
    try:
        raise SystemExit(main())
    except Exception as error:  # noqa: BLE001
        print(f"IEEE 34 timing step comparison failed: {error}", file=sys.stderr)
        raise SystemExit(1)
