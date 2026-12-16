#!/usr/bin/env python3
"""Read-only IEEE 123 audit: OpenDSS line matrices (R/X/C) vs dist/, and the
0.5% VUF gap attribution probes.

This script ONLY reads the repository (`cases/ieee123/`, `dist/`) and writes
the JSON evidence under `docs/evidence/2026-12-17-ieee123-cmatrix/`. It does
not modify the kernel, tolerances, official DSS files or KNOWN-DIFFERENCE.

Two parts:

1. Export, for all 126 official lines, the OpenDSS `Lines.RMatrix()`,
   `XMatrix()`, `CMatrix()` (per unit length) together with bus/phases/length
   and the p.u. impedance matrix (total = matrix x length / Z_base), and the
   E1 voltage solutions (full model baseline + the three official-node subsets).

2. Compare the equivalent 3x3 matrices parsed from the three generated
   `dist/ieee123_*.mbt` cases against the OpenDSS matrices, entry by entry
   (aa, bb, cc, ab, ac, bc), and rank the worst lines. Also record the
   `sw1` before-fix reconstruction (the generator used `r1=1e-3 ohm` as the
   total resistance although OpenDSS `sw1` is `0.001 ohm/unit * length=0.001`).

3. Run OpenDSS-internal perturbation probes around `controlmode=off` baseline
   for the four gap-attribution buckets:
     - line parameter conversion (matrix comparison + sw1 perturbation + CMatrix)
     - load model (all Model=1 vs baseline vs all Model=2; subset models 2/5)
     - transformer/regulator taps (one tap step, +0.625%)
     - other (only the 9 subset loads enabled, with/without capacitors,
       line charging off, ideal vsource)

Every probe is an OpenDSS sensitivity estimate, not a full-model MoonBit
comparison (M1b is not implemented).
"""

from __future__ import annotations

import atexit
import cmath
import json
import math
import pathlib
import platform
import re
import shutil
import sys
import tempfile

import opendssdirect as dss

ROOT = pathlib.Path(__file__).resolve().parents[1]
MASTER = ROOT / "cases" / "ieee123" / "IEEE123Master.dss"
OUTDIR = ROOT / "docs" / "evidence" / "2026-12-17-ieee123-cmatrix"
DIST = ROOT / "dist"

S_BASE_KVA = 5000.0
V_BASE_KV = 4.16
Z_BASE = V_BASE_KV * V_BASE_KV / (S_BASE_KVA / 1000.0)

SUBSET_BUSES = [
    "150", "150r", "149", "1", "7", "8", "13", "18", "135", "35", "40", "42",
    "44", "47", "49", "50", "51", "152", "52", "53", "54", "57", "60", "62",
    "63",
]
SMALL_BUSES = ["150", "150r", "149", "1"]
IMB_BUSES = [
    "150", "150r", "149", "1", "7", "8", "13", "152", "52", "53", "54", "57",
    "60", "62", "63", "64", "65", "66",
]
MULTI_LINES = [
    "sw1", "l115", "l3", "l7", "l10", "l13", "sw3", "l114", "l36", "l41",
    "l43", "l45", "l48", "l49", "l50", "sw2", "l116", "l52", "l53", "l55",
    "l58", "l61", "l62",
]
IMB_LINES = [
    "sw1", "l115", "l3", "l7", "l10", "sw2", "l116", "l52", "l53", "l55",
    "l58", "l61", "l62", "l63", "l64", "l65",
]
MULTI_LOADS = ["s1a", "s7a", "s42a", "s49a", "s51a", "s52a", "s53a", "s60a", "s63a"]
SMALL_KEEP = {
    "transformer.reg1a", "vsource.source", "line.sw1", "line.l115", "load.s1a",
}
IMB_KEEP = {
    "transformer.reg1a", "vsource.source", "load.s66c",
} | {"line." + n for n in IMB_LINES}
MULTI_KEEP = {
    "transformer.reg1a", "vsource.source",
} | {"line." + n for n in MULTI_LINES} | {"load." + n for n in MULTI_LOADS}
PAIRS = [("aa", 0, 0), ("bb", 1, 1), ("cc", 2, 2), ("ab", 0, 1), ("ac", 0, 2), ("bc", 1, 2)]


def environment() -> dict:
    return {
        "opendssdirect": getattr(dss, "__version__", "unknown"),
        "python": sys.version.split()[0],
        "platform": platform.platform(),
        "interpreter": sys.executable,
    }


def stage_model_dir() -> pathlib.Path:
    """Copy cases/ieee123 to a temp dir with the case-insensitive redirect alias.

    Same staging as the other check scripts: `IEEE123Master.dss` redirects
    `IEEELinecodes.DSS` while the file is `IEEELineCodes.DSS`; official files
    are not touched.
    """
    work = pathlib.Path(tempfile.mkdtemp(prefix="ieee123-audit-"))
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


MASTER_WORK = stage_model_dir() / "IEEE123Master.dss"


def run(cmd: str) -> None:
    try:
        dss.Text.Command(cmd)
    except Exception as exc:  # noqa: BLE001
        print("OpenDSS command failed: " + cmd, file=sys.stderr)
        print("  -> " + str(exc), file=sys.stderr)
        raise SystemExit(1)


def compile_clean() -> None:
    run("clear")
    run("compile " + str(MASTER_WORK))
    run("set controlmode=off")
    run("solve")
    if not dss.Solution.Converged():
        raise RuntimeError("full model did not converge")


def disable_outside(keep: set) -> None:
    for el in list(dss.Circuit.AllElementNames()):
        low = el.lower()
        if low in keep:
            continue
        if low.startswith(("line.", "load.", "transformer.", "capacitor.", "regcontrol.")):
            run("disable " + el)
    run("solve")
    if not dss.Solution.Converged():
        raise RuntimeError("subset model did not converge")


def bus_volts(buses: list) -> dict:
    out = {}
    for b in buses:
        dss.Circuit.SetActiveBus(b)
        nodes = [int(n) for n in dss.Bus.Nodes()]
        vm = dss.Bus.puVmagAngle()
        out[b.lower()] = {
            node: cmath.rect(vm[2 * i], math.radians(vm[2 * i + 1]))
            for i, node in enumerate(nodes)
        }
    return out


def volts_to_json(v: dict) -> dict:
    out = {}
    for bus, per in v.items():
        out[bus] = {
            str(node): [
                round(abs(z), 12),
                round(math.degrees(cmath.phase(z)), 12),
            ]
            for node, z in sorted(per.items())
        }
    return out


def vuf_of(per: dict):
    if not all(k in per for k in (1, 2, 3)):
        return None
    va, vb, vc = per[1], per[2], per[3]
    a = cmath.rect(1.0, math.radians(120.0))
    v1 = (va + a * vb + a * a * vc) / 3.0
    v2 = (va + a * a * vb + a * vc) / 3.0
    return abs(v2) / abs(v1) * 100.0 if abs(v1) > 1e-12 else 0.0


def vufs(volts: dict, buses: list) -> dict:
    out = {}
    for b in buses:
        bl = b.lower()
        v = vuf_of(volts.get(bl, {}))
        if v is not None:
            out[bl] = v
    return out


def max_vuf(vs: dict) -> dict:
    bus, val = max(vs.items(), key=lambda kv: kv[1])
    return {"value": val, "bus": bus}


def all_bus_names() -> list:
    return sorted(b.lower() for b in dss.Circuit.AllBusNames())


def diff_volts(v1: dict, v2: dict, buses: list) -> dict:
    wc = wm = wa = 0.0
    wc_at = wm_at = wa_at = ""
    for b in buses:
        bl = b.lower()
        for n in sorted(set(v1.get(bl, {})) | set(v2.get(bl, {}))):
            x = v1.get(bl, {}).get(n)
            y = v2.get(bl, {}).get(n)
            if x is None or y is None:
                continue
            dc = abs(x - y)
            dm = abs(abs(x) - abs(y))
            da = abs(math.degrees(cmath.phase(x)) - math.degrees(cmath.phase(y))) % 360.0
            if da > 180.0:
                da = 360.0 - da
            if dc > wc:
                wc, wc_at = dc, "%s.%d" % (b, n)
            if dm > wm:
                wm, wm_at = dm, "%s.%d" % (b, n)
            if da > wa:
                wa, wa_at = da, "%s.%d" % (b, n)
    return {
        "max_complex_pu": wc,
        "max_complex_at": wc_at,
        "max_mag_pu": wm,
        "max_mag_at": wm_at,
        "max_angle_deg": wa,
        "max_angle_at": wa_at,
    }


def taps() -> dict:
    out = {}
    for tn in sorted(dss.Transformers.AllNames(), key=str.lower):
        dss.Transformers.Name(tn)
        out[tn.lower()] = float(dss.Transformers.Tap())
    return out


def load_models() -> dict:
    counts = {}
    for ln in dss.Loads.AllNames():
        dss.Loads.Name(ln)
        key = str(int(dss.Loads.Model()))
        counts[key] = counts.get(key, 0) + 1
    return dict(sorted(counts.items()))


def vsource_params() -> dict:
    out = {}
    for key in ("r1", "x1", "r0", "x0"):
        value = None
        try:
            dss.Text.Command("? vsource.source." + key)
            text = dss.Text.Result()
            if text is not None and str(text).strip() != "":
                value = float(text)
        except Exception:  # noqa: BLE001
            value = None
        out[key] = value
    if all(out[k] is None for k in out):
        # fallback: parse the official master header (New object=circuit.ieee123 ... line)
        txt = MASTER.read_text(encoding="utf-8", errors="replace")
        m = re.search(r"New\s+object=circuit\.\w+[^\n]*", txt, re.I)
        if m:
            for key in out:
                mm = re.search(key + r"\s*=\s*([0-9.eE+-]+)", m.group(0), re.I)
                if mm:
                    out[key] = float(mm.group(1))
    return out


def linecode_phases() -> dict:
    codes = {}
    path = MASTER.parent / "IEEELineCodes.DSS"
    if path.exists():
        for line in path.read_text(encoding="utf-8").splitlines():
            m = re.search(r"new\s+linecode\.(\S+)\s+.*?nphases=(\d+)", line, re.I)
            if m:
                codes[m.group(1).lower()] = int(m.group(2))
    if not codes:
        for lcn in dss.LineCodes.AllNames():
            dss.LineCodes.Name(lcn)
            try:
                codes[lcn.lower()] = int(dss.LineCodes.Nphases())
            except Exception:  # noqa: BLE001
                pass
    return codes


def zero_linecode_cmat(codes: dict) -> None:
    for cn, nph in sorted(codes.items()):
        if nph == 3:
            mat = "[0 | 0 0 | 0 0 0]"
        elif nph == 2:
            mat = "[0 | 0 0]"
        else:
            mat = "[0]"
        run("edit linecode.%s cmatrix=%s" % (cn, mat))


def collect_lines() -> dict:
    lines = {}
    for el in sorted(dss.Circuit.AllElementNames(), key=str.lower):
        low = el.lower()
        if not low.startswith("line."):
            continue
        name = low.split(".", 1)[1]
        dss.Circuit.SetActiveElement(el)
        dss.Lines.Name(name)
        r = list(dss.Lines.RMatrix())
        x = list(dss.Lines.XMatrix())
        c = list(dss.Lines.CMatrix())
        n = int(round(math.sqrt(len(r))))
        length = float(dss.Lines.Length())
        try:
            busnames = [str(b) for b in dss.CktElement.BusNames()]
        except Exception:  # noqa: BLE001
            busnames = []
        try:
            nphases = int(dss.CktElement.NumPhases())
        except Exception:  # noqa: BLE001
            nphases = n
        try:
            units_code = int(dss.Lines.Units())
        except Exception:  # noqa: BLE001
            units_code = None
        try:
            linecode = str(dss.Lines.LineCode())
        except Exception:  # noqa: BLE001
            linecode = ""
        if not linecode or linecode.strip() == "":
            linecode = None

        def mat(v):
            return [[float(v[i * n + j]) for j in range(n)] for i in range(n)]

        rmat = mat(r)
        xmat = mat(x)
        cmat = mat(c)
        rtot = [[v * length for v in row] for row in rmat]
        xtot = [[v * length for v in row] for row in xmat]
        ctot = [[v * length for v in row] for row in cmat]
        rpu = [[v / Z_BASE for v in row] for row in rtot]
        xpu = [[v / Z_BASE for v in row] for row in xtot]
        lines[name] = {
            "buses": busnames,
            "nphases": nphases,
            "length": length,
            "units_code": units_code,
            "linecode": linecode,
            "rmat_ohm_per_len": rmat,
            "xmat_ohm_per_len": xmat,
            "cmat_nf_per_len": cmat,
            "rmat_total_ohm": rtot,
            "xmat_total_ohm": xtot,
            "cmat_total_nf": ctot,
            "r_pu": rpu,
            "x_pu": xpu,
        }
    return lines


def parse_dist(path: pathlib.Path) -> dict:
    txt = path.read_text(encoding="utf-8")
    vars_ = {}
    for m in re.finditer(r"let\s+(zsw_\w+)\s*=\s*@model\.cx\(([^,]+),\s*([^)]+)\)", txt):
        vars_[m.group(1)] = (float(m.group(2)), float(m.group(3)))
    res = {}
    i = 0
    pat = re.compile(r"let\s+z_(\w+)\s*=\s*z3_symmetric\(")
    while True:
        m = pat.search(txt, i)
        if not m:
            break
        name = m.group(1).lower()
        j = m.end()
        depth = 1
        while j < len(txt) and depth > 0:
            if txt[j] == "(":
                depth += 1
            elif txt[j] == ")":
                depth -= 1
            j += 1
        inner = txt[m.end():j - 1]
        args = re.findall(r"@model\.cx\(([^,]+),\s*([^)]+)\)", inner)
        if len(args) == 6:
            vals = [(float(a), float(b)) for a, b in args]
        else:
            toks = [t.strip() for t in inner.split(",") if t.strip()]
            vals = [vars_[t] for t in toks]
        aa, bb, cc, ab, ac, bc = vals
        r = [
            [aa[0], ab[0], ac[0]],
            [ab[0], bb[0], bc[0]],
            [ac[0], bc[0], cc[0]],
        ]
        x = [
            [aa[1], ab[1], ac[1]],
            [ab[1], bb[1], bc[1]],
            [ac[1], bc[1], cc[1]],
        ]
        res[name] = (r, x)
        i = j
    return res


def max_vuf_field(volts: dict, buses: list) -> dict:
    vs = vufs(volts, buses)
    out = max_vuf(vs) if vs else {"value": None, "bus": None}
    return out


def main() -> int:
    OUTDIR.mkdir(parents=True, exist_ok=True)
    print("environment:", json.dumps(environment(), ensure_ascii=False))

    # ---------- full model baseline ----------
    compile_clean()
    full_buses = all_bus_names()
    full_base = bus_volts(full_buses)
    full_vuf_all = vufs(full_base, full_buses)
    full_vuf_common = vufs(full_base, SUBSET_BUSES)
    base_taps = taps()
    base_models = load_models()
    base_vsource = vsource_params()
    print("full baseline buses=%d maxVUF all=%.6f@%s common=%.6f@%s" % (
        len(full_buses), full_vuf_all and max_vuf(full_vuf_all)["value"],
        max_vuf(full_vuf_all)["bus"],
        max_vuf(full_vuf_common)["value"], max_vuf(full_vuf_common)["bus"]))

    # ---------- all lines R/X/C matrices ----------
    lines = collect_lines()
    print("collected lines=%d" % len(lines))
    lines_doc = {
        "meta": {
            "environment": environment(),
            "source": "OpenDSS Lines.RMatrix()/XMatrix()/CMatrix() on cases/ieee123/IEEE123Master.dss (full model, controlmode=off)",
            "note": "R/X are ohm per unit length; C is nF per unit length; total = matrix x Length. r_pu/x_pu = total / Z_base.",
            "s_base_kva": S_BASE_KVA,
            "v_base_kv": V_BASE_KV,
            "z_base_ohm": Z_BASE,
            "n_lines": len(lines),
        },
        "lines": lines,
    }
    (OUTDIR / "lines_cmatrix.json").write_text(
        json.dumps(lines_doc, indent=1, ensure_ascii=False), encoding="utf-8")

    # ---------- E1 voltage solutions: full model + three official-node subsets ----------
    e1 = {
        "meta": {
            "environment": environment(),
            "source": "OpenDSS on cases/ieee123/IEEE123Master.dss, controlmode=off",
            "note": "buses per node are [magnitude_pu, angle_deg]; vuf_pct only for buses with nodes 1,2,3",
            "z_base_ohm": Z_BASE,
        },
        "full_model": {
            "buses": volts_to_json(full_base),
            "vuf_pct": {k: round(v, 12) for k, v in sorted(full_vuf_all.items())},
        },
        "e1_subsets": {},
    }
    # small subset {150, 150r, 149, 1}
    compile_clean()
    disable_outside(SMALL_KEEP)
    v_small = bus_volts(SMALL_BUSES)
    e1["e1_subsets"]["small"] = {
        "description": "official-node subset {150, 150r, 149, 1}: reg1a, sw1, l115, S1a",
        "buses": volts_to_json(v_small),
        "vuf_pct": {k: round(v, 12) for k, v in sorted(vufs(v_small, SMALL_BUSES).items())},
    }
    # imbalance subset (S66c)
    compile_clean()
    disable_outside(IMB_KEEP)
    v_imb = bus_volts(IMB_BUSES)
    e1["e1_subsets"]["imbalance"] = {
        "description": "official-node imbalance subset (S66c, 18 buses / 17 branches)",
        "buses": volts_to_json(v_imb),
        "vuf_pct": {k: round(v, 12) for k, v in sorted(vufs(v_imb, IMB_BUSES).items())},
    }
    # multi-load subset (9 phase-1 loads)
    compile_clean()
    disable_outside(MULTI_KEEP)
    v_sub = bus_volts(SUBSET_BUSES)
    sub_v = v_sub
    sub_vuf = vufs(v_sub, SUBSET_BUSES)
    e1["e1_subsets"]["imbalance_multi"] = {
        "description": "official-node multi-load subset (9 phase-1 loads, 25 buses / 24 branches)",
        "buses": volts_to_json(v_sub),
        "vuf_pct": {k: round(v, 12) for k, v in sorted(sub_vuf.items())},
    }
    (OUTDIR / "e1_baseline_voltages.json").write_text(
        json.dumps(e1, indent=1, ensure_ascii=False), encoding="utf-8")

    # ---------- dist matrix comparison ----------
    entries = []
    case_files = [
        "ieee123_subset.mbt", "ieee123_imbalance.mbt", "ieee123_imbalance_multi.mbt",
    ]
    for fname in case_files:
        parsed = parse_dist(DIST / fname)
        case_name = fname[:-4]
        for name, (r, x) in parsed.items():
            off = lines.get(name)
            if not off or off["nphases"] != 3 or len(off["r_pu"]) != 3:
                continue
            for pair, ii, jj in PAIRS:
                dr = r[ii][jj] - off["r_pu"][ii][jj]
                dx = x[ii][jj] - off["x_pu"][ii][jj]
                entries.append({
                    "case": case_name,
                    "line": name,
                    "pair": pair,
                    "dR_pu": dr,
                    "dX_pu": dx,
                    "dR_ohm": dr * Z_BASE,
                    "dX_ohm": dx * Z_BASE,
                    "max_abs_pu": max(abs(dr), abs(dx)),
                })

    def rank_lines(entries_in: list) -> dict:
        by_line = {}
        for e in entries_in:
            cur = by_line.get(e["line"])
            if cur is None or e["max_abs_pu"] > cur["max_abs_pu"]:
                by_line[e["line"]] = dict(e)
        # aggregate per line max |dR| and max |dX| as well
        agg = {}
        for e in entries_in:
            cur = agg.setdefault(e["line"], {
                "line": e["line"],
                "cases": set(),
                "max_abs_dR_pu": 0.0,
                "max_abs_dX_pu": 0.0,
                "max_abs_pu": 0.0,
                "pair": "",
                "case": "",
                "dR_pu": 0.0,
                "dX_pu": 0.0,
                "dR_ohm": 0.0,
                "dX_ohm": 0.0,
            })
            cur["cases"].add(e["case"])
            if abs(e["dR_pu"]) > cur["max_abs_dR_pu"]:
                cur["max_abs_dR_pu"] = abs(e["dR_pu"])
            if abs(e["dX_pu"]) > cur["max_abs_dX_pu"]:
                cur["max_abs_dX_pu"] = abs(e["dX_pu"])
            if e["max_abs_pu"] > cur["max_abs_pu"]:
                cur["max_abs_pu"] = e["max_abs_pu"]
                cur["pair"] = e["pair"]
                cur["case"] = e["case"]
                cur["dR_pu"] = e["dR_pu"]
                cur["dX_pu"] = e["dX_pu"]
                cur["dR_ohm"] = e["dR_ohm"]
                cur["dX_ohm"] = e["dX_ohm"]
        rows = []
        for v in agg.values():
            v["cases"] = sorted(v["cases"])
            rows.append(v)
        rows.sort(key=lambda v: -v["max_abs_pu"])
        return {
            "n_lines": len(rows),
            "n_entries": len(entries_in),
            "max_abs_pu": rows[0]["max_abs_pu"] if rows else 0.0,
            "top10": rows[:10],
        }

    after = rank_lines(entries)
    # reconstruct the pre-fix ranking: the old generator put 1e-3 ohm / Z_base
    # on the subset sw1 diagonal (1000x too large); the other two cases were
    # already generated from RMatrix x Length.
    old_sw1_pu = 1.0e-3 / Z_BASE
    before_entries = []
    for e in entries:
        e2 = dict(e)
        if e2["case"] == "ieee123_subset" and e2["line"] == "sw1" and e2["pair"] in ("aa", "bb", "cc"):
            off = lines["sw1"]["r_pu"]
            ii = {"aa": 0, "bb": 1, "cc": 2}[e2["pair"]]
            e2["dR_pu"] = old_sw1_pu - off[ii][ii]
            e2["dX_pu"] = 0.0 - lines["sw1"]["x_pu"][ii][ii]
            e2["dR_ohm"] = e2["dR_pu"] * Z_BASE
            e2["dX_ohm"] = e2["dX_pu"] * Z_BASE
            e2["max_abs_pu"] = max(abs(e2["dR_pu"]), abs(e2["dX_pu"]))
        before_entries.append(e2)
    before = rank_lines(before_entries)
    print("matrix compare after: max_abs_pu=%.3e entries=%d" % (
        after["max_abs_pu"], after["n_entries"]))
    print("matrix compare before (reconstructed): top=%s %.3e" % (
        before["top10"][0]["line"], before["top10"][0]["max_abs_pu"]))

    # ---------- attribution probes ----------
    attribution = {
        "method": (
            "All numbers below are OpenDSS-to-OpenDSS sensitivity probes around the "
            "controlmode=off full-model baseline (taps default 1.0). They are ESTIMATES "
            "of the contribution to the full-model vs M1a-subset VUF gap; they are not "
            "a full-model MoonBit solution (M1b is not implemented)."
        ),
        "environment": environment(),
        "full_baseline": {
            "converged": True,
            "iterations": int(dss.Solution.Iterations()),
            "buses": len(full_buses),
            "taps": base_taps,
            "load_model_counts": base_models,
            "vsource": base_vsource,
            "max_vuf_all_buses": max_vuf(full_vuf_all),
            "max_vuf_common25": max_vuf(full_vuf_common),
            "vuf_bus51": full_vuf_common.get("51"),
            "source": "OpenDSS full model, controlmode=off",
        },
        "m1a_subset_baseline": {
            "buses": len(SUBSET_BUSES),
            "loads": len(MULTI_LOADS),
            "max_vuf": max_vuf(sub_vuf),
            "vuf_bus51": sub_vuf.get("51"),
            "vuf_at_business_bus_51": sub_vuf.get("51"),
            "max_vuf_openDSS": max_vuf(sub_vuf)["value"],
        },
        "gap_pp": {
            "m1a_subset_to_0_5pct_target": 0.5 - max_vuf(sub_vuf)["value"],
            "full_all_buses_to_m1a_subset": max_vuf(full_vuf_all)["value"] - max_vuf(sub_vuf)["value"],
            "full_common25_to_m1a_subset": max_vuf(full_vuf_common)["value"] - max_vuf(sub_vuf)["value"],
        },
    }

    # 1) line parameter: sw1 perturbation + matrix compare + charging
    compile_clean()
    disable_outside(SMALL_KEEP)
    small_ok = bus_volts(SMALL_BUSES)
    small_ok_vuf = vufs(small_ok, SMALL_BUSES)
    run("edit line.sw1 length=1.0")
    run("solve")
    small_bug = bus_volts(SMALL_BUSES)
    small_bug_vuf = vufs(small_bug, SMALL_BUSES)

    compile_clean()
    # full-model charging off (common 25 and all buses)
    codes = linecode_phases()
    zero_linecode_cmat(codes)
    run("solve")
    full_noc = bus_volts(full_buses)
    full_noc_vuf_all = vufs(full_noc, full_buses)
    full_noc_vuf_common = vufs(full_noc, SUBSET_BUSES)

    # multi subset charging off
    compile_clean()
    disable_outside(MULTI_KEEP)
    sub_noc = bus_volts(SUBSET_BUSES)
    zero_linecode_cmat(codes)
    run("solve")
    sub_noc_v = bus_volts(SUBSET_BUSES)
    sub_noc_vuf = vufs(sub_noc_v, SUBSET_BUSES)

    attribution["line_parameter"] = {
        "matrix_compare": {
            "n_lines_in_dist": after["n_lines"],
            "n_entries_compared": after["n_entries"],
            "after_fix": after,
            "before_fix_reconstructed": before,
            "old_sw1_generator": {
                "old_formula": "hardcoded r1=1e-3 ohm treated as total self impedance (sequence->phase Zs=1e-3, Zm=0)",
                "opendss_sw1_rmatrix_diag_ohm_per_unit": lines["sw1"]["rmat_ohm_per_len"][0][0],
                "opendss_sw1_length": lines["sw1"]["length"],
                "opendss_sw1_total_ohm": lines["sw1"]["rmat_total_ohm"][0][0],
                "z_base_ohm": Z_BASE,
                "correct_pu": 1.0e-6 / Z_BASE,
                "old_pu": old_sw1_pu,
                "factor": old_sw1_pu / (1.0e-6 / Z_BASE),
            },
            "charging": {
                "full_cmatrix_off_vs_on_common25": diff_volts(full_base, full_noc, SUBSET_BUSES),
                "full_cmatrix_off_vs_on_all_buses": diff_volts(full_base, full_noc, full_buses),
                "full_cmatrix_off_max_vuf_all": max_vuf(full_noc_vuf_all),
                "full_cmatrix_off_max_vuf_common25": max_vuf(full_noc_vuf_common),
                "subset_cmatrix_off_vs_on": diff_volts(sub_v, sub_noc_v, SUBSET_BUSES),
                "subset_cmatrix_off_max_vuf": max_vuf(sub_noc_vuf),
                "subset_cmatrix_on_max_vuf": max_vuf(sub_vuf),
                "note": "dist/ has no 3x3 shunt C matrix at all (charging not modelled); CMatrix in lines_cmatrix.json is the exported official data",
            },
        },
        "sw1_bug_perturbation": {
            "description": "OpenDSS small subset with line.sw1 length=1.0 (matches the old buggy 1e-3 ohm total) vs correct length=0.001",
            "delta_voltage_small_subset": diff_volts(small_ok, small_bug, SMALL_BUSES),
            "vuf_percent_correct": {k: round(v, 12) for k, v in sorted(small_ok_vuf.items())},
            "vuf_percent_buggy": {k: round(v, 12) for k, v in sorted(small_bug_vuf.items())},
            "max_vuf_correct": max_vuf(small_ok_vuf),
            "max_vuf_buggy": max_vuf(small_bug_vuf),
        },
    }

    # 2) load model sensitivity
    compile_clean()
    load_names = [ln.lower() for ln in dss.Loads.AllNames()]
    full_model1 = None
    full_model2 = None
    for target in (1, 2):
        compile_clean()
        for ln in load_names:
            run("edit load.%s model=%d" % (ln, target))
        run("solve")
        v = bus_volts(full_buses)
        vs_all = vufs(v, full_buses)
        vs_common = vufs(v, SUBSET_BUSES)
        rec = {
            "all_loads_model": target,
            "diff_vs_baseline_all_buses": diff_volts(full_base, v, full_buses),
            "diff_vs_baseline_common25": diff_volts(full_base, v, SUBSET_BUSES),
            "max_vuf_all_buses": max_vuf(vs_all),
            "max_vuf_common25": max_vuf(vs_common),
            "vuf_bus51": vs_common.get("51"),
        }
        if target == 1:
            full_model1 = v
        else:
            full_model2 = v
        attribution.setdefault("load_model", {})["full_all_model%d" % target] = rec

    # subset 9 loads model=2 and model=5
    for target in (2, 5):
        compile_clean()
        disable_outside(MULTI_KEEP)
        for ln in MULTI_LOADS:
            run("edit load.%s model=%d" % (ln, target))
        run("solve")
        v = bus_volts(SUBSET_BUSES)
        vs = vufs(v, SUBSET_BUSES)
        attribution.setdefault("load_model", {})["subset_9loads_model%d" % target] = {
            "all_loads_model": target,
            "diff_vs_subset_baseline": diff_volts(v_sub, v, SUBSET_BUSES),
            "max_vuf": max_vuf(vs),
            "vuf_bus51": vs.get("51"),
        }
    if full_model1 is not None and full_model2 is not None:
        attribution["load_model"]["model1_vs_model2_all_buses"] = diff_volts(
            full_model1, full_model2, full_buses)
        attribution["load_model"]["model1_vs_model2_common25"] = diff_volts(
            full_model1, full_model2, SUBSET_BUSES)
    attribution["load_model"]["baseline_counts"] = base_models
    attribution["load_model"]["note"] = (
        "baseline keeps the official mix (Model=1 59 / Model=2 17 / Model=5 15); "
        "model=1 is constant power, model=2 constant impedance, both are OpenDSS sensitivity runs"
    )

    # 3) transformer / regulator tap sensitivity
    compile_clean()
    for tn in sorted(dss.Transformers.AllNames(), key=str.lower):
        dss.Transformers.Name(tn)
        dss.Transformers.Tap(1.00625)
    run("solve")
    v_tap_full = bus_volts(full_buses)
    attribution["tap"] = {
        "baseline_taps": base_taps,
        "full_all_transformers_tap_1_00625": {
            "diff_vs_baseline_all_buses": diff_volts(full_base, v_tap_full, full_buses),
            "diff_vs_baseline_common25": diff_volts(full_base, v_tap_full, SUBSET_BUSES),
            "max_vuf_all_buses": max_vuf(vufs(v_tap_full, full_buses)),
            "max_vuf_common25": max_vuf(vufs(v_tap_full, SUBSET_BUSES)),
        },
    }
    compile_clean()
    disable_outside(MULTI_KEEP)
    dss.Transformers.Name("reg1a")
    dss.Transformers.Tap(1.00625)
    run("solve")
    v_tap_sub = bus_volts(SUBSET_BUSES)
    vs_tap_sub = vufs(v_tap_sub, SUBSET_BUSES)
    attribution["tap"]["subset_reg1a_tap_1_00625"] = {
        "diff_vs_subset_baseline": diff_volts(v_sub, v_tap_sub, SUBSET_BUSES),
        "max_vuf": max_vuf(vs_tap_sub),
        "vuf_bus51": vs_tap_sub.get("51"),
    }
    attribution["tap"]["note"] = (
        "both the E1 subset and the full baseline run controlmode=off with all taps at 1.0; "
        "the one-step (0.00625) perturbation bounds the tap sensitivity"
    )

    # 4) other: only 9 loads in full topology (with / without capacitors), ideal source
    compile_clean()
    multi_lower = set(MULTI_LOADS)
    for ln in load_names:
        if ln not in multi_lower:
            run("disable load." + ln)
    run("solve")
    v_only9 = bus_volts(full_buses)
    vs_only9_all = vufs(v_only9, full_buses)
    vs_only9_common = vufs(v_only9, SUBSET_BUSES)

    # no capacitors
    for el in list(dss.Circuit.AllElementNames()):
        if el.lower().startswith("capacitor."):
            run("disable " + el)
    run("solve")
    v_only9nc = bus_volts(full_buses)
    vs_only9nc_all = vufs(v_only9nc, full_buses)
    vs_only9nc_common = vufs(v_only9nc, SUBSET_BUSES)

    # ideal source on the multi subset
    compile_clean()
    disable_outside(MULTI_KEEP)
    vsrc_base_v = bus_volts(SUBSET_BUSES)
    vsrc_base_vuf = vufs(vsrc_base_v, SUBSET_BUSES)
    run("edit vsource.source r1=1e-12 x1=1e-12 r0=1e-12 x0=1e-12")
    run("solve")
    vsrc_ideal_v = bus_volts(SUBSET_BUSES)
    vsrc_ideal_vuf = vufs(vsrc_ideal_v, SUBSET_BUSES)

    attribution["other"] = {
        "full_topology_only9loads_with_caps": {
            "description": "full 132-bus topology, all loads except the 9 subset loads disabled, 4 capacitors kept",
            "diff_vs_multi_subset": diff_volts(v_only9, v_sub, SUBSET_BUSES),
            "diff_vs_full_baseline_all_buses": diff_volts(full_base, v_only9, full_buses),
            "diff_vs_full_baseline_common25": diff_volts(full_base, v_only9, SUBSET_BUSES),
            "max_vuf_all_buses": max_vuf(vs_only9_all),
            "max_vuf_common25": max_vuf(vs_only9_common),
            "vuf_bus51": vs_only9_common.get("51"),
        },
        "full_topology_only9loads_no_caps": {
            "description": "same as above, all 4 capacitors disabled too",
            "diff_vs_multi_subset": diff_volts(v_only9nc, v_sub, SUBSET_BUSES),
            "diff_vs_only9_with_caps": diff_volts(v_only9, v_only9nc, SUBSET_BUSES),
            "diff_vs_only9_with_caps_all_buses": diff_volts(v_only9, v_only9nc, full_buses),
            "max_vuf_all_buses": max_vuf(vs_only9nc_all),
            "max_vuf_common25": max_vuf(vs_only9nc_common),
            "vuf_bus51": vs_only9nc_common.get("51"),
        },
        "vsource_ideal_on_multi_subset": {
            "baseline_vsource": base_vsource,
            "diff_vs_subset_baseline": diff_volts(vsrc_base_v, vsrc_ideal_v, SUBSET_BUSES),
            "max_vuf_ideal_source": max_vuf(vsrc_ideal_vuf),
            "max_vuf_baseline": max_vuf(vsrc_base_vuf),
        },
        "note": (
            "the 'other' bucket is everything left after line conversion, load model and tap: "
            "the remaining 82 loads and their topology, the 4 capacitors, line charging (C matrix), "
            "source impedance, and buses outside the 25-bus subset (bus 300 carries the full-model max VUF)"
        ),
    }

    (OUTDIR / "attribution.json").write_text(
        json.dumps(attribution, indent=1, ensure_ascii=False), encoding="utf-8")

    # ---------- compact summary for the terminal ----------
    print("\n--- attribution summary ---")
    print("full max VUF all   : %.6f @ %s" % (
        max_vuf(full_vuf_all)["value"], max_vuf(full_vuf_all)["bus"]))
    print("full max VUF common: %.6f @ %s" % (
        max_vuf(full_vuf_common)["value"], max_vuf(full_vuf_common)["bus"]))
    print("subset max VUF     : %.6f @ %s" % (
        max_vuf(sub_vuf)["value"], max_vuf(sub_vuf)["bus"]))
    print("sw1 bug dV         : %.3e @ %s" % (
        attribution["line_parameter"]["sw1_bug_perturbation"]["delta_voltage_small_subset"]["max_complex_pu"],
        attribution["line_parameter"]["sw1_bug_perturbation"]["delta_voltage_small_subset"]["max_complex_at"]))
    print("full model=1 dV    : %.3e @ %s" % (
        attribution["load_model"]["full_all_model1"]["diff_vs_baseline_all_buses"]["max_complex_pu"],
        attribution["load_model"]["full_all_model1"]["diff_vs_baseline_all_buses"]["max_complex_at"]))
    print("full model=2 dV    : %.3e @ %s" % (
        attribution["load_model"]["full_all_model2"]["diff_vs_baseline_all_buses"]["max_complex_pu"],
        attribution["load_model"]["full_all_model2"]["diff_vs_baseline_all_buses"]["max_complex_at"]))
    print("only9 with caps dV : %.3e (common25) maxVUF %.6f @ %s" % (
        attribution["other"]["full_topology_only9loads_with_caps"]["diff_vs_multi_subset"]["max_complex_pu"],
        max_vuf(vs_only9_common)["value"], max_vuf(vs_only9_common)["bus"]))
    print("only9 no caps dV   : %.3e (common25) maxVUF %.6f @ %s" % (
        attribution["other"]["full_topology_only9loads_no_caps"]["diff_vs_multi_subset"]["max_complex_pu"],
        max_vuf(vs_only9nc_common)["value"], max_vuf(vs_only9nc_common)["bus"]))
    print("wrote:", OUTDIR)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
