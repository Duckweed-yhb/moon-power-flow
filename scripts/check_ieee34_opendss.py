#!/usr/bin/env python3
"""IEEE 34-node test feeder (Mod 2): compare MoonBit against OpenDSS.

Loads cases/ieee34/ieee34Mod2.dss through scripts/ieee34_loader.py, solves the
same closed-loop mode on both sides (`controlmode=static`), and compares every
bus voltage (complex p.u.), every line conductor current (p.u. on each line's
voltage base) and the 3-phase VUF, plus the six RegControl final taps.

Writes docs/evidence/2026-12-19-ieee34/baseline.json and the raw MoonBit
output.  The 0.5% criterion (max |dV| <= 5e-3 p.u.) is the same as IEEE 123;
no tolerance is changed to make the check pass.
"""

from __future__ import annotations

import cmath
import json
import math
import pathlib
import subprocess
import sys

import opendssdirect as dss

try:
    sys.stdout.reconfigure(encoding="utf-8")
    sys.stderr.reconfigure(encoding="utf-8")
except Exception:
    pass

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import ieee34_loader as L  # noqa: E402

ROOT = pathlib.Path(__file__).resolve().parents[1]
OUTDIR = L.OUTDIR
BASELINE_JSON = OUTDIR / "baseline.json"
MOON_LOG = OUTDIR / "moonbit_static_closed_loop.txt"


def _finite_complex(z: complex) -> bool:
    return math.isfinite(z.real) and math.isfinite(z.imag)


def vuf_percent(per_node: dict[int, complex]) -> float:
    if not all(k in per_node for k in (1, 2, 3)):
        return 0.0
    va, vb, vc = per_node[1], per_node[2], per_node[3]
    a = cmath.rect(1.0, math.radians(120.0))
    v1 = (va + a * vb + a * a * vc) / 3.0
    v2 = (va + a * a * vb + a * vc) / 3.0
    if abs(v1) <= 1e-12:
        return 0.0
    return abs(v2) / abs(v1) * 100.0


def parse_moon(stdout: str) -> dict:
    buses: dict[str, dict[int, complex]] = {}
    lines: dict[str, dict[int, complex]] = {}
    counts: dict[str, int] = {}
    partial: dict[str, int] = {}
    metrics: dict[str, float] = {}
    taps: dict[str, int] = {}
    for raw in stdout.splitlines():
        f = raw.split()
        if not f:
            continue
        if f[0] == "v" and len(f) == 5:
            buses.setdefault(f[1], {})[int(f[2])] = cmath.rect(
                float(f[3]), math.radians(float(f[4]))
            )
        elif f[0] == "i" and len(f) == 5:
            lines.setdefault(f[1], {})[int(f[2])] = cmath.rect(
                float(f[3]), math.radians(float(f[4]))
            )
        elif f[0] in ("counts", "partial"):
            target = counts if f[0] == "counts" else partial
            for tok in f[1:]:
                if "=" in tok:
                    k, v = tok.split("=", 1)
                    target[k] = int(v)
        elif f[0] == "metric" and len(f) == 3:
            metrics[f[1]] = float(f[2])
        elif f[0] == "tap" and len(f) == 3:
            taps[f[1].lower()] = int(f[2])
    return {
        "buses": buses,
        "lines": lines,
        "counts": counts,
        "partial": partial,
        "metrics": metrics,
        "taps": taps,
    }


def collect_buses(bus_names: list[str]) -> dict[str, dict[int, complex]]:
    out: dict[str, dict[int, complex]] = {}
    for name in bus_names:
        dss.Circuit.SetActiveBus(name)
        nodes = [int(n) for n in dss.Bus.Nodes()]
        vm = dss.Bus.puVmagAngle()
        per: dict[int, complex] = {}
        for idx, node in enumerate(nodes):
            per[node] = cmath.rect(vm[2 * idx], math.radians(vm[2 * idx + 1]))
        out[name] = per
    return out


def collect_lines(data: dict) -> dict[str, dict[int, complex]]:
    out: dict[str, dict[int, complex]] = {}
    for line in data["lines"]:
        name = line["name"]
        dss.Circuit.SetActiveElement("line." + name)
        ncond = int(dss.CktElement.NumConductors())
        order = [int(x) for x in dss.CktElement.NodeOrder()]
        magang = dss.CktElement.CurrentsMagAng()
        per: dict[int, complex] = {}
        for idx in range(ncond):
            node = order[idx]
            per[node] = cmath.rect(
                magang[2 * idx], math.radians(magang[2 * idx + 1])
            ) / line["i_base_a"]
        out[name] = per
    return out


def main() -> int:
    try:
        data = L.extract_all()
    except Exception as exc:  # noqa: BLE001
        print("loader failed: " + type(exc).__name__ + ": " + str(exc), file=sys.stderr)
        return 1

    meta = data["meta"]
    counts = meta["counts"]
    partial = meta["partial"]
    bus_names = [b["name"] for b in data["buses"]]

    # ---- OpenDSS reference: same closed-loop mode (controlmode=static) ----
    try:
        dss.Text.Command("set controlmode=static")
        dss.Solution.Solve()
    except Exception as exc:  # noqa: BLE001
        print("opendss static solve failed: " + str(exc), file=sys.stderr)
        return 1
    if not dss.Solution.Converged():
        print("opendss static reference did not converge", file=sys.stderr)
        return 1
    odss_control_iterations = int(dss.Solution.ControlIterations())
    odss_iterations = int(dss.Solution.Iterations())
    odss_taps: dict[str, int] = {}
    for rc_name in sorted(dss.RegControls.AllNames()):
        dss.RegControls.Name(rc_name)
        odss_taps[str(rc_name).lower()] = int(dss.RegControls.TapNumber())
    odss_buses = collect_buses(bus_names)
    odss_lines = collect_lines(data)

    # ---- MoonBit side ----
    try:
        proc = subprocess.run(
            ["moon", "run", "examples/ieee34_demo", "--target", "native"],
            cwd=ROOT,
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
        )
    except Exception as exc:  # noqa: BLE001
        print("moon run spawn failed: " + str(exc), file=sys.stderr)
        return 1
    if proc.returncode != 0:
        print("moon run failed:\n" + proc.stdout + proc.stderr, file=sys.stderr)
        return 1
    moon = parse_moon(proc.stdout)
    if not moon["buses"] or not moon["lines"] or "iterations" not in moon["metrics"]:
        print("moon output incomplete (missing voltages/currents/metrics)", file=sys.stderr)
        return 1

    # Count assertions on both sides (loader and generated MoonBit inventory).
    required_counts = {
        "buses": 56,
        "lines": 51,
        "transformers": 8,
        "regulators": 6,
        "regcontrols": 6,
        "loads": 38,
        "capacitors": 2,
        "regulator_banks": 2,
        "transformer_branches": 4,
        "network_edges": 55,
        "line_charging_edges": 51,
    }
    for key, want in required_counts.items():
        got_py = counts.get(key)
        got_mb = moon["counts"].get(key)
        if got_py != want or got_mb != want:
            print(
                "count mismatch %s: python=%s moonbit=%s want=%s"
                % (key, got_py, got_mb, want),
                file=sys.stderr,
            )
            return 1
    for key in ("loads_wye", "loads_delta", "loads_model1", "loads_model2", "loads_model5",
                "loads_three_phase", "loads_single_phase"):
        got_py = counts.get(key)
        got_mb = moon["counts"].get(key)
        if got_py != got_mb:
            print(
                "count mismatch %s: python=%s moonbit=%s" % (key, got_py, got_mb),
                file=sys.stderr,
            )
            return 1
    required_partial = {
        "loads_model1_constant_power": counts["loads_model1"],
        "loads_model2_zip": counts["loads_model2"],
        "loads_model5_zip": counts["loads_model5"],
        "loads_zip_applied": counts["loads_model2"] + counts["loads_model5"],
        "regulators_fixed_default_tap": 0,
        "regulators_dynamic": 6,
        "regcontrols_closed_loop": 6,
        "source_series_impedance_modeled": 1,
        "station_transformers_delta_wye": 1,
        "station_transformers_wye_wye": 1,
    }
    for key, want in required_partial.items():
        got_py = partial.get(key)
        got_mb = moon["partial"].get(key)
        if got_py != want or got_mb != want:
            print(
                "partial mismatch %s: python=%s moonbit=%s want=%s"
                % (key, got_py, got_mb, want),
                file=sys.stderr,
            )
            return 1

    # Final RegControl taps must match the OpenDSS static reference one-for-one.
    taps_match = True
    for name in sorted(odss_taps):
        got = moon["taps"].get(name)
        if got is None:
            print("moon output missing tap for %s" % name, file=sys.stderr)
            return 1
        if got != odss_taps[name]:
            taps_match = False
            print(
                "regcontrol tap mismatch %s: moonbit=%s opendss=%s"
                % (name, got, odss_taps[name]),
                file=sys.stderr,
            )
    if not taps_match:
        return 1

    # Voltage comparison (complex p.u. on each bus's own voltage base).
    max_dv = 0.0
    at_dv = ""
    for name in bus_names:
        for node, want in odss_buses[name].items():
            got = moon["buses"].get(name, {}).get(node)
            if got is None or not _finite_complex(got):
                print("moon output missing/nonfinite bus %s node %d" % (name, node), file=sys.stderr)
                return 1
            d = abs(got - want)
            if d > max_dv:
                max_dv, at_dv = d, "%s.%d" % (name, node)

    # Line current comparison (complex p.u. on per-line voltage base).
    max_di = 0.0
    at_di = ""
    for line in data["lines"]:
        name = line["name"]
        for node, want in odss_lines[name].items():
            got = moon["lines"].get(name, {}).get(node)
            if got is None or not _finite_complex(got):
                print("moon output missing/nonfinite line %s node %d" % (name, node), file=sys.stderr)
                return 1
            d = abs(got - want)
            if d > max_di:
                max_di, at_di = d, "%s.%d" % (name, node)

    # VUF comparison on three-phase buses.
    threephase_buses = [
        name for name in bus_names
        if all(k in odss_buses[name] for k in (1, 2, 3))
    ]
    max_dvuf = 0.0
    at_dvuf = ""
    for name in threephase_buses:
        mb_per = moon["buses"].get(name, {})
        if not all(k in mb_per for k in (1, 2, 3)):
            print("moon output missing bus %s phases" % name, file=sys.stderr)
            return 1
        d = abs(vuf_percent(mb_per) - vuf_percent(odss_buses[name]))
        if d > max_dvuf:
            max_dvuf, at_dvuf = d, name

    within = max_dv <= 5.0e-3
    status_note = (
        "IEEE 34 Mod 2: max|dV| <= 5e-3 p.u. (0.5%%), max|dV|=%.6e p.u." % max_dv
        if within
        else "IEEE 34 Mod 2: max|dV| > 5e-3 p.u. (0.5%%), max|dV|=%.6e p.u." % max_dv
    )
    baseline = {
        "environment": {
            "opendssdirect": getattr(dss, "__version__", "unknown"),
            "python": sys.version.split()[0],
        },
        "model": "cases/ieee34/ieee34Mod2.dss (official IEEE 34 Mod 2, 56 buses)",
        "loader": "scripts/ieee34_loader.py + scripts/gen_ieee34.py",
        "reference_mode_note": (
            "MoonBit and OpenDSS both run the six RegControls closed loop "
            "(controlmode=static); initial taps are the OpenDSS load-time tap numbers."
        ),
        "counts": counts,
        "partial": partial,
        "opendss_reference": {
            "converged": bool(dss.Solution.Converged()),
            "control_mode": "static (RegControl closed loop)",
            "iterations": odss_iterations,
            "control_iterations": odss_control_iterations,
            "regcontrol_taps": odss_taps,
            "threephase_buses": len(threephase_buses),
        },
        "moonbit_baseline": {
            "converged": True,
            "iterations": int(moon["metrics"]["iterations"]),
            "control_iters": int(moon["metrics"].get("control_iters", 0)),
            "control_converged": bool(moon["metrics"].get("control_converged", 0) == 1),
            "regcontrol_taps": moon["taps"],
            "regcontrol_taps_match_opendss": True,
            "solver_max_dv_pu": moon["metrics"].get("max_dv"),
            "moonbit_counts_line": moon["counts"],
            "moonbit_partial_line": moon["partial"],
        },
        "comparison": {
            "max_dv_pu": max_dv,
            "max_dv_at": at_dv,
            "max_di_pu": max_di,
            "max_di_at": at_di,
            "max_dvuf_pp": max_dvuf,
            "max_dvuf_at": at_dvuf,
            "within_0_5_percent": within,
            "status_note": status_note,
        },
    }
    OUTDIR.mkdir(parents=True, exist_ok=True)
    BASELINE_JSON.write_text(json.dumps(baseline, indent=1), encoding="utf-8")
    MOON_LOG.write_text(proc.stdout, encoding="utf-8")

    print("official counts: " + json.dumps(counts, sort_keys=True))
    print("partial: " + json.dumps(partial, sort_keys=True))
    print("[opendss reference] iterations=%d control_iterations=%d taps=%s" % (
        odss_iterations, odss_control_iterations, json.dumps(odss_taps, sort_keys=True)))
    print("[moonbit baseline] iterations=%d control_iters=%d taps=%s" % (
        int(moon["metrics"]["iterations"]),
        int(moon["metrics"].get("control_iters", 0)),
        json.dumps(moon["taps"], sort_keys=True)))
    print("[IEEE 34 comparison] max |dV|=%.6e pu @ %s; max |dI|=%.6e pu @ %s; max |dVUF|=%.6e pp @ %s" % (
        max_dv, at_dv, max_di, at_di, max_dvuf, at_dvuf))
    print("IEEE 34 criterion (max|dV| <=5e-3 pu): %s" % ("PASS" if within else "NOT PASS"))
    print("wrote " + str(BASELINE_JSON))
    return 0 if within else 1


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except SystemExit:
        raise
    except Exception as exc:  # noqa: BLE001
        print("unexpected error: " + type(exc).__name__ + ": " + str(exc), file=sys.stderr)
        raise SystemExit(1)
