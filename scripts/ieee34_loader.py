"""Load the official IEEE 34-node feeder (Mod 2) from cases/ieee34 via OpenDSS.

Reads every element through opendssdirect (no hand-copied constants, official
DSS files are never modified).  The staged copy only adds the lowercase
`IEEELineCodes.dss` alias used by the Redirect command on case-sensitive
filesystems.

Outputs a plain Python dict used by:
  * scripts/gen_ieee34.py      (writes dist/ieee34.mbt),
  * scripts/check_ieee34_opendss.py (comparison evidence).

The official model is three-wire (no neutral conductor) with three voltage
levels (69 / 24.9 / 4.16 kV) stepped by two station transformers (SubXF
delta-wye, XFM1 wye-wye) and six single-phase regulators (two three-phase
banks).  Every load, line code matrix, transformer leakage, source impedance
and RegControl parameter is read from OpenDSS.
"""

from __future__ import annotations

import atexit
import cmath
import math
import pathlib
import shutil
import tempfile

import opendssdirect as dss

ROOT = pathlib.Path(__file__).resolve().parents[1]
MASTER = ROOT / "cases" / "ieee34" / "ieee34Mod2.dss"
OUTDIR = ROOT / "docs" / "evidence" / "2026-12-19-ieee34"

S_BASE_KVA = 5000.0
FREQ_HZ = 60.0
OMEGA = 2.0 * math.pi * FREQ_HZ


def _run(cmd: str) -> None:
    try:
        dss.Text.Command(cmd)
    except Exception as exc:  # noqa: BLE001
        raise RuntimeError("OpenDSS command failed: " + cmd + " -> " + str(exc))


def stage_model_dir() -> pathlib.Path:
    work = pathlib.Path(tempfile.mkdtemp(prefix="ieee34-"))
    atexit.register(shutil.rmtree, work, ignore_errors=True)
    src_dir = MASTER.parent
    for p in sorted(src_dir.iterdir()):
        if p.is_file() and p.suffix.lower() == ".dss":
            shutil.copyfile(p, work / p.name)
    alias = work / "IEEELineCodes.dss"
    canonical = work / "IEEELineCodes.DSS"
    if not alias.exists() and canonical.exists():
        shutil.copyfile(canonical, alias)
    return work


def compile_official() -> pathlib.Path:
    """Compile the official Mod 2 master, controlmode=off, solve."""
    work = stage_model_dir()
    _run("clear")
    _run("compile " + str(work / "ieee34Mod2.dss"))
    _run("set controlmode=off")
    _run("solve")
    if not dss.Solution.Converged():
        raise RuntimeError("official IEEE 34 Mod 2 model did not converge")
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
    return _parse_bus_token(desc, default_nodes)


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
        i_base_a = S_BASE_KVA / (math.sqrt(3.0) * kvbase_ll)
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
            "is_switch": False,
            "linecode": linecode,
            "i_base_a": i_base_a,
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
    """Map OpenDSS Model 1/2/5 to ZIP weights (or use nonzero ZipV verbatim)."""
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
            if phases == 1 and len(nodes) != 2:
                raise RuntimeError("load %s single-phase delta with unexpected nodes: %s" % (name, nodes))
            if phases == 3 and len(nodes) != 3:
                raise RuntimeError("load %s three-phase delta with unexpected nodes: %s" % (name, nodes))
            if phases not in (1, 3):
                raise RuntimeError("load %s delta with unexpected phases: %d" % (name, phases))
        else:
            if phases == 1 and len(nodes) != 1:
                raise RuntimeError("load %s single-phase wye with unexpected nodes: %s" % (name, nodes))
            if phases == 3 and len(nodes) != 3:
                raise RuntimeError("load %s three-phase wye with unexpected nodes: %s" % (name, nodes))
            if phases not in (1, 3):
                raise RuntimeError("load %s wye with unexpected phases: %d" % (name, phases))
        p_pu = kw * 3.0 / (phases * S_BASE_KVA)
        q_pu = kvar * 3.0 / (phases * S_BASE_KVA)
        base_ln = float(bus_meta[bus]["kvbase_ln"])
        if delta:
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
        bank = _query("transformer.%s.bank" % name).strip().lower()
        if numtaps <= 0 or not (maxtap > mintap > 0.0):
            raise RuntimeError("transformer %s has invalid tap range" % name)
        tap_step = (maxtap - mintap) / float(numtaps)
        tap_min = int(round((mintap - 1.0) / tap_step))
        tap_max = int(round((maxtap - 1.0) / tap_step))
        if len(buses) != 2 or len(kvs) != 2 or len(kvas) != 2 or len(taps) != 2 or len(pct_rs) != 2:
            raise RuntimeError("transformer %s has unexpected winding list lengths" % name)
        is_three = "." not in buses[0] and "." not in buses[1]
        if is_three:
            b1, n1 = buses[0].lower(), [1, 2, 3]
            b2, n2 = buses[1].lower(), [1, 2, 3]
        else:
            b1, n1 = _parse_bus_token(buses[0], [1])
            b2, n2 = _parse_bus_token(buses[1], [1])
            if len(n1) != 1 or len(n2) != 1 or n1 != n2:
                raise RuntimeError("transformer %s single-phase node mismatch %s %s" % (name, n1, n2))
        phases = len(n1)
        base_ln2 = float(bus_meta[b2]["kvbase_ln"])
        v_nom_phase2 = kvs[1] / math.sqrt(3.0) if phases == 3 else kvs[1]
        s_unit_phase = kvas[1] / 3.0 if phases == 3 else kvas[1]
        factor = (S_BASE_KVA / 3.0 / s_unit_phase) * (v_nom_phase2 / base_ln2) ** 2
        r_pct = sum(pct_rs)
        z_pu = complex(r_pct / 100.0, xhl / 100.0) * factor
        v_base1_ln = float(bus_meta[b1]["kvbase_ln"])
        v_nom_phase1 = kvs[0] / math.sqrt(3.0) if phases == 3 else kvs[0]
        tap_ratio = taps[1] / taps[0]
        k_pu = (v_base1_ln / base_ln2) * (v_nom_phase2 / v_nom_phase1) * tap_ratio
        out.append({
            "name": name,
            "kind": "regulator" if bank else "transformer",
            "bank": bank,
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
            "zero_seq_blocked": ("delta" in conns),
            "phase_shift_deg": 0.0,
        })
    return out


def extract_phase_shift(tr: dict) -> float:
    """Measure the no-load positive-sequence phase shift of a station transformer.

    Builds a tiny 2-bus OpenDSS circuit from the transformer's own conns/kvs/kvas
    and reads the phase-A angle difference.  The result is snapped to the
    nearest 30 degrees (standard transformer group shifts).
    """
    basekv = tr["kvs"][0]
    kv2 = tr["kvs"][1]
    _run("clear")
    _run("new circuit.shiftprobe basekv=%g pu=1.0 angle=30 phases=3" % basekv)
    _run("new transformer.shiftprobe phases=3 windings=2 xhl=%g" % tr["xhl_pct"])
    _run("~ wdg=1 bus=sourcebus conn=%s kv=%g kva=%g" % (tr["conns"][0], basekv, tr["kvas"][0]))
    _run("~ wdg=2 bus=probelv conn=%s kv=%g kva=%g" % (tr["conns"][1], kv2, tr["kvas"][1]))
    _run("set voltagebases=[%g, %g]" % (basekv, kv2))
    _run("calcvoltagebases")
    _run("solve")
    if not dss.Solution.Converged():
        raise RuntimeError("phase-shift probe for %s did not converge" % tr["name"])
    dss.Circuit.SetActiveBus("sourcebus")
    hi = dss.Bus.puVmagAngle()
    dss.Circuit.SetActiveBus("probelv")
    lo = dss.Bus.puVmagAngle()
    diff = (lo[1] - hi[1] + 180.0) % 360.0 - 180.0
    return float(round(diff / 30.0) * 30.0)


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
    angle = _parse_single_float(_query("vsource.source.angle"))
    r1 = _parse_single_float(_query("vsource.source.r1"))
    x1 = _parse_single_float(_query("vsource.source.x1"))
    r0 = _parse_single_float(_query("vsource.source.r0"))
    x0 = _parse_single_float(_query("vsource.source.x0"))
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
        "angle_deg": angle,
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


def build_banks(transformers: list[dict]) -> tuple[list[dict], list[dict]]:
    """Merge single-phase regulators on the same bus pair; keep station transformers."""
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
                    "conns": t["conns"],
                    "phase_shift_deg": 0.0,
                    "zero_seq_blocked": False,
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
    reg_banks = []
    for key in sorted(banks.keys()):
        b = banks[key]
        b["active_phases"].sort()
        for p in range(3):
            if b["phase_z"][p] is None:
                b["phase_z"][p] = complex(0.0, 0.0)
                b["phase_k"][p] = 1.0
        reg_banks.append(b)
    station = []
    for t in sorted([x for x in transformers if x["kind"] == "transformer"], key=lambda x: x["name"]):
        if t["phases"] != 3:
            raise RuntimeError("station transformer %s is not three-phase" % t["name"])
        station.append({
            "kind": t["name"],
            "from_bus": t["bus1"],
            "to_bus": t["bus2"],
            "units": [t["name"]],
            "phase_z": [t["z_pu"], t["z_pu"], t["z_pu"]],
            "phase_k": [t["k_pu"], t["k_pu"], t["k_pu"]],
            "active_phases": [1, 2, 3],
            "taps": [t["taps"][1], t["taps"][1], t["taps"][1]],
            "xhl_pct": [t["xhl_pct"]],
            "conns": t["conns"],
            "phase_shift_deg": t["phase_shift_deg"],
            "zero_seq_blocked": t["zero_seq_blocked"],
        })
    return reg_banks, station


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

    # Measure transformer group phase shift for station transformers with delta
    # windings (this clears the circuit), then restore the official model so
    # the comparison harness can continue from the controlmode=off solution.
    for t in transformers:
        if t["kind"] == "transformer" and t["zero_seq_blocked"]:
            t["phase_shift_deg"] = extract_phase_shift(t)
    for t in transformers:
        if t["kind"] == "transformer" and not t["zero_seq_blocked"]:
            t["phase_shift_deg"] = 0.0
    compile_official()

    regulators = [t for t in transformers if t["kind"] == "regulator"]
    stations = [t for t in transformers if t["kind"] == "transformer"]
    if len(bus_names) != 56:
        raise RuntimeError("expected 56 buses, got %d" % len(bus_names))
    if len(lines) != 51:
        raise RuntimeError("expected 51 line elements, got %d" % len(lines))
    if len(regulators) != 6:
        raise RuntimeError("expected 6 regulator transformers, got %d" % len(regulators))
    if len(regcontrols) != 6:
        raise RuntimeError("expected 6 regcontrols, got %d" % len(regcontrols))
    if len(loads) != 38:
        raise RuntimeError("expected 38 loads, got %d" % len(loads))
    if len(transformers) != 8:
        raise RuntimeError("expected 8 transformers, got %d" % len(transformers))
    if len(capacitors) != 2:
        raise RuntimeError("expected 2 capacitors, got %d" % len(capacitors))
    if len(stations) != 2:
        raise RuntimeError("expected 2 station transformers, got %d" % len(stations))

    reg_banks, station_banks = build_banks(transformers)
    tx_banks = reg_banks + station_banks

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
            "kind": b["kind"],
            "index": j,
            "name": ("bank:" + b["from_bus"] + "-" + b["to_bus"]) if b["kind"] == "regulator_bank" else b["kind"],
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
    orientation = {}
    for ei, e in enumerate(edges):
        if parent.get(e["to_bus"]) == e["from_bus"]:
            orientation[ei] = (e["from_bus"], e["to_bus"])
        elif parent.get(e["from_bus"]) == e["to_bus"]:
            orientation[ei] = (e["to_bus"], e["from_bus"])
        else:
            raise RuntimeError("edge %s not parent-child in BFS tree" % e["name"])
    for ei, e in enumerate(edges):
        p, c = orientation[ei]
        if e["kind"] == "line":
            e["from_bus"] = p
            e["to_bus"] = c
            e["sign"] = 1 if p == e["official_from"] else -1
        else:
            if p != e["official_from"] or c != e["official_to"]:
                raise RuntimeError("transformer %s orientation reversed by BFS: %s->%s vs official %s->%s" % (
                    e["name"], p, c, e["official_from"], e["official_to"]))
            e["sign"] = 1

    # Aggregate loads and capacitors per bus in p.u. on the 5 MVA base.
    node_s = {name: [complex(0.0, 0.0) for _ in range(3)] for name in bus_names}
    node_delta = {name: [complex(0.0, 0.0) for _ in range(3)] for name in bus_names}
    node_shunt = {name: [complex(0.0, 0.0) for _ in range(3)] for name in bus_names}
    node_zip = {}
    for ld in loads:
        s = complex(ld["p_pu"], ld["q_pu"])
        bus = ld["bus"]
        coeff = (ld["a0"], ld["a1"], ld["a2"], ld["v0_pu"])
        if bus in node_zip and any(abs(node_zip[bus][i] - coeff[i]) > 1.0e-12 for i in range(4)):
            raise RuntimeError("bus %s has mixed load voltage models: %s vs %s" % (bus, node_zip[bus], coeff))
        node_zip[bus] = coeff
        if ld["delta"]:
            if ld["phases"] == 3:
                for comp in range(3):
                    node_delta[bus][comp] += s
            else:
                pair = tuple(sorted(ld["nodes"]))
                comp = {(1, 2): 0, (2, 3): 1, (1, 3): 2}.get(pair)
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
        "lines": len(lines),
        "transformers": len(transformers),
        "regulators": len(regulators),
        "regcontrols": len(regcontrols),
        "capacitors": len(capacitors),
        "regulator_banks": len(reg_banks),
        "transformer_branches": len(tx_banks),
        "network_edges": len(edges),
        "line_charging_edges": len(lines),
        **load_stats,
    }
    station_delta_wye = sum(
        1 for t in stations if t["zero_seq_blocked"] and len(t["conns"]) == 2
        and "delta" in t["conns"] and any(c.startswith("wye") for c in t["conns"])
    )
    station_wye_wye = sum(
        1 for t in stations if not t["zero_seq_blocked"]
        and all(c.startswith("wye") for c in t["conns"])
    )
    partial = {
        "loads_model1_constant_power": sum(1 for l in loads if l["model"] == 1),
        "loads_model2_zip": sum(1 for l in loads if l["model"] == 2),
        "loads_model5_zip": sum(1 for l in loads if l["model"] == 5),
        "loads_zip_applied": sum(1 for l in loads if l["model"] in (2, 5)),
        "regulators_fixed_default_tap": 0,
        "regulators_dynamic": len(regulators),
        "regcontrols_closed_loop": len(regcontrols),
        "source_series_impedance_modeled": 1,
        "station_transformers_delta_wye": station_delta_wye,
        "station_transformers_wye_wye": station_wye_wye,
    }
    meta = {
        "counts": counts,
        "partial": partial,
        "root_bus": root_bus,
        "s_base_kva": S_BASE_KVA,
        "master": str(MASTER.relative_to(ROOT)),
    }
    return {
        "meta": meta,
        "buses": buses,
        "bus_names": bus_names,
        "lines": lines,
        "loads": loads,
        "capacitors": capacitors,
        "transformers": transformers,
        "stations": stations,
        "regulators": regulators,
        "regcontrols": regcontrols,
        "regulator_banks": reg_banks,
        "station_banks": station_banks,
        "tx_banks": tx_banks,
        "edges": edges,
        "source": source,
        "node_s": node_s,
        "node_delta": node_delta,
        "node_shunt": node_shunt,
        "node_zip": node_zip,
    }
