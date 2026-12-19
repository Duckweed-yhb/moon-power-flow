#!/usr/bin/env python3
"""IEEE 123 full model (M1b): baseline + trend comparison with OpenDSS.

Loads the official cases/ieee123/IEEE123Master.dss full model through the
loader (132 buses / 126 line elements incl. 8 switches / 8 transformers =
7 regulators + XFM1 / 7 RegControls / 91 loads / 4 capacitors), runs the
generated MoonBit case with delta-delta XFM1 and the RegControl closed loop,
and compares against OpenDSS in the same closed-loop mode (`controlmode=static`;
`controlmode=on` is silently rejected by opendssdirect 0.9.4).  Writes:

  docs/evidence/2026-12-19-xfm1-regcontrol/baseline.json
  docs/evidence/2026-12-19-xfm1-regcontrol/README.md (human summary)

The trend comparison reports max |dV|, max |dI| and VUF difference plus the
7 final RegControl taps.  The 0.5% criterion is checked explicitly and the
result is recorded as-is (no tolerance is changed).
"""

from __future__ import annotations

import cmath
import json
import math
import os
import pathlib
import subprocess
import sys
import traceback

import opendssdirect as dss

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import ieee123_full_loader as L  # noqa: E402

ROOT = pathlib.Path(__file__).resolve().parents[1]
OUTDIR = L.OUTDIR
DEFENSIVE_DIR = ROOT / "docs" / "evidence" / "2026-12-19-defensive-xfm1-off"
BASELINE_JSON = OUTDIR / "baseline.json"
PREV_BASELINE_JSON = ROOT / "docs" / "evidence" / "2026-12-18-ieee123-zip-source" / "baseline.json"
PREV_TREND_FALLBACK = {
    "max_dv_pu": 1.6955969189142814e-02,
    "max_di_pu": 9.739913781805866e-03,
    "max_dvuf_pp": 4.919257567830215e-02,
}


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


def collect_lines(data: dict) -> tuple[dict[str, dict[int, complex]], list[str]]:
    out: dict[str, dict[int, complex]] = {}
    i0_names: list[str] = []
    for line in data["lines"]:
        name = line["name"]
        dss.Circuit.SetActiveElement("line." + name)
        ncond = int(dss.CktElement.NumConductors())
        order = [int(x) for x in dss.CktElement.NodeOrder()]
        magang = dss.CktElement.CurrentsMagAng()
        per: dict[int, complex] = {}
        for idx in range(ncond):
            node = order[idx]
            per[node] = cmath.rect(magang[2 * idx], math.radians(magang[2 * idx + 1])) / L.I_BASE_A
        out[name] = per
        if ncond == 3 and all(k in per for k in (1, 2, 3)):
            i0_names.append(name)
    return out, i0_names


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
    return {"buses": buses, "lines": lines, "counts": counts, "partial": partial, "metrics": metrics, "taps": taps}


def main() -> int:
    try:
        sys.stdout.reconfigure(encoding="utf-8")
        sys.stderr.reconfigure(encoding="utf-8")
    except Exception:
        pass
    try:
        data = L.extract_all()
    except Exception as exc:  # noqa: BLE001
        print("loader failed: " + type(exc).__name__ + ": " + str(exc), file=sys.stderr)
        return 1

    meta = data["meta"]
    counts = meta["counts"]
    partial = meta["partial"]
    bus_names = [b["name"] for b in data["buses"]]

    # ---- Defensive reference: OpenDSS controlmode=off, fixed default taps [1,1] ----
    # L.extract_all() compiles the official model with controlmode=off and solves it;
    # snapshot that state before switching to static for the closed-loop comparison.
    odss_off_buses = collect_buses(bus_names)
    odss_off_lines, odss_off_i0_names = collect_lines(data)
    odss_off_3phase_buses = [
        name for name in bus_names if all(k in odss_off_buses[name] for k in (1, 2, 3))
    ]
    odss_off_vuf = {name: vuf_percent(odss_off_buses[name]) for name in odss_off_3phase_buses}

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
    odss_taps: dict[str, int] = {}
    for rc_name in sorted(dss.RegControls.AllNames()):
        dss.RegControls.Name(rc_name)
        odss_taps[str(rc_name).lower()] = int(dss.RegControls.TapNumber())
    odss_buses: dict[str, dict[int, complex]] = {}
    for name in bus_names:
        dss.Circuit.SetActiveBus(name)
        nodes = [int(n) for n in dss.Bus.Nodes()]
        vm = dss.Bus.puVmagAngle()
        per: dict[int, complex] = {}
        for idx, node in enumerate(nodes):
            per[node] = cmath.rect(vm[2 * idx], math.radians(vm[2 * idx + 1]))
        odss_buses[name] = per

    odss_lines: dict[str, dict[int, complex]] = {}
    odss_i0_names = []
    for line in data["lines"]:
        name = line["name"]
        dss.Circuit.SetActiveElement("line." + name)
        ncond = int(dss.CktElement.NumConductors())
        order = [int(x) for x in dss.CktElement.NodeOrder()]
        magang = dss.CktElement.CurrentsMagAng()
        per = {}
        for idx in range(ncond):
            node = order[idx]
            per[node] = cmath.rect(magang[2 * idx], math.radians(magang[2 * idx + 1])) / L.I_BASE_A
        odss_lines[name] = per
        if ncond == 3 and all(k in per for k in (1, 2, 3)):
            odss_i0_names.append(name)

    # OpenDSS per-line I0 and VUF
    odss_i0 = []
    for name in odss_i0_names:
        per = odss_lines[name]
        i0 = (per[1] + per[2] + per[3]) / 3.0
        odss_i0.append((abs(i0), name))
    odss_i0_max, odss_i0_at = max(odss_i0, key=lambda kv: kv[0])
    odss_i0_max_a = odss_i0_max * L.I_BASE_A

    odss_3phase_buses = [name for name in bus_names if all(k in odss_buses[name] for k in (1, 2, 3))]
    odss_vuf = {name: vuf_percent(odss_buses[name]) for name in odss_3phase_buses}
    odss_vuf_max_bus = max(odss_vuf, key=lambda k: odss_vuf[k])
    odss_vuf_max = odss_vuf[odss_vuf_max_bus]

    # ---- MoonBit side ----
    try:
        proc = subprocess.run(
            ["moon", "run", "examples/ieee123_full_demo", "--target", "native"],
            cwd=ROOT, capture_output=True, text=True, encoding="utf-8", errors="replace",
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

    # ---- Defensive MoonBit run: fixed default taps, RegControl bypassed, XFM1 only ----
    env_fixed = os.environ.copy()
    env_fixed["IEEE123_FIXED_TAP"] = "1"
    try:
        proc_fixed = subprocess.run(
            ["moon", "run", "examples/ieee123_full_demo", "--target", "native"],
            cwd=ROOT, capture_output=True, text=True, encoding="utf-8", errors="replace",
            env=env_fixed,
        )
    except Exception as exc:  # noqa: BLE001
        print("fixed moon run spawn failed: " + str(exc), file=sys.stderr)
        return 1
    if proc_fixed.returncode != 0:
        print("fixed moon run failed:\n" + proc_fixed.stdout + proc_fixed.stderr, file=sys.stderr)
        return 1
    moon_fixed = parse_moon(proc_fixed.stdout)
    if (
        not moon_fixed["buses"]
        or not moon_fixed["lines"]
        or int(moon_fixed["metrics"].get("fixed_tap_xfm1_only", 0)) != 1
    ):
        print("fixed moon output incomplete or wrong mode", file=sys.stderr)
        return 1

    # Required count assertions on both sides (loader and generated MoonBit inventory).
    required = {
        "buses": 132, "line_elements": 126, "switches": 8,
        "regulators": 7, "regcontrols": 7, "loads": 91,
        "transformers": 8, "xfm1": 1, "capacitors": 4,
    }
    for key, want in required.items():
        got_py = counts.get(key)
        got_mb = moon["counts"].get(key)
        if got_py != want or got_mb != want:
            print("count mismatch %s: python=%s moonbit=%s want=%s" % (key, got_py, got_mb, want), file=sys.stderr)
            return 1
    required_partial = {
        "loads_model1_constant_power": 59,
        "loads_model2_zip": 17,
        "loads_model5_zip": 15,
        "loads_zip_applied": 32,
        "source_series_impedance_modeled": 1,
        "regulators_fixed_default_tap": 0,
        "regulators_dynamic": 7,
        "regcontrols_closed_loop": 7,
        "xfm1_delta_delta_modeled": 1,
    }
    for key, want in required_partial.items():
        got_py = partial.get(key)
        got_mb = moon["partial"].get(key)
        if got_py != want or got_mb != want:
            print("partial mismatch %s: python=%s moonbit=%s want=%s" % (key, got_py, got_mb, want), file=sys.stderr)
            return 1

    # Final RegControl taps must match the OpenDSS static reference one-for-one.
    for name in sorted(odss_taps):
        got = moon["taps"].get(name)
        if got is None:
            print("moon output missing tap for %s" % name, file=sys.stderr)
            return 1
        if got != odss_taps[name]:
            print(
                "regcontrol tap mismatch %s: moonbit=%s opendss=%s"
                % (name, got, odss_taps[name]),
                file=sys.stderr,
            )
            return 1

    # MoonBit baseline over the same official sets as the OpenDSS baseline.
    mb_i0 = []
    for name in odss_i0_names:
        per = moon["lines"].get(name, {})
        if not all(k in per for k in (1, 2, 3)):
            print("moon output missing line %s phases" % name, file=sys.stderr)
            return 1
        i0 = (per[1] + per[2] + per[3]) / 3.0
        mb_i0.append((abs(i0), name))
    mb_i0_max, mb_i0_at = max(mb_i0, key=lambda kv: kv[0])
    mb_i0_max_a = mb_i0_max * L.I_BASE_A

    mb_vuf = {}
    for name in odss_3phase_buses:
        per = moon["buses"].get(name, {})
        if not all(k in per for k in (1, 2, 3)):
            print("moon output missing bus %s phases" % name, file=sys.stderr)
            return 1
        mb_vuf[name] = vuf_percent(per)
    mb_vuf_max_bus = max(mb_vuf, key=lambda k: mb_vuf[k])
    mb_vuf_max = mb_vuf[mb_vuf_max_bus]

    # Trend comparison: complex voltage / current differences in pu, VUF diff in pp.
    max_dv = max_di = 0.0
    at_dv = at_di = ""
    for name in bus_names:
        for node, want in odss_buses[name].items():
            got = moon["buses"].get(name, {}).get(node)
            if got is None or not _finite_complex(got):
                print("moon output missing/nonfinite bus %s node %d" % (name, node), file=sys.stderr)
                return 1
            d = abs(got - want)
            if d > max_dv:
                max_dv, at_dv = d, "%s.%d" % (name, node)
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
    max_dvuf = 0.0
    at_dvuf = ""
    for name in odss_3phase_buses:
        d = abs(mb_vuf[name] - odss_vuf[name])
        if d > max_dvuf:
            max_dvuf, at_dvuf = d, name

    # ---- Defensive fixed-tap XFM1-only comparison (OpenDSS controlmode=off) ----
    fixed_max_dv = fixed_max_di = 0.0
    fixed_at_dv = fixed_at_di = ""
    for name in bus_names:
        for node, want in odss_off_buses[name].items():
            got = moon_fixed["buses"].get(name, {}).get(node)
            if got is None or not _finite_complex(got):
                print("fixed moon output missing/nonfinite bus %s node %d" % (name, node), file=sys.stderr)
                return 1
            d = abs(got - want)
            if d > fixed_max_dv:
                fixed_max_dv, fixed_at_dv = d, "%s.%d" % (name, node)
    for line in data["lines"]:
        name = line["name"]
        for node, want in odss_off_lines[name].items():
            got = moon_fixed["lines"].get(name, {}).get(node)
            if got is None or not _finite_complex(got):
                print("fixed moon output missing/nonfinite line %s node %d" % (name, node), file=sys.stderr)
                return 1
            d = abs(got - want)
            if d > fixed_max_di:
                fixed_max_di, fixed_at_di = d, "%s.%d" % (name, node)
    fixed_vuf = {}
    for name in odss_off_3phase_buses:
        per = moon_fixed["buses"].get(name, {})
        if not all(k in per for k in (1, 2, 3)):
            print("fixed moon output missing bus %s phases" % name, file=sys.stderr)
            return 1
        fixed_vuf[name] = vuf_percent(per)
    fixed_max_dvuf = 0.0
    fixed_at_dvuf = ""
    for name in odss_off_3phase_buses:
        d = abs(fixed_vuf[name] - odss_off_vuf[name])
        if d > fixed_max_dvuf:
            fixed_max_dvuf, fixed_at_dvuf = d, name
    fixed_field = {
        "mode": "OpenDSS controlmode=off, RegControl bypassed, fixed default regulator taps [1,1]; MoonBit case_ieee123_full() base net with XFM1 delta-delta/zero-sequence blocking + ZIP 32/32 + source impedance",
        "regcontrol_active": False,
        "max_dv_pu": fixed_max_dv,
        "max_dv_at": fixed_at_dv,
        "max_di_pu": fixed_max_di,
        "max_di_at": fixed_at_di,
        "max_dvuf_pp": fixed_max_dvuf,
        "max_dvuf_at": fixed_at_dvuf,
        "within_0_5_percent": fixed_max_dv <= 5.0e-3,
        "status_note": (
            "fixed-tap XFM1-only: max|dV| <= 5e-3 p.u. (0.5%%), max|dV|=%.6e p.u." % fixed_max_dv
            if fixed_max_dv <= 5.0e-3
            else "fixed-tap XFM1-only: max|dV| > 5e-3 p.u. (0.5%%), max|dV|=%.6e p.u." % fixed_max_dv
        ),
    }

    previous = dict(PREV_TREND_FALLBACK)
    previous_source = "previous evidence docs/evidence/2026-12-18-ieee123-zip-source/baseline.json (0.6.8)"
    if PREV_BASELINE_JSON.exists():
        try:
            prev_doc = json.loads(PREV_BASELINE_JSON.read_text(encoding="utf-8"))
            prev_trend = prev_doc.get("trend_comparison", {})
            previous = {
                "max_dv_pu": float(prev_trend.get("max_dv_pu", previous["max_dv_pu"])),
                "max_di_pu": float(prev_trend.get("max_di_pu", previous["max_di_pu"])),
                "max_dvuf_pp": float(prev_trend.get("max_dvuf_pp", previous["max_dvuf_pp"])),
            }
        except Exception:
            pass
    root_bus_name = "150"
    mb_root_v = moon["buses"].get(root_bus_name, {})
    odss_root_v = odss_buses.get(root_bus_name, {})
    baseline = {
        "environment": {
            "opendssdirect": getattr(dss, "__version__", "unknown"),
            "python": sys.version.split()[0],
        },
        "model": "cases/ieee123/IEEE123Master.dss (official three-wire full model)",
        "loader": "scripts/ieee123_full_loader.py + scripts/gen_ieee123_full.py",
        "reference_mode_note": (
            "0.6.9 compares MoonBit and OpenDSS with the same RegControl closed-loop "
            "mode (controlmode=static; opendssdirect 0.9.4 silently rejects controlmode=on). "
            "previous_0_6_8 values were measured with controlmode=off (fixed default taps)."
        ),
        "counts": counts,
        "partial": partial,
        "opendss_reference": {
            "converged": bool(dss.Solution.Converged()),
            "control_mode": "static (RegControl closed loop; controlmode=on rejected by opendssdirect 0.9.4)",
            "iterations": int(dss.Solution.Iterations()),
            "control_iterations": odss_control_iterations,
            "regcontrol_taps": odss_taps,
            "max_i0_abs_a": odss_i0_max_a,
            "max_i0_at": odss_i0_at,
            "i0_lines_compared": len(odss_i0_names),
            "vuf_max_pct": odss_vuf_max,
            "vuf_max_at": odss_vuf_max_bus,
            "vuf_buses_compared": len(odss_3phase_buses),
            "root_bus_150_v_pu": {
                str(k): abs(v) for k, v in sorted(odss_root_v.items())
            },
        },
        "moonbit_baseline": {
            "converged": True,
            "iterations": int(moon["metrics"]["iterations"]),
            "control_iters": int(moon["metrics"].get("control_iters", 0)),
            "control_converged": bool(moon["metrics"].get("control_converged", 0) == 1),
            "regcontrol_taps": moon["taps"],
            "regcontrol_taps_match_opendss": True,
            "solver_max_dv_pu": moon["metrics"].get("max_dv"),
            "max_i0_abs_a": mb_i0_max_a,
            "max_i0_at": mb_i0_at,
            "vuf_max_pct": mb_vuf_max,
            "vuf_max_at": mb_vuf_max_bus,
            "root_bus_150_v_pu": {
                str(k): abs(v) for k, v in sorted(mb_root_v.items())
            },
            "moonbit_counts_line": moon["counts"],
            "moonbit_partial_line": moon["partial"],
        },
        "trend_comparison": {
            "max_dv_pu": max_dv,
            "max_dv_at": at_dv,
            "max_di_pu": max_di,
            "max_di_at": at_di,
            "max_dvuf_pp": max_dvuf,
            "max_dvuf_at": at_dvuf,
            "within_0_5_percent": max_dv <= 5.0e-3,
            "status_note": (
                "max|dV| <= 5e-3 p.u. (0.5%%), max|dV|=%.6e p.u." % max_dv
                if max_dv <= 5.0e-3
                else "max|dV| > 5e-3 p.u. (0.5%%), max|dV|=%.6e p.u." % max_dv
            ),
        },
        "defensive_fixed_tap_xfm1_only": fixed_field,
        "previous_0_6_8": {
            "source": previous_source,
            "max_dv_pu": previous["max_dv_pu"],
            "max_di_pu": previous["max_di_pu"],
            "max_dvuf_pp": previous["max_dvuf_pp"],
        },
    }
    OUTDIR.mkdir(parents=True, exist_ok=True)
    BASELINE_JSON.write_text(json.dumps(baseline, indent=1), encoding="utf-8")
    DEFENSIVE_DIR.mkdir(parents=True, exist_ok=True)
    (DEFENSIVE_DIR / "moonbit_static_closed_loop.txt").write_text(proc.stdout, encoding="utf-8")
    (DEFENSIVE_DIR / "moonbit_fixed_tap_xfm1_only.txt").write_text(proc_fixed.stdout, encoding="utf-8")
    (DEFENSIVE_DIR / "fixed_tap_xfm1_only.json").write_text(json.dumps(fixed_field, indent=1), encoding="utf-8")

    print("official counts: " + json.dumps(counts, sort_keys=True))
    print("partial: " + json.dumps(partial, sort_keys=True))
    print("[moonbit baseline] iterations=%d solver max |dV|=%.3e pu max |I0|=%.6f A @ %s VUF max=%.6f %% @ %s" % (
        baseline["moonbit_baseline"]["iterations"],
        baseline["moonbit_baseline"]["solver_max_dv_pu"] or 0.0,
        mb_i0_max_a, mb_i0_at, mb_vuf_max, mb_vuf_max_bus,
    ))
    print("[opendss reference] iterations=%d max |I0|=%.6f A @ %s VUF max=%.6f %% @ %s" % (
        baseline["opendss_reference"]["iterations"],
        odss_i0_max_a, odss_i0_at, odss_vuf_max, odss_vuf_max_bus,
    ))
    print("[trend comparison new 0.6.9] max |dV|=%.6e pu @ %s; max |dI|=%.6e pu @ %s; max |dVUF|=%.6e pp @ %s" % (
        max_dv, at_dv, max_di, at_di, max_dvuf, at_dvuf,
    ))
    print("[trend comparison previous 0.6.8] max |dV|=%.6e pu; max |dI|=%.6e pu; max |dVUF|=%.6e pp" % (
        previous["max_dv_pu"], previous["max_di_pu"], previous["max_dvuf_pp"],
    ))
    print("[regcontrol taps] moonbit=" + json.dumps(moon["taps"], sort_keys=True) + " opendss=" + json.dumps(odss_taps, sort_keys=True))
    print("M1b full-model baseline written; max|dV| criterion (<=5e-3 pu): %s" % ("PASS" if max_dv <= 5.0e-3 else "NOT PASS"))
    print("[defensive fixed-tap XFM1-only vs OpenDSS controlmode=off] max |dV|=%.6e pu @ %s; max |dI|=%.6e pu @ %s; max |dVUF|=%.6e pp @ %s" % (
        fixed_max_dv, fixed_at_dv, fixed_max_di, fixed_at_di, fixed_max_dvuf, fixed_at_dvuf,
    ))
    print("defensive fixed-tap XFM1-only criterion (max|dV| <=5e-3 pu): %s" % ("PASS" if fixed_max_dv <= 5.0e-3 else "NOT PASS"))
    print("wrote " + str(BASELINE_JSON))
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except SystemExit:
        raise
    except Exception as exc:  # noqa: BLE001
        print("unexpected error: " + type(exc).__name__ + ": " + str(exc), file=sys.stderr)
        raise SystemExit(1)
