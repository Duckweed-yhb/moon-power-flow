"""Generate dist/ieee123_imbalance_multi.mbt from the OpenDSS multi-load dump.

Single source: docs/evidence/2026-12-16-ieee123-imbalance-multi/opendss.json,
written by scripts/check_ieee123_imbalance_multi.py from OpenDSS on the
official IEEE 123 model with everything outside the 25-bus / 24-branch /
9 official phase-1 single-phase load subset disabled.
"""

from __future__ import annotations

import json
import math
import pathlib

ROOT = pathlib.Path(__file__).resolve().parents[1]
SRC = ROOT / "docs" / "evidence" / "2026-12-16-ieee123-imbalance-multi" / "opendss.json"
OUT = ROOT / "dist" / "ieee123_imbalance_multi.mbt"


def f(v: float) -> str:
    s = repr(round(float(v), 12))
    if "e" in s or "E" in s:
        mant, exp = s.lower().split("e")
        if "." not in mant:
            mant += ".0"
        return mant + "e" + str(int(exp))
    if "." not in s:
        s += ".0"
    return s


def cx(r: float, x: float, zb: float) -> str:
    return "@model.cx(%s, %s)" % (f(r / zb), f(x / zb))


def main() -> int:
    d = json.loads(SRC.read_text(encoding="utf-8"))
    meta = d["meta"]
    zb = float(meta["z_base_ohm"])
    freq = float(meta.get("freq_hz", 60.0))
    omega = 2.0 * math.pi * freq
    buses = list(meta["subset_buses"])
    idx = {name: i for i, name in enumerate(buses)}
    s_phase_kva = float(meta["s_base_kva"]) / 3.0
    loads_by_bus = {}
    for load in d["load_models"]:
        bus = str(load["bus"])
        node = int(load["node"])
        p = float(load["kw"]) / s_phase_kva
        q = float(load["kvar"]) / s_phase_kva
        loads_by_bus.setdefault(bus, []).append((node, p, q, load["name"]))
    reg = meta["reg1a"]

    out = []
    out.append("// dist/ieee123_imbalance_multi.mbt — IEEE 123 官方多负荷不平衡子集（三线）。")
    out.append("//")
    out.append("// **由 scripts/gen_ieee123_imbalance_multi.py 生成，不要手改。**")
    out.append("// 数据源：docs/evidence/2026-12-16-ieee123-imbalance-multi/opendss.json")
    out.append("// （OpenDSS 在官方 cases/ieee123/IEEE123Master.dss 上只保留该子集元素后 dump）。")
    out.append("// 子集：" + ", ".join(buses))
    out.append("// 负荷（%d 个官方单相 Wye Model=1 spot load，全部 phase 1）：%s"
               % (len(d["load_models"]), ", ".join(l["name"] for l in d["load_models"])))
    out.append("// 口径：官方三线模型的两侧节点子集对照；不是全模型，也不是四线制算例。")
    out.append("// 线路充电（0.6.5）：OpenDSS CMatrix[nF/单位长度] × Length -> 总 nF，")
    out.append("// y_pu = j·2π·f·C_total·1e-9·Z_base（Z_base = 4.16²/5 = 3.46112 Ω），pi 模型两端各半。")
    out.append("")
    out.append("///|")
    out.append("fn ieee123_imbalance_multi_base_net() -> DistNet {")
    out.append("  let zero = @model.cx(0.0, 0.0)")

    edge_models = d["edge_models"]
    line_vars = {}
    charge_vars = {}
    charge_out = []
    for em in edge_models:
        if em["kind"] != "line":
            continue
        name = em["name"]
        length = float(em["length"])
        r = [[float(v) * length for v in row] for row in em["rmatrix"]]
        x = [[float(v) * length for v in row] for row in em["xmatrix"]]
        c_raw = em["cmatrix"]
        c = [[float(v) * length for v in row] for row in c_raw]
        var = "z_" + name.lower()
        line_vars[name.lower()] = var
        out.append("  // %s: %s -> %s, length=%s, 3x3 RMatrix/XMatrix x length -> pu"
                   % (name, em["from"], em["to"], f(length)))
        out.append("  let %s = z3_symmetric(" % var)
        out.append("    %s," % cx(r[0][0], x[0][0], zb))
        out.append("    %s," % cx(r[1][1], x[1][1], zb))
        out.append("    %s," % cx(r[2][2], x[2][2], zb))
        out.append("    %s," % cx(r[0][1], x[0][1], zb))
        out.append("    %s," % cx(r[0][2], x[0][2], zb))
        out.append("    %s," % cx(r[1][2], x[1][2], zb))
        out.append("  )")
        if any(abs(float(v)) > 0.0 for row in c_raw for v in row):
            yvar = "y_" + name.lower()
            charge_vars[name.lower()] = yvar
            charge_out.append("  // %s: CMatrix x length -> y_pu = j*2π*f*C_total*1e-9*Z_base" % name)
            charge_out.append("  let %s = y3_symmetric(" % yvar)
            charge_out.append("    @model.cx(0.0, %s)," % f(omega * c[0][0] * 1.0e-9 * zb))
            charge_out.append("    @model.cx(0.0, %s)," % f(omega * c[1][1] * 1.0e-9 * zb))
            charge_out.append("    @model.cx(0.0, %s)," % f(omega * c[2][2] * 1.0e-9 * zb))
            charge_out.append("    @model.cx(0.0, %s)," % f(omega * c[0][1] * 1.0e-9 * zb))
            charge_out.append("    @model.cx(0.0, %s)," % f(omega * c[0][2] * 1.0e-9 * zb))
            charge_out.append("    @model.cx(0.0, %s)," % f(omega * c[1][2] * 1.0e-9 * zb))
            charge_out.append("  )")

    out.append("  // reg1a: 3-phase wye-wye 5000 kVA 4.16/4.16 kV, XHL 0.001%, %LoadLoss 0.00001%")
    out.append("  let zone = match ZoneBase::new(4.16, 5000.0) {")
    out.append("    Ok(z) => z")
    out.append("    Err(_) => { v_kv: 4.16, s_kva: 5000.0, }")
    out.append("  }")
    out.append(
        "  let np = match\n"
        "    TxNameplate::from_windings(4.16, 4.16, 5000.0, %s, 0.0, %s, 1.0) {"
        % (f(reg["pct_loadloss"]), f(reg["xhl_pct"]))
    )
    out.append("    Ok(x) => x")
    out.append(
        "    Err(_) =>\n"
        "      {\n"
        "        v1_nom_kv: 4.16,\n"
        "        v2_nom_kv: 4.16,\n"
        "        s_tx_kva: 5000.0,\n"
        "        r_pct: %s,\n"
        "        x_pct: %s,\n"
        "        tap: 1.0,\n"
        "      }" % (f(reg["pct_loadloss"]), f(reg["xhl_pct"]))
    )
    out.append("  }")
    out.append("  let tx = match TxSpec::from_nameplate(np, zone, zone) {")
    out.append("    Ok(t) => t")
    out.append("    Err(_) => TxSpec::disabled()")
    out.append("  }")
    out.append("  let nodes = [")
    for i, bus in enumerate(buses):
        loads = loads_by_bus.get(bus, [])
        if not loads:
            out.append("    DistNode::make(%d, Phasor::zero()), // %s" % (i, bus))
            continue
        comps = ["zero", "zero", "zero"]
        names = []
        for node, p, q, lname in loads:
            comps[node - 1] = "@model.cx(%s, %s)" % (f(p), f(q))
            names.append(lname)
        out.append("    DistNode::make(%d, phasor(%s, %s, %s)), // %s, load %s"
                   % (i, comps[0], comps[1], comps[2], bus, ",".join(names)))
    out.append("  ]")
    out.append("  let edges = [")
    for em in edge_models:
        from_id = idx[em["from"]]
        to_id = idx[em["to"]]
        if em["kind"] == "tx":
            out.append("    DistEdge::make_tx(%d, %d, tx), // reg1a: %s -> %s"
                       % (from_id, to_id, em["from"], em["to"]))
        else:
            out.append("    DistEdge::make(%d, %d, %s), // %s: %s -> %s"
                       % (from_id, to_id, line_vars[em["name"].lower()],
                          em["name"], em["from"], em["to"]))
    out.append("  ]")
    out.append("  DistNet::make(nodes, edges, 0, Phasor::balanced(1.0, 0.0))")
    out.append("}")
    out.append("")
    out.append("///|")
    out.append("/// 逐支路充电导纳（与 edges 同序）：CMatrix 全零的支路用 y3_zero()。")
    out.append("fn ieee123_imbalance_multi_edge_charging() -> Array[Y3] {")
    out.extend(charge_out)
    out.append("  [")
    for em in edge_models:
        if em["kind"] == "tx":
            out.append("    y3_zero(), // %s: transformer" % em["name"])
        else:
            v = charge_vars.get(em["name"].lower())
            out.append("    %s, // %s" % (v if v else "y3_zero()", em["name"]))
    out.append("  ]")
    out.append("}")
    out.append("")
    out.append("///|")
    out.append("/// 不挂线路充电电容的同一网络（OpenDSS cmatrix off 对照用）。")
    out.append("pub fn case_ieee123_imbalance_multi_no_charging() -> DistNet {")
    out.append("  ieee123_imbalance_multi_base_net()")
    out.append("}")
    out.append("")
    out.append("///|")
    out.append("/// 官方默认网络：线路 pi 模型的 3x3 相间充电导纳已并入两端母线。")
    out.append("pub fn case_ieee123_imbalance_multi() -> DistNet {")
    out.append("  let net = ieee123_imbalance_multi_base_net()")
    out.append("  with_line_charging_matrix(net, ieee123_imbalance_multi_edge_charging()).unwrap()")
    out.append("}")
    out.append("")
    OUT.write_text("\n".join(out), encoding="utf-8")
    print(f"wrote {OUT}: {len(buses)} buses, {len(edge_models)} edges, {len(d['load_models'])} loads")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
