#!/usr/bin/env python3
"""IEEE 123 official-node imbalance subset (load S66c): OpenDSS vs this library.

Second ②③ E1 subset for M1a, after the balanced four-bus subset
{150, 150r, 149, 1} in `check_ieee123_subset.py`. This one carries a real
unbalanced source: the official single-phase spot load `S66c` (75 kW + j35 kvar,
Wye, Model=1, phase 3 at bus 66) at the end of its official upstream chain.

Selection rule (chosen by official properties and load size, not by VUF): among the official
IEEE 123 single-phase spot loads (`Phases=1`), take Wye, Model=1 (constant
power, the model this kernel solves), bus carrying all three phases, and an
upstream chain whose branches are all three-phase lines / the three-phase
regulator `reg1a` (no single-phase regulator bank, no 1/2-phase line). The
largest such load is S66c (75 kW); its chain has 17 official branches and 18
official buses. Every other line / load / transformer / capacitor / regcontrol
is disabled on the OpenDSS side; the MoonBit side builds exactly the same
18-bus network from the JSON this script dumps. No official data file is
changed (the case-insensitive filename alias is staged in a temp dir).

0.6.5 added the 3x3 phase-to-phase charging capacitance (OpenDSS CMatrix) to
the solver. 0.6.6 aligns this subset with the other two subsets by running
both sides twice and comparing each same-mode pair:
  * cmatrix ON  (official default; MoonBit `case_ieee123_imbalance()`)
  * cmatrix OFF (linecode CMatrix zeroed; MoonBit `..._no_charging()`)
and records the legacy pre-0.6.5 pairing (OpenDSS ON vs MoonBit without charging).
The ON-mode dump still writes `2026-12-16-ieee123-imbalance/opendss.json`
(the generator source), and the ON/OFF comparison is written to
`docs/evidence/2026-12-18-ieee123-cmatrix-io/imbalance.json`.

What is compared (tolerance 1e-3, unchanged from the balanced subset):
  * per-bus, per-node voltage (pu),
  * per-line, per-conductor current (pu),
  * per-line zero-sequence current I0 = (Ia + Ib + Ic)/3 (pu, magnitude+angle),
  * per-bus VUF = |V2|/|V1| * 100 (%).

Every Text.Command goes through run(): a failing command prints the command text
and exits 1. `--dump-only` writes opendss.json and stops (regenerate the MoonBit
case with `python scripts/gen_ieee123_imbalance.py`).
"""

from __future__ import annotations

import atexit
import cmath
import json
import math
import os
import pathlib
import shutil
import subprocess
import sys
import tempfile

import opendssdirect as dss

ROOT = pathlib.Path(__file__).resolve().parents[1]
MASTER = ROOT / "cases" / "ieee123" / "IEEE123Master.dss"
OUTDIR = ROOT / "docs" / "evidence" / "2026-12-16-ieee123-imbalance"
OPEN_DSS_JSON = OUTDIR / "opendss.json"
MOONBIT_JSON = OUTDIR / "moonbit.json"
SOLVER_OUTDIR = ROOT / "docs" / "evidence" / "2026-12-18-ieee123-cmatrix-io"
SOLVER_JSON = SOLVER_OUTDIR / "imbalance.json"
TOL_PU = 1.0e-3
S_BASE_KVA = 5000.0
V_BASE_KV = 4.16
Z_BASE = V_BASE_KV * V_BASE_KV / (S_BASE_KVA / 1000.0)
I_BASE_A = S_BASE_KVA / (math.sqrt(3.0) * V_BASE_KV)
FREQ_HZ = 60.0
DEMO = "examples/ieee123_imbalance_demo"

SUBSET_BUSES = [
    "150", "150r", "149", "1", "7", "8", "13", "152", "52", "53",
    "54", "57", "60", "62", "63", "64", "65", "66",
]
# (kind, official element name, from bus, to bus) in radial source->load order
EDGES = [
    ("tx", "reg1a", "150", "150r"),
    ("line", "sw1", "150r", "149"),
    ("line", "l115", "149", "1"),
    ("line", "l3", "1", "7"),
    ("line", "l7", "7", "8"),
    ("line", "l10", "8", "13"),
    ("line", "sw2", "13", "152"),
    ("line", "l116", "152", "52"),
    ("line", "l52", "52", "53"),
    ("line", "l53", "53", "54"),
    ("line", "l55", "54", "57"),
    ("line", "l58", "57", "60"),
    ("line", "l61", "60", "62"),
    ("line", "l62", "62", "63"),
    ("line", "l63", "63", "64"),
    ("line", "l64", "64", "65"),
    ("line", "l65", "65", "66"),
]
SUBSET_LINES = [name for kind, name, _, _ in EDGES if kind == "line"]
SUBSET_LOAD = "s66c"
LOAD_BUS = "66"
LOAD_NODE = 3
KEEP = {"transformer.reg1a", "load.s66c", "vsource.source"} | {
    "line." + name for name in SUBSET_LINES
}


def run(cmd: str) -> None:
    try:
        dss.Text.Command(cmd)
    except Exception as exc:  # noqa: BLE001 - report the command text, then exit 1
        print("OpenDSS command failed: " + cmd, file=sys.stderr)
        print("  -> " + str(exc), file=sys.stderr)
        raise SystemExit(1)


def stage_model_dir() -> pathlib.Path:
    """Copy cases/ieee123 to a temp dir with a case-insensitive filename alias.

    IEEE123Master.dss line 31 has `Redirect IEEELinecodes.DSS` while the file
    is `IEEELineCodes.DSS`; Windows is case-insensitive, Linux (CI) is not.
    Staging a copy with `IEEELinecodes.DSS` added keeps the official data files
    untouched and makes the script work on both filesystems.
    """
    work = pathlib.Path(tempfile.mkdtemp(prefix="ieee123-"))
    atexit.register(shutil.rmtree, work, ignore_errors=True)
    src_dir = MASTER.parent
    for p in sorted(src_dir.iterdir()):
        if p.is_file() and p.suffix.lower() == ".dss":
            shutil.copyfile(p, work / p.name)
    alias = work / "IEEELinecodes.DSS"
    canonical = work / "IEEELineCodes.DSS"
    if not alias.exists() and canonical.exists():
        shutil.copyfile(canonical, alias)
    return work


def set_linecode_cmatrix_off() -> None:
    """Zero the CMatrix of every line element (the cmatrix-off reference run).

    Editing linecode.CMatrix alone does not change the line objects that copied
    the linecode at compile time (OpenDSS keeps a per-line copy), so the cmatrix
    must be zeroed on each line element itself.
    """
    for el in list(dss.Circuit.AllElementNames()):
        if not el.lower().startswith("line."):
            continue
        dss.Circuit.SetActiveElement(el)
        nph = int(dss.CktElement.NumConductors())
        if nph == 3:
            mat = "[0 | 0 0 | 0 0 0]"
        elif nph == 2:
            mat = "[0 | 0 0]"
        else:
            mat = "[0]"
        run("edit " + el + " cmatrix=" + mat)


def solve_mode(cmatrix_on: bool, with_models: bool = False) -> dict:
    run("clear")
    run("compile " + str(stage_model_dir() / "IEEE123Master.dss"))
    run("set controlmode=off")
    run("solve")
    if not dss.Solution.Converged():
        raise RuntimeError("full model did not converge")
    # disable everything outside the imbalance subset
    for el in list(dss.Circuit.AllElementNames()):
        low = el.lower()
        if low in KEEP:
            continue
        if low.startswith(("line.", "load.", "transformer.", "capacitor.", "regcontrol.")):
            run("disable " + el)
    if not cmatrix_on:
        set_linecode_cmatrix_off()
    run("solve")
    if not dss.Solution.Converged():
        raise RuntimeError(
            "imbalance subset did not converge (cmatrix_on=%s)" % cmatrix_on)

    out = {"buses": {}, "lines": {}, "i0": {}, "vuf": {}, "edge_models": []}
    for name in SUBSET_BUSES:
        dss.Circuit.SetActiveBus(name)
        nodes = [int(n) for n in dss.Bus.Nodes()]
        vm = dss.Bus.puVmagAngle()
        per = {}
        for idx, node in enumerate(nodes):
            per[node] = [vm[2 * idx], vm[2 * idx + 1]]
        out["buses"][name] = per
        if all(k in per for k in (1, 2, 3)):
            va = cmath.rect(per[1][0], math.radians(per[1][1]))
            vb = cmath.rect(per[2][0], math.radians(per[2][1]))
            vc = cmath.rect(per[3][0], math.radians(per[3][1]))
            a = cmath.rect(1.0, math.radians(120.0))
            v1 = (va + a * vb + a * a * vc) / 3.0
            v2 = (va + a * a * vb + a * vc) / 3.0
            out["vuf"][name] = (abs(v2) / abs(v1) * 100.0) if abs(v1) > 1e-12 else 0.0

    edge_by_name = {name.lower(): (frm, to) for _, name, frm, to in EDGES}
    for name in SUBSET_LINES:
        frm, to = edge_by_name[name.lower()]
        dss.Circuit.SetActiveElement("line." + name)
        ncond = int(dss.CktElement.NumConductors())
        order = [int(x) for x in dss.CktElement.NodeOrder()]
        magang = dss.CktElement.CurrentsMagAng()
        bus_names = dss.CktElement.BusNames()
        first_bus = bus_names[0].split(".")[0].lower() if bus_names else ""
        sign = 1.0 if first_bus == frm else -1.0
        per = {}
        comp = {}
        for idx in range(ncond):
            node = order[idx]
            cur = cmath.rect(magang[2 * idx], math.radians(magang[2 * idx + 1])) * sign
            cur = cur / I_BASE_A
            per[node] = [abs(cur), math.degrees(cmath.phase(cur))]
            comp[node] = cur
        out["lines"][name] = per
        if ncond == 3 and all(k in comp for k in (1, 2, 3)):
            i0 = (comp[1] + comp[2] + comp[3]) / 3.0
            out["i0"][name] = [abs(i0), math.degrees(cmath.phase(i0))]

    if with_models:
        for kind, name, frm, to in EDGES:
            if kind == "tx":
                out["edge_models"].append({
                    "kind": "tx", "name": name, "from": frm, "to": to,
                })
                continue
            dss.Lines.Name(name)
            r = list(dss.Lines.RMatrix())
            x = list(dss.Lines.XMatrix())
            c = list(dss.Lines.CMatrix())
            n = int(round(math.sqrt(len(r))))
            if n != 3:
                raise RuntimeError("line %s matrix is not 3x3" % name)
            out["edge_models"].append({
                "kind": "line", "name": name, "from": frm, "to": to,
                "length": float(dss.Lines.Length()),
                "rmatrix": [r[i * n:(i + 1) * n] for i in range(n)],
                "xmatrix": [x[i * n:(i + 1) * n] for i in range(n)],
                "cmatrix": [c[i * n:(i + 1) * n] for i in range(n)],
            })

        dss.Loads.Name(SUBSET_LOAD)
        dss.Circuit.SetActiveElement("load." + SUBSET_LOAD)
        load_bus_raw = dss.CktElement.BusNames()[0]
        try:
            load_kv = float(dss.Loads.kV())
        except Exception:  # noqa: BLE001 - fall back to the official line value
            load_kv = 2.4
        out["meta"] = {
            "source": "OpenDSS on cases/ieee123/IEEE123Master.dss with everything outside the imbalance subset disabled",
            "subset_buses": SUBSET_BUSES,
            "subset_lines": SUBSET_LINES,
            "subset_loads": [SUBSET_LOAD],
            "edges": [[kind, name, frm, to] for kind, name, frm, to in EDGES],
            "s_base_kva": S_BASE_KVA,
            "v_base_kv": V_BASE_KV,
            "z_base_ohm": Z_BASE,
            "i_base_a": I_BASE_A,
            "freq_hz": FREQ_HZ,
            "reg1a": {
                "sn_kva": 5000.0, "v1_kv": 4.16, "v2_kv": 4.16,
                "xhl_pct": 0.001, "pct_loadloss": 0.00001,
            },
            "load_s66c": {
                "name": SUBSET_LOAD,
                "bus": LOAD_BUS,
                "node": LOAD_NODE,
                "bus_raw": load_bus_raw,
                "kw": float(dss.Loads.kW()),
                "kvar": float(dss.Loads.kvar()),
                "kv": load_kv,
                "conn": "delta" if dss.Loads.IsDelta() else "wye",
                "model": int(dss.Loads.Model()),
            },
        }
    return out


def parse_moon_output(stdout: str) -> dict:
    mv, mi, mi0, mvuf = {}, {}, {}, {}
    iters = None
    for line in stdout.splitlines():
        f = line.split()
        if not f:
            continue
        if f[0] == "v" and len(f) == 5:
            mv.setdefault(f[1], {})[int(f[2])] = cmath.rect(float(f[3]), math.radians(float(f[4])))
        elif f[0] == "i" and len(f) == 5:
            mi.setdefault(f[1], {})[int(f[2])] = cmath.rect(float(f[3]), math.radians(float(f[4])))
        elif f[0] == "i0" and len(f) == 5:
            mi0[f[1]] = cmath.rect(float(f[3]), math.radians(float(f[4])))
        elif f[0] == "vuf" and len(f) == 3:
            mvuf[f[1]] = float(f[2])
        elif f[0] == "metric" and len(f) == 3 and f[1] == "iterations":
            iters = int(f[2])
    return {"buses": mv, "lines": mi, "i0": mi0, "vuf": mvuf, "iterations": iters}


def run_moon(cmatrix_on: bool) -> dict:
    env = os.environ.copy()
    env["IEEE123_CMATRIX"] = "on" if cmatrix_on else "off"
    p = subprocess.run(["moon", "run", DEMO, "--target", "native"],
                       cwd=ROOT, env=env, capture_output=True, text=True, encoding="utf-8")
    if p.returncode != 0:
        raise RuntimeError("moon run failed:\n" + p.stdout + p.stderr)
    return parse_moon_output(p.stdout)


def compare_same_mode(odss: dict, moon: dict) -> dict:
    worst_v = worst_i = worst_i0 = worst_vuf = 0.0
    where_v = where_i = where_i0 = where_vuf = ""
    for name in SUBSET_BUSES:
        for node, (mag, ang) in odss["buses"][name].items():
            want = cmath.rect(mag, math.radians(ang))
            got = moon["buses"].get(name, {}).get(node)
            if got is None:
                raise RuntimeError(f"moon output missing bus {name} node {node}")
            d = abs(got - want)
            if d > worst_v:
                worst_v, where_v = d, f"{name}.{node}"
    for name in SUBSET_LINES:
        for node, (mag, ang) in odss["lines"][name].items():
            want = cmath.rect(mag, math.radians(ang))
            got = moon["lines"].get(name, {}).get(node)
            if got is None:
                raise RuntimeError(f"moon output missing line {name} node {node}")
            d = abs(got - want)
            if d > worst_i:
                worst_i, where_i = d, f"{name}.{node}"
    for name, (mag, ang) in odss["i0"].items():
        want = cmath.rect(mag, math.radians(ang))
        got = moon["i0"].get(name)
        if got is None:
            raise RuntimeError(f"moon output missing i0 {name}")
        d = abs(got - want)
        if d > worst_i0:
            worst_i0, where_i0 = d, name
    for name, vuf in odss["vuf"].items():
        got = moon["vuf"].get(name)
        if got is None:
            raise RuntimeError(f"moon output missing vuf {name}")
        d = abs(got - vuf)
        if d > worst_vuf:
            worst_vuf, where_vuf = d, name
    return {
        "max_dv_pu": worst_v, "max_dv_at": where_v,
        "max_di_pu": worst_i, "max_di_at": where_i,
        "max_di0_pu": worst_i0, "max_di0_at": where_i0,
        "max_dvuf_pp": worst_vuf, "max_dvuf_at": where_vuf,
        "pass": max(worst_v, worst_i, worst_i0, worst_vuf) <= TOL_PU,
    }


def diff_odss(a: dict, b: dict) -> dict:
    dv = di = dvuf = 0.0
    for name in SUBSET_BUSES:
        for node, (mag, ang) in a["buses"][name].items():
            mb, ab = b["buses"][name][node]
            dv = max(dv, abs(cmath.rect(mag, math.radians(ang)) - cmath.rect(mb, math.radians(ab))))
    for name in SUBSET_LINES:
        for node, (mag, ang) in a["lines"][name].items():
            mb, ab = b["lines"][name][node]
            di = max(di, abs(cmath.rect(mag, math.radians(ang)) - cmath.rect(mb, math.radians(ab))))
    for name, v in a["vuf"].items():
        dvuf = max(dvuf, abs(v - b["vuf"][name]))
    return {"max_dv_pu": dv, "max_di_pu": di, "max_dvuf_pp": dvuf}


def diff_moon(a: dict, b: dict) -> dict:
    dv = di = dvuf = 0.0
    for name, per in a["buses"].items():
        for node, z in per.items():
            dv = max(dv, abs(z - b["buses"][name][node]))
    for name, per in a["lines"].items():
        for node, z in per.items():
            di = max(di, abs(z - b["lines"][name][node]))
    for name, v in a["vuf"].items():
        dvuf = max(dvuf, abs(v - b["vuf"][name]))
    return {"max_dv_pu": dv, "max_di_pu": di, "max_dvuf_pp": dvuf}


def max_vuf_entry(vs: dict) -> dict:
    bus = max(vs, key=lambda k: vs[k])
    return {"bus": bus, "value_pct": vs[bus]}


def moon_json_doc(moon: dict) -> dict:
    return {
        "buses": {
            name: {str(node): [abs(c), math.degrees(cmath.phase(c))]
                   for node, c in sorted(moon["buses"].get(name, {}).items())}
            for name in SUBSET_BUSES
        },
        "lines": {
            name: {str(node): [abs(c), math.degrees(cmath.phase(c))]
                   for node, c in sorted(moon["lines"].get(name, {}).items())}
            for name in SUBSET_LINES
        },
        "i0": {
            name: [abs(c), math.degrees(cmath.phase(c))]
            for name, c in moon["i0"].items()
        },
        "vuf": moon["vuf"],
        "iterations": moon["iterations"],
    }


def main() -> int:
    import platform

    env_info = {
        "opendssdirect": getattr(dss, "__version__", "unknown"),
        "python": sys.version.split()[0],
        "platform": platform.platform(),
    }
    print("opendssdirect %s | Python %s | %s" % (
        env_info["opendssdirect"], env_info["python"], env_info["platform"]))
    try:
        out_on = solve_mode(True, with_models=True)
        OUTDIR.mkdir(parents=True, exist_ok=True)
        OPEN_DSS_JSON.write_text(json.dumps(out_on, indent=1), encoding="utf-8")
        print("wrote " + str(OPEN_DSS_JSON))
        if "--dump-only" in sys.argv:
            return 0
        out_off = solve_mode(False)
        moon_on = run_moon(True)
        moon_off = run_moon(False)
    except RuntimeError as exc:
        print(str(exc), file=sys.stderr)
        return 1

    MOONBIT_JSON.write_text(json.dumps(moon_json_doc(moon_on), indent=1), encoding="utf-8")
    print("wrote " + str(MOONBIT_JSON))

    on_cmp = compare_same_mode(out_on, moon_on)
    off_cmp = compare_same_mode(out_off, moon_off)
    legacy_cmp = compare_same_mode(out_on, moon_off)
    open_effect = diff_odss(out_on, out_off)
    moon_effect = diff_moon(moon_on, moon_off)

    for label, cmp in [
        ("cmatrix ON  (OpenDSS vs MoonBit)", on_cmp),
        ("cmatrix OFF (OpenDSS vs MoonBit)", off_cmp),
        ("legacy before 0.6.5 (OpenDSS ON vs MoonBit OFF)", legacy_cmp),
    ]:
        print(f"[{label}]")
        print(f"  max |dV|   = {cmp['max_dv_pu']:.3e} pu  at {cmp['max_dv_at']}")
        print(f"  max |dI|   = {cmp['max_di_pu']:.3e} pu  at {cmp['max_di_at']}")
        print(f"  max |dI0|  = {cmp['max_di0_pu']:.3e} pu  at {cmp['max_di0_at']}")
        print(f"  max |dVUF| = {cmp['max_dvuf_pp']:.3e} pp  at {cmp['max_dvuf_at']}")
    print("OpenDSS cmatrix ON vs OFF: max |dV| = %.3e pu, max |dI| = %.3e pu, max |dVUF| = %.3e pp" % (
        open_effect["max_dv_pu"], open_effect["max_di_pu"], open_effect["max_dvuf_pp"]))
    print("MoonBit cmatrix ON vs OFF: max |dV| = %.3e pu, max |dI| = %.3e pu, max |dVUF| = %.3e pp" % (
        moon_effect["max_dv_pu"], moon_effect["max_di_pu"], moon_effect["max_dvuf_pp"]))

    max_vuf_bus = max(out_on["vuf"], key=lambda k: out_on["vuf"][k])
    print(f"subset buses={','.join(SUBSET_BUSES)} lines={','.join(SUBSET_LINES)} load={SUBSET_LOAD}")
    print(f"OpenDSS max VUF = {out_on['vuf'][max_vuf_bus]:.6f} % at {max_vuf_bus} (MoonBit {moon_on['vuf'][max_vuf_bus]:.6f} %)")
    print("VUF per bus (OpenDSS / MoonBit / diff pp):")
    for name in SUBSET_BUSES:
        print("  VUF %-5s OpenDSS %.6f %% | MoonBit %.6f %% | diff %.3e" % (
            name, out_on["vuf"][name], moon_on["vuf"][name],
            abs(moon_on["vuf"][name] - out_on["vuf"][name])))
    print("I0 per line (OpenDSS / MoonBit, magnitude@angle pu):")
    for name in SUBSET_LINES:
        if name in out_on["i0"]:
            print("  I0 %-5s OpenDSS %.6f@%.3f pu | MoonBit %.6f@%.3f pu | diff %.3e pu" % (
                name, out_on["i0"][name][0], out_on["i0"][name][1],
                abs(moon_on["i0"][name]), math.degrees(cmath.phase(moon_on["i0"][name])),
                abs(moon_on["i0"][name] - cmath.rect(out_on["i0"][name][0], math.radians(out_on["i0"][name][1])))))

    evidence = {
        "environment": env_info,
        "script": "scripts/check_ieee123_imbalance.py",
        "tolerance_pu": TOL_PU,
        "base": {
            "s_base_kva": S_BASE_KVA, "v_base_kv": V_BASE_KV, "z_base_ohm": Z_BASE,
            "i_base_a": I_BASE_A, "freq_hz": FREQ_HZ,
        },
        "subset": {
            "buses": SUBSET_BUSES,
            "lines": SUBSET_LINES,
            "load": SUBSET_LOAD,
        },
        "modes": {
            "on": {
                "comparison": on_cmp,
                "opendss_max_vuf": max_vuf_entry(out_on["vuf"]),
                "moonbit_max_vuf": max_vuf_entry(moon_on["vuf"]),
                "moonbit_iterations": moon_on["iterations"],
            },
            "off": {
                "comparison": off_cmp,
                "opendss_max_vuf": max_vuf_entry(out_off["vuf"]),
                "moonbit_max_vuf": max_vuf_entry(moon_off["vuf"]),
                "moonbit_iterations": moon_off["iterations"],
            },
        },
        "legacy_before_0_6_5": {
            "description": "OpenDSS cmatrix ON vs MoonBit case_ieee123_imbalance_no_charging()",
            "comparison": legacy_cmp,
        },
        "charging_on_vs_off": {"opendss": open_effect, "moonbit": moon_effect},
    }
    SOLVER_OUTDIR.mkdir(parents=True, exist_ok=True)
    SOLVER_JSON.write_text(json.dumps(evidence, indent=1), encoding="utf-8")
    print("wrote " + str(SOLVER_JSON))

    if not (on_cmp["pass"] and off_cmp["pass"]):
        print("IEEE 123 imbalance subset comparison: FAIL (tol %g; cmatrix on/off)" % TOL_PU)
        return 1
    print("IEEE 123 imbalance subset comparison: PASS (tol %g pu; official-node subset with single-phase load S66c, not the full model; cmatrix on/off both pass)" % TOL_PU)
    print("note: reference solved by OpenDSS; same official nodes/lines/load, everything else disabled on both sides")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
