"""Load the official IEEE 123 full model from cases/ieee123 via OpenDSS.

Reads every element through opendssdirect (no hand-copied constants, official
DSS files are never modified).  The staged copy only adds the case-insensitive
`IEEELinecodes.DSS` alias used by all other IEEE 123 scripts.

Outputs a plain Python dict used by:
  * scripts/gen_ieee123_full.py  (writes dist/ieee123_full.mbt),
  * scripts/check_ieee123_full.py (baseline + trend comparison evidence).

The official model is three-wire (no neutral conductor).  This loader records
all elements and derives nearly all parameters from OpenDSS; components whose
physics is not yet in the kernel are marked explicitly in `partial`.
"""

from __future__ import annotations

import atexit
import cmath
import json
import math
import pathlib
import shutil
import tempfile

import opendssdirect as dss

ROOT = pathlib.Path(__file__).resolve().parents[1]
MASTER = ROOT / "cases" / "ieee123" / "IEEE123Master.dss"
OUTDIR = ROOT / "docs" / "evidence" / "2026-12-19-xfm1-regcontrol"

S_BASE_KVA = 5000.0
V_BASE_KV = 4.16
Z_BASE_OHM = V_BASE_KV * V_BASE_KV / (S_BASE_KVA / 1000.0)
FREQ_HZ = 60.0
OMEGA = 2.0 * math.pi * FREQ_HZ
I_BASE_A = S_BASE_KVA / (math.sqrt(3.0) * V_BASE_KV)


def _run(cmd: str) -> None:
    try:
        dss.Text.Command(cmd)
    except Exception as exc:  # noqa: BLE001
        raise RuntimeError("OpenDSS command failed: " + cmd + " -> " + str(exc))


def stage_model_dir() -> pathlib.Path:
    work = pathlib.Path(tempfile.mkdtemp(prefix="ieee123-full-"))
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


def compile_official() -> pathlib.Path:
    """Compile the official master, controlmode=off, solve (same as baseline)."""
    work = stage_model_dir()
    _run("clear")
    _run("compile " + str(work / "IEEE123Master.dss"))
    _run("set controlmode=off")
    _run("solve")
    if not dss.Solution.Converged():
        raise RuntimeError("official IEEE 123 model did not converge")
    return work


def _query(cmd: str) -> str:
    _run("? " + cmd)
    return dss.Text.Result().strip()


def _parse_list(text: str) -> list[str]:
    s = text.strip()
    if s.startswith("[") and s.endswith("]"):
        s = s[1:-1]
    return [part.strip() for part in s.split(",") if part.strip()]


def _parse_float_list(text: str) -> list[float]:
    return [float(x) for x in _parse_list(text)]


def _parse_single_float(text: str) -> float:
    return float(text.strip())


def _parse_bus_token(token: str, default_nodes: list[int]) -> tuple[str, list[int]]:
    token = token.strip()
    parts = token.split(".")
    bus = parts[0].lower()
    nodes = []
    for part in parts[1:]:
        if part == "":
            continue
        n = int(part)
        if n != 0:
            nodes.append(n)
    if not nodes:
        nodes = list(default_nodes)
    return bus, nodes


def _parse_bus_desc(desc: str, default_nodes: list[int]) -> tuple[str, list[int]]:
    """Parse a CktElement.BusNames() entry such as '54.1' or '65.1.2'."""
    return _parse_bus_token(desc.split(".")[0] + ("." + ".".join(desc.split(".")[1:]) if "." in desc else ""), default_nodes)


def _complex_json(z: complex) -> list[float]:
    return [float(z.real), float(z.imag)]


def to_jsonable(obj):
    if isinstance(obj, complex):
        return {"re": float(obj.real), "im": float(obj.imag)}
    if isinstance(obj, dict):
        return {str(k): to_jsonable(v) for k, v in obj.items()}
    if isinstance(obj, (list, tuple)):
        return [to_jsonable(v) for v in obj]
    if isinstance(obj, float):
        return float(obj)
    if isinstance(obj, (int, bool)) or obj is None or isinstance(obj, str):
        return obj
    return str(obj)


def extract_buses() -> tuple[list[str], list[dict]]:
    names = sorted(str(n).lower() for n in dss.Circuit.AllBusNames())
    out = []
    for name in names:
        dss.Circuit.SetActiveBus(name)
        nodes = sorted(int(x) for x in dss.Bus.Nodes())
        kvbase_ln = float(dss.Bus.kVBase())
        out.append({
            "name": name,
            "nodes": nodes,
            "kvbase_ln": kvbase_ln,
            "kvbase_ll": kvbase_ln * math.sqrt(3.0),
        })
    return names, out


def extract_lines(bus_meta: dict[str, dict]) -> list[dict]:
    elems = list(dss.Circuit.AllElementNames())
    line_names = sorted(
        el.split(".", 1)[1].lower()
        for el in elems
        if el.lower().startswith("line.")
    )
    out = []
    for name in line_names:
        dss.Lines.Name(name)
        dss.Circuit.SetActiveElement("line." + name)
        phases = int(dss.Lines.Phases())
        bus_names = list(dss.CktElement.BusNames())
        if len(bus_names) < 2:
            raise RuntimeError("line %s has less than two terminals" % name)
        default_nodes = list(range(1, phases + 1))
        b1, n1 = _parse_bus_desc(bus_names[0], default_nodes)
        b2, n2 = _parse_bus_desc(bus_names[1], default_nodes)
        if len(n1) != phases or len(n2) != phases:
            raise RuntimeError("line %s node count mismatch phases=%d: %s %s" % (name, phases, n1, n2))
        if n1 != n2:
            raise RuntimeError("line %s has different phases at two terminals: %s %s" % (name, n1, n2))
        length = float(dss.Lines.Length())
        r = [float(v) for v in dss.Lines.RMatrix()]
        x = [float(v) for v in dss.Lines.XMatrix()]
        c = [float(v) for v in dss.Lines.CMatrix()]
        if len(r) != phases * phases or len(x) != phases * phases or len(c) != phases * phases:
            raise RuntimeError("line %s matrix size mismatch phases=%d: %d %d %d" % (name, phases, len(r), len(x), len(c)))
        kvbase_ll = float(bus_meta[b1]["kvbase_ll"])
        zb = kvbase_ll * kvbase_ll / (S_BASE_KVA / 1000.0)
        zmat = [[complex(0.0, 0.0) for _ in range(phases)] for _ in range(phases)]
        ymat = [[complex(0.0, 0.0) for _ in range(phases)] for _ in range(phases)]
        for i in range(phases):
            for j in range(phases):
                zmat[i][j] = complex(r[i * phases + j], x[i * phases + j]) * length / zb
                ymat[i][j] = complex(0.0, OMEGA * c[i * phases + j] * length * 1.0e-9 * zb)
        linecode = ""
        try:
            linecode = str(dss.Lines.LineCode())
        except Exception:
            linecode = ""
        is_switch = name.startswith("sw")
        out.append({
            "name": name,
            "bus1": b1,
            "bus2": b2,
            "nodes": n1,
            "phases": phases,
            "length": length,
            "rmatrix": r,
            "xmatrix": x,
            "cmatrix": c,
            "z_pu": zmat,
            "y_c_pu": ymat,
            "is_switch": is_switch,
            "linecode": linecode,
        })
    return out


def extract_capacitors(bus_meta: dict[str, dict]) -> list[dict]:
    elems = list(dss.Circuit.AllElementNames())
    names = sorted(el.split(".", 1)[1].lower() for el in elems if el.lower().startswith("capacitor."))
    out = []
    for name in names:
        dss.Capacitors.Name(name)
        dss.Circuit.SetActiveElement("capacitor." + name)
        bn = list(dss.CktElement.BusNames())
        bus_desc = bn[0]
        ncond = int(dss.CktElement.NumConductors())
        phases = ncond
        default_nodes = list(range(1, phases + 1))
        bus, nodes = _parse_bus_desc(bus_desc, default_nodes)
        kvar = float(dss.Capacitors.kvar())
        kv = float(dss.Capacitors.kV())
        q_phase = kvar / phases
        s_phase_base = S_BASE_KVA / 3.0
        q_phase_pu = q_phase / s_phase_base
        v_base_phase = float(bus_meta[bus]["kvbase_ln"])
        v_rating_phase = kv / math.sqrt(3.0) if phases == 3 else kv
        b_pu = q_phase_pu / ((v_rating_phase / v_base_phase) ** 2)
        out.append({
            "name": name,
            "bus": bus,
            "nodes": nodes,
            "phases": phases,
            "kvar": kvar,
            "kv": kv,
            "b_pu": b_pu,
        })
    return out


def _zip_coefficients(model: int, zipv_raw: list[float]) -> tuple[float, float, float, str]:
    """Read OpenDSS ZIP weighting factors; map Model 1/2/5 when ZIPV is all zero.

    OpenDSS only fills Loads.ZipV() for Model=8 (ZIPV); on the official IEEE 123
    loads (Model=1/2/5) opendssdirect 0.9.4 reports [0,0,0,0,0,0,0].  When
    OpenDSS reports nonzero P weights we use them verbatim.  Otherwise the
    exact OpenDSS Model laws apply (Model=1 constant P, Model=2 constant Z,
    Model=5 constant I); the model code itself is read from opendssdirect.
    """
    p = [float(x) for x in zipv_raw[0:3]] if len(zipv_raw) >= 3 else [0.0, 0.0, 0.0]
    q = [float(x) for x in zipv_raw[3:6]] if len(zipv_raw) >= 6 else [0.0, 0.0, 0.0]
    if any(abs(x) > 1.0e-12 for x in p):
        if any(abs(p[i] - q[i]) > 1.0e-9 for i in range(3)):
            raise RuntimeError("load ZipV P/Q weights differ; single-coefficient model cannot represent")
        return p[0], p[1], p[2], "opendss_zipv"
    mapping = {1: (1.0, 0.0, 0.0), 2: (0.0, 0.0, 1.0), 5: (0.0, 1.0, 0.0)}
    if model not in mapping:
        raise RuntimeError("load Model=%d has no ZipV weights and is not a supported 1/2/5 model" % model)
    a0, a1, a2 = mapping[model]
    return a0, a1, a2, "opendss_model_%d" % model


def extract_loads(bus_meta: dict[str, dict]) -> list[dict]:
    elems = list(dss.Circuit.AllElementNames())
    names = sorted(el.split(".", 1)[1].lower() for el in elems if el.lower().startswith("load."))
    out = []
    for name in names:
        dss.Loads.Name(name)
        dss.Circuit.SetActiveElement("load." + name)
        phases = int(dss.Loads.Phases())
        delta = bool(dss.Loads.IsDelta())
        model = int(dss.Loads.Model())
        kv = float(dss.Loads.kV())
        kw = float(dss.Loads.kW())
        kvar = float(dss.Loads.kvar())
        zipv_raw = [float(x) for x in dss.Loads.ZipV()]
        bn = list(dss.CktElement.BusNames())
        if not bn:
            raise RuntimeError("load %s has no bus" % name)
        default_nodes = list(range(1, phases + 1))
        bus, nodes = _parse_bus_desc(bn[0], default_nodes)
        if delta:
            if phases != 1 or len(nodes) != 2:
                raise RuntimeError("load %s delta with unexpected phases/nodes: %s %s" % (name, phases, nodes))
        else:
            if len(nodes) not in (1, 3):
                raise RuntimeError("load %s wye with unexpected nodes: %s" % (name, nodes))
        p_pu = kw * 3.0 / (phases * S_BASE_KVA)
        q_pu = kvar * 3.0 / (phases * S_BASE_KVA)
        base_ln = float(bus_meta[bus]["kvbase_ln"])
        if delta:
            # 三角负荷电压基准是线电压：本库 |v_ab| 为相基准标幺，额定幅值
            # √3；OpenDSS 的 kV 也是线电压。故 V0 = kV·√3/(√3·kvbase_ln)
            # = kV / kvbase_ln（相基准下 ≈√3）。
            v0_pu = kv / base_ln
        elif phases == 3:
            v0_pu = (kv / math.sqrt(3.0)) / base_ln
        else:
            v0_pu = kv / base_ln
        a0, a1, a2, coeff_source = _zip_coefficients(model, zipv_raw)
        out.append({
            "name": name,
            "bus": bus,
            "nodes": nodes,
            "phases": phases,
            "delta": delta,
            "conn": "delta" if delta else "wye",
            "model": model,
            "kv": kv,
            "kw": kw,
            "kvar": kvar,
            "p_pu": p_pu,
            "q_pu": q_pu,
            "zipv_raw": zipv_raw,
            "zip_coeff_source": coeff_source,
            "a0": a0,
            "a1": a1,
            "a2": a2,
            "v0_pu": v0_pu,
        })
    return out


def extract_transformers(bus_meta: dict[str, dict]) -> list[dict]:
    elems = list(dss.Circuit.AllElementNames())
    names = sorted(el.split(".", 1)[1].lower() for el in elems if el.lower().startswith("transformer."))
    out = []
    for name in names:
        buses = _parse_list(_query("transformer.%s.buses" % name))
        conns = [c.lower() for c in _parse_list(_query("transformer.%s.conns" % name))]
        kvs = _parse_float_list(_query("transformer.%s.kvs" % name))
        kvas = _parse_float_list(_query("transformer.%s.kvas" % name))
        taps = _parse_float_list(_query("transformer.%s.taps" % name))
        xhl = _parse_single_float(_query("transformer.%s.xhl" % name))
        pct_rs = _parse_float_list(_query("transformer.%s.%%rs" % name))
        maxtap = _parse_single_float(_query("transformer.%s.maxtap" % name))
        mintap = _parse_single_float(_query("transformer.%s.mintap" % name))
        numtaps = int(round(_parse_single_float(_query("transformer.%s.numtaps" % name))))
        if numtaps <= 0 or not (maxtap > mintap > 0.0):
            raise RuntimeError("transformer %s has invalid tap range" % name)
        tap_step = (maxtap - mintap) / float(numtaps)
        tap_min = int(round((mintap - 1.0) / tap_step))
        tap_max = int(round((maxtap - 1.0) / tap_step))
        if len(buses) != 2 or len(kvs) != 2 or len(kvas) != 2 or len(taps) != 2 or len(pct_rs) != 2:
            raise RuntimeError("transformer %s has unexpected winding list lengths" % name)
        is_three = "." not in buses[0] and "." not in buses[1]
        default_nodes = [1, 2, 3] if is_three else None
        # infer single-phase node from bus suffix; no-dot bus means 3-phase unit
        if is_three:
            b1, n1 = buses[0].lower(), [1, 2, 3]
            b2, n2 = buses[1].lower(), [1, 2, 3]
        else:
            b1, n1 = _parse_bus_token(buses[0], [1])
            b2, n2 = _parse_bus_token(buses[1], [1])
            if len(n1) != 1 or len(n2) != 1 or n1 != n2:
                raise RuntimeError("transformer %s single-phase node mismatch %s %s" % (name, n1, n2))
        phases = len(n1)
        # leakage on the network phase base, referred to the secondary winding
        base_ln2 = float(bus_meta[b2]["kvbase_ln"])
        v_nom_phase2 = kvs[1] / math.sqrt(3.0) if phases == 3 else kvs[1]
        s_unit_phase = kvas[1] / 3.0 if phases == 3 else kvas[1]
        factor = (S_BASE_KVA / 3.0 / s_unit_phase) * (v_nom_phase2 / base_ln2) ** 2
        r_pct = sum(pct_rs)
        z_pu = complex(r_pct / 100.0, xhl / 100.0) * factor
        # off-nominal gain between the two zone bases; default OpenDSS taps are [1, 1]
        v_base1_ln = float(bus_meta[b1]["kvbase_ln"])
        v_nom_phase1 = kvs[0] / math.sqrt(3.0) if phases == 3 else kvs[0]
        tap_ratio = taps[1] / taps[0]
        k_pu = (v_base1_ln / base_ln2) * (v_nom_phase2 / v_nom_phase1) * tap_ratio
        out.append({
            "name": name,
            "kind": "xfm1" if name == "xfm1" else "regulator",
            "bus1": b1,
            "bus2": b2,
            "nodes": n1,
            "phases": phases,
            "conns": conns,
            "kvs": kvs,
            "kvas": kvas,
            "taps": taps,
            "maxtap": maxtap,
            "mintap": mintap,
            "numtaps": numtaps,
            "tap_step": tap_step,
            "tap_min": tap_min,
            "tap_max": tap_max,
            "xhl_pct": xhl,
            "pct_rs": pct_rs,
            "r_pct_total": r_pct,
            "z_pu": z_pu,
            "k_pu": k_pu,
            "base_factor": factor,
            "buses_raw": buses,
        })
    return out


def extract_regcontrols(transformer_names: list[str]) -> list[dict]:
    elems = list(dss.Circuit.AllElementNames())
    names = sorted(el.split(".", 1)[1].lower() for el in elems if el.lower().startswith("regcontrol."))
    out = []
    for name in names:
        dss.RegControls.Name(name)
        props = {
            "name": name,
            "transformer": str(dss.RegControls.Transformer()).lower(),
            "winding": int(dss.RegControls.Winding()),
            "vreg": float(dss.RegControls.ForwardVreg()),
            "band": float(dss.RegControls.ForwardBand()),
            "ptratio": float(dss.RegControls.PTRatio()),
            "ctprim": float(dss.RegControls.CTPrimary()),
            "r": float(dss.RegControls.ForwardR()),
            "x": float(dss.RegControls.ForwardX()),
            "tap_number": int(dss.RegControls.TapNumber()),
            "delay": float(_query("regcontrol.%s.delay" % name)),
            "tap_delay": float(_query("regcontrol.%s.tapdelay" % name)),
            "max_tap_change": float(_query("regcontrol.%s.maxtapchange" % name)),
        }
        if props["transformer"] not in transformer_names:
            raise RuntimeError("regcontrol %s references unknown transformer %s" % (name, props["transformer"]))
        out.append(props)
    return out


def extract_source() -> dict:
    basekv = _parse_single_float(_query("vsource.source.basekv"))
    pu = _parse_single_float(_query("vsource.source.pu"))
    r1 = _parse_single_float(_query("vsource.source.r1"))
    x1 = _parse_single_float(_query("vsource.source.x1"))
    r0 = _parse_single_float(_query("vsource.source.r0"))
    x0 = _parse_single_float(_query("vsource.source.x0"))
    # 源序阻抗到网络基准：Z_base = V_LL_base^2 / (S_base/1000) = 4.16^2/5 = 3.46112 Ω
    z_base = basekv * basekv / (S_BASE_KVA / 1000.0)
    z0 = complex(r0, x0) / z_base
    z1 = complex(r1, x1) / z_base
    z2 = z1
    a = cmath.rect(1.0, 2.0 * math.pi / 3.0)
    a2 = a * a
    zaa = (z0 + z1 + z2) / 3.0
    zab = (z0 + a2 * z1 + a * z2) / 3.0
    z_pu = [[zaa, zab, zab], [zab, zaa, zab], [zab, zab, zaa]]
    return {
        "name": "source",
        "basekv": basekv,
        "pu": pu,
        "r1": r1,
        "x1": x1,
        "r0": r0,
        "x0": x0,
        "bus1": _query("vsource.source.bus1").lower(),
        "phases": int(_parse_single_float(_query("vsource.source.phases"))),
        "z_base_ohm": z_base,
        "z0_pu": z0,
        "z1_pu": z1,
        "z_pu": z_pu,
    }


def build_banks(transformers: list[dict]) -> tuple[list[dict], dict]:
    """Merge single-phase regulators on the same bus pair into tree branches."""
    banks: dict[tuple[str, str], dict] = {}
    for t in transformers:
        if t["kind"] == "regulator":
            key = (t["bus1"], t["bus2"])
            bank = banks.get(key)
            if bank is None:
                bank = {
                    "kind": "regulator_bank",
                    "from_bus": t["bus1"],
                    "to_bus": t["bus2"],
                    "units": [],
                    "phase_z": [None, None, None],
                    "phase_k": [None, None, None],
                    "active_phases": [],
                    "taps": [None, None, None],
                    "xhl_pct": [],
                }
                banks[key] = bank
            bank["units"].append(t["name"])
            bank["xhl_pct"].append(t["xhl_pct"])
            for node in t["nodes"]:
                p = node - 1
                if p < 0 or p > 2:
                    raise RuntimeError("unexpected transformer phase node %d" % node)
                if bank["phase_z"][p] is not None:
                    raise RuntimeError("duplicate regulator phase %d on %s" % (node, key))
                bank["phase_z"][p] = t["z_pu"]
                bank["phase_k"][p] = t["k_pu"]
                bank["taps"][p] = t["taps"][1]
                bank["active_phases"].append(node)
    bank_list = []
    for key in sorted(banks.keys()):
        b = banks[key]
        b["active_phases"].sort()
        # inactive phases use unit values (zero impedance is masked by open switch)
        for p in range(3):
            if b["phase_z"][p] is None:
                b["phase_z"][p] = complex(0.0, 0.0)
                b["phase_k"][p] = 1.0
        bank_list.append(b)
    xfm1 = [t for t in transformers if t["kind"] == "xfm1"]
    if len(xfm1) != 1:
        raise RuntimeError("expected exactly one xfm1 transformer, got %d" % len(xfm1))
    x = xfm1[0]
    conns = [str(c).lower() for c in x["conns"]]
    if conns != ["delta", "delta"]:
        raise RuntimeError("xfm1 expected delta-delta connection, got %s" % conns)
    xfb = {
        "kind": "xfm1",
        "from_bus": x["bus1"],
        "to_bus": x["bus2"],
        "units": [x["name"]],
        "phase_z": [x["z_pu"], x["z_pu"], x["z_pu"]],
        "phase_k": [x["k_pu"], x["k_pu"], x["k_pu"]],
        "active_phases": [1, 2, 3],
        "taps": [x["taps"][1], x["taps"][1], x["taps"][1]],
        "xhl_pct": [x["xhl_pct"]],
        "conns": conns,
        "delta_delta": True,
        "zero_seq_blocked": True,
    }
    return bank_list, xfb


def extract_all() -> dict:
    compile_official()
    bus_names, buses = extract_buses()
    bus_meta = {b["name"]: b for b in buses}
    lines = extract_lines(bus_meta)
    loads = extract_loads(bus_meta)
    capacitors = extract_capacitors(bus_meta)
    transformers = extract_transformers(bus_meta)
    transformer_names = [t["name"] for t in transformers]
    regcontrols = extract_regcontrols(transformer_names)
    source = extract_source()

    line_names = [l["name"] for l in lines]
    switches = [l["name"] for l in lines if l["is_switch"]]
    linecode_lines = [l["name"] for l in lines if not l["is_switch"]]
    regulators = [t for t in transformers if t["kind"] == "regulator"]
    xfm1s = [t for t in transformers if t["kind"] == "xfm1"]

    if len(bus_names) != 132:
        raise RuntimeError("expected 132 buses, got %d" % len(bus_names))
    if len(lines) != 126:
        raise RuntimeError("expected 126 line elements, got %d" % len(lines))
    if len(switches) != 8:
        raise RuntimeError("expected 8 switches, got %d" % len(switches))
    if len(regulators) != 7:
        raise RuntimeError("expected 7 regulator transformers, got %d" % len(regulators))
    if len(regcontrols) != 7:
        raise RuntimeError("expected 7 regcontrols, got %d" % len(regcontrols))
    if len(loads) != 91:
        raise RuntimeError("expected 91 loads, got %d" % len(loads))
    if len(transformers) != 8:
        raise RuntimeError("expected 8 transformers, got %d" % len(transformers))
    if len(capacitors) != 4:
        raise RuntimeError("expected 4 capacitors, got %d" % len(capacitors))

    reg_banks, xfm1_bank = build_banks(transformers)
    tx_banks = reg_banks + [xfm1_bank]

    # Verify every element count category is complete and build the radial tree.
    bus_index = {name: i for i, name in enumerate(bus_names)}
    edges = []
    for i, l in enumerate(lines):
        edges.append({
            "kind": "line",
            "index": i,
            "name": l["name"],
            "official_from": l["bus1"],
            "official_to": l["bus2"],
            "from_bus": l["bus1"],
            "to_bus": l["bus2"],
            "nodes": l["nodes"],
            "is_switch": l["is_switch"],
        })
    for j, b in enumerate(tx_banks):
        edges.append({
            "kind": "regulator_bank" if b["kind"] == "regulator_bank" else "xfm1",
            "index": j,
            "name": ("bank:" + b["from_bus"] + "-" + b["to_bus"]) if b["kind"] == "regulator_bank" else "xfm1",
            "official_from": b["from_bus"],
            "official_to": b["to_bus"],
            "from_bus": b["from_bus"],
            "to_bus": b["to_bus"],
            "nodes": b["active_phases"],
            "is_switch": False,
        })
    n = len(bus_names)
    m = len(edges)
    if m != n - 1:
        raise RuntimeError("tree edge count mismatch: nodes=%d edges=%d" % (n, m))
    adj = {name: [] for name in bus_names}
    for ei, e in enumerate(edges):
        if e["from_bus"] not in adj or e["to_bus"] not in adj:
            raise RuntimeError("edge references unknown bus: %s" % e["name"])
        adj[e["from_bus"]].append((e["to_bus"], ei))
        adj[e["to_bus"]].append((e["from_bus"], ei))
    root_bus = source["bus1"]
    if root_bus not in adj:
        raise RuntimeError("root bus %s not in bus list" % root_bus)
    parent = {root_bus: None}
    parent_edge = {}
    depth = {root_bus: 0}
    queue = [root_bus]
    head = 0
    while head < len(queue):
        u = queue[head]
        head += 1
        for v, ei in adj[u]:
            if v not in parent:
                parent[v] = u
                parent_edge[v] = ei
                depth[v] = depth[u] + 1
                queue.append(v)
    if len(parent) != n:
        raise RuntimeError("official model graph is not connected: reached %d of %d" % (len(parent), n))
    # Orient every edge parent -> child; check transformer direction matches official primary->secondary.
    orientation = {}
    for ei, e in enumerate(edges):
        if parent.get(e["to_bus"]) == e["from_bus"]:
            orientation[ei] = (e["from_bus"], e["to_bus"])
        elif parent.get(e["from_bus"]) == e["to_bus"]:
            orientation[ei] = (e["to_bus"], e["from_bus"])
        else:
            raise RuntimeError("edge %s not parent-child in BFS tree" % e["name"])
    for ei, e in enumerate(edges):
        if e["kind"] == "line":
            p, c = orientation[ei]
            e["from_bus"] = p
            e["to_bus"] = c
            e["sign"] = 1 if p == e["official_from"] else -1
        else:
            p, c = orientation[ei]
            if p != e["official_from"] or c != e["official_to"]:
                raise RuntimeError("transformer %s orientation reversed by BFS: %s->%s vs official %s->%s" % (
                    e["name"], p, c, e["official_from"], e["official_to"]))
            e["sign"] = 1

    # Aggregate loads and capacitors per bus in p.u. on the 5 MVA / 4.16 kV base.
    node_s = {name: [complex(0.0, 0.0) for _ in range(3)] for name in bus_names}
    node_delta = {name: [complex(0.0, 0.0) for _ in range(3)] for name in bus_names}
    node_shunt = {name: [complex(0.0, 0.0) for _ in range(3)] for name in bus_names}
    node_zip = {}
    for ld in loads:
        s = complex(ld["p_pu"], ld["q_pu"])
        bus = ld["bus"]
        coeff = (ld["a0"], ld["a1"], ld["a2"], ld["v0_pu"])
        if bus in node_zip and node_zip[bus] != coeff:
            raise RuntimeError("bus %s has mixed load voltage models: %s vs %s" % (bus, node_zip[bus], coeff))
        node_zip[bus] = coeff
        if ld["delta"]:
            pair = tuple(sorted(ld["nodes"]))
            comp = { (1, 2): 0, (2, 3): 1, (1, 3): 2 }.get(pair)
            if comp is None:
                raise RuntimeError("delta load %s unexpected node pair %s" % (ld["name"], pair))
            node_delta[bus][comp] += s
        else:
            if ld["phases"] == 3:
                for p in range(3):
                    node_s[bus][p] += s
            else:
                if len(ld["nodes"]) != 1:
                    raise RuntimeError("wye load %s unexpected nodes %s" % (ld["name"], ld["nodes"]))
                p = ld["nodes"][0] - 1
                node_s[bus][p] += s
    for cap in capacitors:
        y = complex(0.0, cap["b_pu"])
        for node in cap["nodes"]:
            p = node - 1
            node_shunt[cap["bus"]][p] += y
    for name in bus_names:
        if name not in node_zip:
            node_zip[name] = (1.0, 0.0, 0.0, 1.0)

    load_stats = {
        "loads": len(loads),
        "loads_wye": sum(1 for l in loads if not l["delta"]),
        "loads_delta": sum(1 for l in loads if l["delta"]),
        "loads_model1": sum(1 for l in loads if l["model"] == 1),
        "loads_model2": sum(1 for l in loads if l["model"] == 2),
        "loads_model5": sum(1 for l in loads if l["model"] == 5),
        "loads_three_phase": sum(1 for l in loads if l["phases"] == 3),
        "loads_single_phase": sum(1 for l in loads if l["phases"] == 1),
    }
    counts = {
        "buses": len(bus_names),
        "line_elements": len(lines),
        "linecode_lines": len(linecode_lines),
        "switches": len(switches),
        "transformers": len(transformers),
        "regulators": len(regulators),
        "regcontrols": len(regcontrols),
        "xfm1": len(xfm1s),
        "capacitors": len(capacitors),
        **load_stats,
        "regulator_branches": len(reg_banks),
        "transformer_branches": len(tx_banks),
        "network_edges": len(edges),
        "line_charging_edges": len(lines),
    }
    partial = {
        "regulators_loaded": len(regulators),
        "regulator_branches": len(reg_banks),
        "regulators_fixed_default_tap": 0,
        "regulators_dynamic": len(regulators),
        "regcontrols_loaded": len(regcontrols),
        "regcontrols_closed_loop": len(regcontrols),
        "regcontrols_delay_sec": sorted(set(rc["delay"] for rc in regcontrols)),
        "regcontrols_tap_delay_sec": sorted(set(rc["tap_delay"] for rc in regcontrols)),
        "regcontrol_windings": sorted(set(int(rc["winding"]) for rc in regcontrols)),
        "regcontrol_measurement": "winding=2 (secondary) PT/CT/R+X, taps stepped to settle (delay recorded, static loop uses control ticks = 0)",
        "loads_loaded": len(loads),
        "loads_model1_constant_power": load_stats["loads_model1"],
        "loads_model2_zip": load_stats["loads_model2"],
        "loads_model5_zip": load_stats["loads_model5"],
        "loads_zip_applied": load_stats["loads_model2"] + load_stats["loads_model5"],
        "loads_zip_voltage_sensitive_applied": load_stats["loads_model2"] + load_stats["loads_model5"],
        "xfm1_loaded": len(xfm1s),
        "xfm1_delta_delta_modeled": sum(1 for b in [xfm1_bank] if b.get("delta_delta")),
        "xfm1_modeled_as_wye_equivalent": sum(1 for b in [xfm1_bank] if not b.get("delta_delta")),
        "xfm1_connection": "delta-delta" if xfm1_bank.get("delta_delta") else "wye-equivalent",
        "xfm1_zero_sequence_blocked": 1 if xfm1_bank.get("zero_seq_blocked") else 0,
        "source_series_impedance_modeled": 1,
        "capacitors_loaded": len(capacitors),
        "switches_loaded": len(switches),
        "line_elements_loaded": len(lines),
    }
    return {
        "meta": {
            "source_file": "cases/ieee123/IEEE123Master.dss",
            "official_origin": "tshort/OpenDSS Distrib/IEEETestCases/123Bus @ f5ed1d8",
            "command_sequence": "compile master; set controlmode=off; solve",
            "s_base_kva": S_BASE_KVA,
            "v_base_kv": V_BASE_KV,
            "z_base_ohm": Z_BASE_OHM,
            "freq_hz": FREQ_HZ,
            "i_base_a": I_BASE_A,
            "root_bus": root_bus,
            "counts": counts,
            "partial": partial,
        },
        "source": source,
        "buses": buses,
        "lines": lines,
        "loads": loads,
        "capacitors": capacitors,
        "transformers": transformers,
        "regcontrols": regcontrols,
        "regulator_banks": reg_banks,
        "xfm1_bank": xfm1_bank,
        "tx_banks": tx_banks,
        "edges": edges,
        "node_s": node_s,
        "node_delta": node_delta,
        "node_shunt": node_shunt,
        "node_zip": node_zip,
    }


def write_elements_json(data: dict, path: pathlib.Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(to_jsonable(data), indent=1), encoding="utf-8")
