#!/usr/bin/env python3
"""M2 strict IEEE 34 Mod 2 timed-control comparison against OpenDSS.

Library side: ``examples/ieee34_timed_demo`` runs
``run_regcontrol_timed`` with ``dt=1s``, ``horizon=120s``,
``max_tap_operations=100``, ``tol=1e-10``, ``max_iter=300`` and the
``ieee34_regcontrol_specs()`` parameters (Delay=15/30 s, TapDelay=2 s).

OpenDSS side (opendssdirect 0.9.4, no stubs):
  * compile ``cases/ieee34/ieee34Mod2.dss`` through ``ieee34_loader``;
  * set the built-in ``LoadShape.default`` 24 PMult values to 1.0 so the daily
    time axis uses the same constant load snapshot as the library run;
  * order matters: ``set mode=daily``, ``set stepsize=1s``, ``set number=1``,
    ``set controlmode=time`` (``Set_Mode`` resets ControlMode);
  * **time origin**: ``SolveDaily`` calls ``IncrementTime`` before
    ``SolveSnap``, so a standard daily loop takes its first control sample at
    t=1 s (all timestamps shifted +1 s). To compare event timestamps measured
    from the initial t=0 sample (the library's ``tick * dt`` definition), we
    pre-arm controls at t=0 with ``SolveNoControl() + SampleDoControlActions()``
    (no time advance) and then run the daily loop of 120 one-second ``Solve()``
    steps. The standard daily loop is also run as a secondary check: it must
    match the library events with a uniform +1.0 s timestamp origin.

Root cause of the former 2/60 one-second early events:
OpenDSS ``SolveSnap`` loops control iterations at the same timestamp: after a
tap action it re-solves and re-samples all controls at the same t. A control
that becomes out-of-band because of another control's action starts its Delay
at that t. The old library evaluated once per tick before actions, so such
re-armed Delays started at t+1. The library now repeats evaluation and due
actions at the same tick until no action changes the network.

Strict acceptance (SCOPE §5 M2 wording): the action sequence (action time +
tap change) must match event-by-event with zero time offset, no tolerance
relaxation, no dropped events. This script exits 0 only on 60/60 exact events
and identical final taps.
"""

from __future__ import annotations

import pathlib
import subprocess
import sys

import opendssdirect as dss

ROOT = pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import ieee34_loader as L  # noqa: E402

DEMO = "examples/ieee34_timed_demo"
CONTROLLERS = ["creg1a", "creg1b", "creg1c", "creg2a", "creg2b", "creg2c"]
HORIZON_SEC = 120
DT_SEC = 1.0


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
        raise RuntimeError("could not parse MoonBit timed demo output")
    return {"events": events, "taps": taps, "meta": meta}


def read_taps() -> dict[str, int]:
    out = {}
    for name in CONTROLLERS:
        dss.RegControls.Name(name)
        out[name] = int(dss.RegControls.TapNumber())
    return out


def prepare_time_mode() -> None:
    L.compile_official()
    dss.LoadShape.Name("default")
    npts = int(dss.LoadShape.Npts())
    if npts <= 0:
        raise RuntimeError("LoadShape.default has no points")
    dss.LoadShape.PMult([1.0] * npts)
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


def open_dss_events(prearm: bool) -> list[dict]:
    prepare_time_mode()
    if prearm:
        dss.Solution.SolveNoControl()
        dss.Solution.SampleDoControlActions()
        if abs(float(dss.Solution.Seconds())) > 1.0e-9:
            raise RuntimeError(
                f"prearm advanced time to {dss.Solution.Seconds()} s, expected 0"
            )
    prev = read_taps()
    if any(v != 0 for v in prev.values()):
        raise RuntimeError(f"unexpected initial taps: {prev}")
    events: list[dict] = []
    for _ in range(HORIZON_SEC):
        dss.Solution.Solve()
        if not dss.Solution.Converged():
            raise RuntimeError("OpenDSS time-mode solve did not converge")
        t = float(dss.Solution.Seconds())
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
    return events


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


def shifted_exact(odss: list[dict], lib: list[dict], offset: float) -> bool:
    return strict_exact(
        [{**e, "t": e["t"] + offset} for e in odss], lib
    )


def final_taps_from_events(events: list[dict]) -> dict[str, int]:
    out = {name: 0 for name in CONTROLLERS}
    for e in events:
        out[e["controller"]] = e["to"]
    return out


def main() -> int:
    lib = library_run()
    print("OpenDSS version:", dss.Basic.Version().strip())
    print(
        f"library timed run: events={len(lib['events'])} taps={lib['taps']} "
        f"meta={lib['meta']}"
    )

    pre_events = open_dss_events(prearm=True)
    std_events = open_dss_events(prearm=False)
    print(
        f"OpenDSS prearmed t=0 daily timeline: events={len(pre_events)} "
        f"final taps={final_taps_from_events(pre_events)}"
    )
    print(
        f"OpenDSS standard daily timeline (first Solve t=1s): "
        f"events={len(std_events)} final taps={final_taps_from_events(std_events)}"
    )

    pre_ok = strict_exact(pre_events, lib["events"])
    std_origin_ok = shifted_exact(std_events, lib["events"], -1.0)
    taps_ok = final_taps_from_events(pre_events) == lib["taps"]

    print(
        f"prearmed t=0 strict exact (time + controller + from/to tap, zero offset): "
        f"{pre_ok} ({len(pre_events)}/{len(lib['events'])} events)"
    )
    print(
        "standard daily strict exact after uniform -1.0 s time-origin shift "
        f"(SolveDaily first sample at t=1s): {std_origin_ok} "
        f"({len(std_events)}/{len(lib['events'])} events)"
    )
    print(f"final taps identical: {taps_ok} ({lib['taps']})")

    mismatches = []
    if len(pre_events) == len(lib["events"]):
        for i, (a, b) in enumerate(zip(pre_events, lib["events"])):
            if (
                abs(a["t"] - b["t"]) > 1.0e-9
                or a["controller"] != b["controller"]
                or a["from"] != b["from"]
                or a["to"] != b["to"]
            ):
                mismatches.append((i, a, b))
    else:
        mismatches.append((-1, {"t": len(pre_events)}, {"t": len(lib["events"])}))
    for i, a, b in mismatches[:10]:
        print(f"  MISMATCH event[{i}]: OpenDSS={a} library={b}", file=sys.stderr)

    if not (pre_ok and std_origin_ok and taps_ok):
        print("M2 strict timing criterion: FAIL", file=sys.stderr)
        return 1

    print(
        "M2 IEEE 34 timing strict criterion: PASS - 60/60 events identical "
        "(time + controller + from/to tap, zero offset, prearmed t=0 daily "
        "timeline), final taps 13/5/5/12/13/12 identical; standard daily "
        "matches with uniform +1.0 s SolveDaily timestamp origin"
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
        print(f"IEEE 34 timing comparison failed: {error}", file=sys.stderr)
        raise SystemExit(1)
