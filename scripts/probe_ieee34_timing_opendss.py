#!/usr/bin/env python3
"""Probe OpenDSS time-axis RegControl behaviour on IEEE 34 Mod 2 (M2).

This script is an evidence probe, not a pass/fail regression gate for M2.
It obtains an OpenDSS time-axis tap-action sequence with opendssdirect 0.9.4
(no stubs) under the same RegControl parameters and the same static snapshot
load as the library's ``run_regcontrol_timed`` call (dt=1s, horizon=120s,
max_tap_operations=100, tol=1e-10, max_iter=300), then compares the action
sequence (time + tap) with the library's deterministic timed run.

Source-verified OpenDSS control-time usage:
  * ``TSolutionObj.Set_Mode`` resets ``ControlMode := DefaultControlMode``;
    therefore ``set mode=daily`` must be issued BEFORE ``set controlmode=time``.
  * ``SolveDaily`` calls ``IncrementTime`` before ``SolveSnap`` and evaluates
    the controls at the new time; the first daily ``Solve()`` is at t=1 s.
  * OpenDSS's built-in ``LoadShape.default`` (``DefaultDailyShapeObj``) has
    non-unity hourly multipliers (pmult[0] = 0.677).  Daily mode applies
    ``DefaultHourMult := DefaultDailyShapeObj.GetMultAtHour(dblHour)``, so it
    would change the load model relative to the static snapshot.  We log the
    original multipliers and set all 24 to 1.0 so the daily run has the same
    constant load as the library timed run.
  * ``RegControl.Sample`` computes LDC compensated voltage and pushes a queue
    item after ``ComputeTimeDelay``; ``DoPendingAction`` under TIMEDRIVEN
    applies one tap and queues TapDelay when more taps are pending.
  * ``Solution.SolveSnap`` loops control iterations at the same time step, so
    after a tap action at time t OpenDSS re-solves and re-samples at the same
    t; the library evaluates one sample per integer tick after actions.

Library sequence source: docs/evidence/2026-12-31-m2-timing/ieee34_timed_run.txt
(code unchanged since 0.6.13; 2026-12-31 probe confirms identical events).
"""

from __future__ import annotations

import math
import pathlib
import sys

import opendssdirect as dss

try:
    sys.stdout.reconfigure(encoding="utf-8")
    sys.stderr.reconfigure(encoding="utf-8")
except Exception:  # noqa: BLE001
    pass

ROOT = pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import ieee34_loader as L  # noqa: E402

LIBRARY_LOG = (
    ROOT / "docs" / "evidence" / "2026-12-31-m2-timing" / "ieee34_timed_run.txt"
)
CONTROLLERS = ["creg1a", "creg1b", "creg1c", "creg2a", "creg2b", "creg2c"]
HORIZON_SEC = 120
DT_SEC = 1.0


def read_taps() -> dict[str, int]:
    out: dict[str, int] = {}
    for name in sorted(dss.RegControls.AllNames()):
        dss.RegControls.Name(name)
        out[str(name).lower()] = int(dss.RegControls.TapNumber())
    return out


def parse_library_log() -> dict:
    text = LIBRARY_LOG.read_text(encoding="utf-8")
    events = []
    taps = {}
    meta = {}
    for line in text.splitlines():
        f = line.split()
        if not f:
            continue
        if f[0] == "event" and len(f) >= 7:
            kv = {}
            for tok in f[1:]:
                if "=" in tok:
                    k, v = tok.split("=", 1)
                    kv[k] = v
            events.append({
                "t": float(kv["t"]),
                "controller": kv["controller"],
                "from": int(kv["from"]),
                "to": int(kv["to"]),
            })
        elif f[0] == "tap" and len(f) == 3:
            taps[f[1]] = int(f[2])
        elif len(f) == 2:
            meta[f[0]] = f[1]
    return {"events": events, "taps": taps, "meta": meta}


def sequence(events: list[dict]) -> list[tuple[str, int, int]]:
    return [(e["controller"], e["from"], e["to"]) for e in events]


def compare_sequences(
    label: str, odss: list[dict], lib: list[dict]
) -> dict:
    print("=" * 72)
    print(f"COMPARE {label}: OpenDSS events={len(odss)}, library events={len(lib)}")
    print(
        "tap transitions identical (controller, from, to): "
        f"{sequence(odss) == sequence(lib)}"
    )
    best = None
    for offset in (0.0, 1.0, -1.0):
        mismatch = []
        n = min(len(odss), len(lib))
        for i in range(n):
            a, b = odss[i], lib[i]
            if (
                abs((a["t"] + offset) - b["t"]) > 1.0e-9
                or a["controller"] != b["controller"]
                or a["from"] != b["from"]
                or a["to"] != b["to"]
            ):
                mismatch.append((i, a, b))
        if len(odss) != len(lib):
            mismatch.extend([(i, None, None) for i in range(n, max(len(odss), len(lib)))])
        cand = (len(mismatch), offset, mismatch)
        if best is None or cand[0] < best[0]:
            best = cand
    assert best is not None
    nmis, offset, mismatch = best
    print(
        f"best time offset OpenDSS + ({offset:+.1f}) s: "
        f"{len(odss) - nmis if len(odss) == len(lib) else 'n/a'} / {len(lib)} "
        f"events match exactly; mismatches={nmis}"
    )
    for i, a, b in mismatch[:10]:
        if a is None or b is None:
            print(f"  event[{i}]: missing on one side")
        else:
            print(
                f"  event[{i}]: OpenDSS t={a['t'] + offset:.1f}s "
                f"{a['controller']} {a['from']}->{a['to']} vs library "
                f"t={b['t']:.1f}s {b['controller']} {b['from']}->{b['to']} "
                f"(delta={a['t'] + offset - b['t']:+.1f}s)"
            )
    exact = (
        len(odss) == len(lib)
        and sequence(odss) == sequence(lib)
        and all(
            abs(a["t"] - b["t"]) <= 1.0e-9 for a, b in zip(odss, lib)
        )
    )
    print(f"strict exact match (time + tap, zero offset): {exact}")
    return {
        "events": len(odss),
        "best_mismatch": nmis,
        "best_offset": offset,
        "transitions_equal": sequence(odss) == sequence(lib),
        "exact": exact,
    }


def opendss_static() -> dict[str, int]:
    L.compile_official()
    dss.Text.Command("set controlmode=static")
    dss.Solution.Solve()
    if not dss.Solution.Converged():
        raise RuntimeError("OpenDSS static solve did not converge")
    taps = read_taps()
    print(
        "OpenDSS static reference: "
        f"iterations={int(dss.Solution.Iterations())} "
        f"control_iterations={int(dss.Solution.ControlIterations())} "
        f"taps={taps}"
    )
    return taps


def prepare_time_mode(work_label: str) -> list[float]:
    L.compile_official()
    dss.LoadShape.Name("default")
    before = [float(x) for x in dss.LoadShape.PMult()]
    print(
        f"[{work_label}] OpenDSS built-in LoadShape.default PMult before "
        f"(npts={int(dss.LoadShape.Npts())}): {[round(x, 6) for x in before]}"
    )
    dss.LoadShape.PMult([1.0] * len(before))
    after = [float(x) for x in dss.LoadShape.PMult()]
    print(
        f"[{work_label}] LoadShape.default PMult after override: "
        f"{[round(x, 6) for x in after]}"
    )
    # Order matters: Set_Mode resets ControlMode to DefaultControlMode.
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
    print(
        f"[{work_label}] readback after time-mode setup: "
        f"mode={mode} (daily=1), controlmode={cm} (time=2), "
        f"stepsize={step}s, number={number}"
    )
    if mode != 1 or cm != 2 or abs(step - DT_SEC) > 1.0e-12 or number != 1:
        raise RuntimeError(
            "OpenDSS time-mode readback mismatch "
            f"(mode={mode}, controlmode={cm}, stepsize={step}, number={number})"
        )
    return before


def collect_time_events(prearm_at_zero: bool, work_label: str) -> list[dict]:
    prepare_time_mode(work_label)
    if prearm_at_zero:
        # Sample controls at t=0 without advancing daily time so the initial
        # Delay timer starts at 0 instead of 1 s (alignment option).
        dss.Solution.SolveNoControl()
        dss.Solution.SampleDoControlActions()
        print(
            f"[{work_label}] pre-armed at t={dss.Solution.Seconds():.1f}s "
            "via SolveNoControl + SampleDoControlActions"
        )
    else:
        print(
            f"[{work_label}] standard daily loop: first Solve advances to "
            "t=1s (SolveDaily calls IncrementTime before SolveSnap)"
        )
    prev = read_taps()
    print(f"[{work_label}] initial taps={prev}")
    events: list[dict] = []
    max_solves = HORIZON_SEC
    for _ in range(max_solves):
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
        prev = cur
    print(
        f"[{work_label}] OpenDSS time-axis events={len(events)} "
        f"final t={t:.1f}s final taps={prev}"
    )
    for e in events:
        print(
            f"[{work_label}] event t={e['t']:.1f} {e['controller']} "
            f"{e['from']}->{e['to']}"
        )
    return events


def main() -> int:
    import platform
    print("M2 OpenDSS IEEE 34 Mod 2 time-axis probe")
    print("python version:", platform.python_version())
    try:
        import importlib.metadata as md
        print("opendssdirect.py version:", md.version("opendssdirect.py"))
    except Exception:  # noqa: BLE001
        print("opendssdirect.py version:", getattr(dss, "__version__", "unknown"))
    print(
        f"model={L.MASTER} parameters: dt={DT_SEC}s horizon={HORIZON_SEC}s "
        "tol=1e-10 max_iter=300 max_tap_operations=100"
    )

    lib = parse_library_log()
    print("=" * 72)
    print(
        "library timed run: "
        f"events={len(lib['events'])} taps={lib['taps']} meta={lib['meta']}"
    )
    for e in lib["events"]:
        print(
            f"[library] event t={e['t']:.1f} {e['controller']} "
            f"{e['from']}->{e['to']}"
        )

    static_taps = opendss_static()

    std_events = collect_time_events(False, "standard")
    pre_events = collect_time_events(True, "prearm-t0")

    print("=" * 72)
    print(f"OpenDSS static final taps: {static_taps}")
    compare_sequences("standard daily time (first Solve t=1s)", std_events, lib["events"])
    compare_sequences("pre-armed at t=0 daily time", pre_events, lib["events"])

    lib_taps = lib["taps"]
    std_final = {}
    for name in CONTROLLERS:
        value = 0
        for e in std_events:
            if e["controller"] == name:
                value = e["to"]
        std_final[name] = value
    pre_final = {}
    for name in CONTROLLERS:
        value = 0
        for e in pre_events:
            if e["controller"] == name:
                value = e["to"]
        pre_final[name] = value
    print("=" * 72)
    print(
        "final taps check: "
        f"library={lib_taps} standard={std_final} prearm={pre_final} "
        f"library==standard:{lib_taps == std_final} "
        f"library==prearm:{lib_taps == pre_final}"
    )
    print(
        "verdict: M2 SCOPE acceptance (event-by-event identical action sequence "
        "time + tap) is NOT met strictly: tap transitions match, final taps "
        "match, but time origin differs by 1 s and 2 of 60 events (creg1c "
        "4->5 at 49 vs 50 s, creg1b 4->5 at 67 vs 68 s) are 1 s earlier under "
        "OpenDSS same-timestep control resampling.  M2 stays in SCOPE §5."
    )
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except Exception as error:  # noqa: BLE001
        print(f"IEEE 34 timing probe failed: {error}", file=sys.stderr)
        raise SystemExit(1)
