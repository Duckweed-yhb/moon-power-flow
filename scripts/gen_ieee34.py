"""Generate dist/ieee34.mbt from the official IEEE 34 Mod 2 DSS model.

The data comes from scripts/ieee34_loader.py (opendssdirect on
cases/ieee34/ieee34Mod2.dss); no numeric constants are typed by hand here.
The official DSS files are never modified.
"""

from __future__ import annotations

import math
import pathlib
import sys

try:
    sys.stdout.reconfigure(encoding="utf-8")
    sys.stderr.reconfigure(encoding="utf-8")
except Exception:
    pass

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import ieee34_loader as L  # noqa: E402

ROOT = pathlib.Path(__file__).resolve().parents[1]
OUT = ROOT / "dist" / "ieee34.mbt"


def f(v: float) -> str:
    s = repr(float(v))
    if "e" in s or "E" in s:
        mant, exp = s.lower().split("e")
        if "." not in mant:
            mant += ".0"
        return mant + "e" + str(int(exp))
    if "." not in s:
        s += ".0"
    return s


def cx(z: complex, zero: str = "zero") -> str:
    if z == 0:
        return zero
    return "@model.cx(%s, %s)" % (f(z.real), f(z.imag))


def phasor_expr(vals: list[complex], zero: str = "zero") -> str:
    if all(z == 0 for z in vals):
        return "Phasor::zero()"
    return "phasor(%s, %s, %s)" % (
        cx(vals[0], zero),
        cx(vals[1], zero),
        cx(vals[2], zero),
    )


def z3_expr(mat: list[list[complex]], zero: str = "zero") -> str:
    return "z3_symmetric(%s, %s, %s, %s, %s, %s)" % (
        cx(mat[0][0], zero),
        cx(mat[1][1], zero),
        cx(mat[2][2], zero),
        cx(mat[0][1], zero),
        cx(mat[0][2], zero),
        cx(mat[1][2], zero),
    )


def y3_expr(mat: list[list[complex]], zero: str = "zero") -> str:
    if all(z == 0 for row in mat for z in row):
        return "y3_zero()"
    return "y3_symmetric(%s, %s, %s, %s, %s, %s)" % (
        cx(mat[0][0], zero),
        cx(mat[1][1], zero),
        cx(mat[2][2], zero),
        cx(mat[0][1], zero),
        cx(mat[0][2], zero),
        cx(mat[1][2], zero),
    )


def embed_matrix(nodes: list[int], mat: list[list[complex]]) -> list[list[complex]]:
    out = [[complex(0.0, 0.0) for _ in range(3)] for _ in range(3)]
    for i, ni in enumerate(nodes):
        for j, nj in enumerate(nodes):
            out[ni - 1][nj - 1] = mat[i][j]
    return out


def switch_expr(active_nodes: list[int]) -> str:
    open_phases = [p for p in range(3) if (p + 1) not in active_nodes]
    if not open_phases:
        return "Switch::closed()"
    expr = "Switch::closed()"
    for p in open_phases:
        expr += ".open_phase(%d)" % p
    return expr


COUNT_FIELDS = [
    "buses",
    "lines",
    "transformers",
    "regulators",
    "regcontrols",
    "capacitors",
    "loads",
    "loads_wye",
    "loads_delta",
    "loads_model1",
    "loads_model2",
    "loads_model5",
    "loads_three_phase",
    "loads_single_phase",
    "regulator_banks",
    "transformer_branches",
    "network_edges",
    "line_charging_edges",
    "loads_model1_constant_power",
    "loads_model2_zip",
    "loads_model5_zip",
    "loads_zip_applied",
    "regulators_fixed_default_tap",
    "regulators_dynamic",
    "regcontrols_closed_loop",
    "source_series_impedance_modeled",
    "station_transformers_delta_wye",
    "station_transformers_wye_wye",
]


def main() -> int:
    d = L.extract_all()

    meta = d["meta"]
    counts = meta["counts"]
    partial = meta["partial"]
    bus_names = [b["name"] for b in d["buses"]]
    bus_index = {name: i for i, name in enumerate(bus_names)}
    lines = d["lines"]
    edges = d["edges"]
    tx_banks = d["tx_banks"]
    root_id = bus_index[meta["root_bus"]]

    out: list[str] = []
    out.append("// dist/ieee34.mbt — 官方 IEEE 34 节点算例（Mod 2，跨 69/24.9/4.16 kV 三电压等级）。")
    out.append("//")
    out.append("// **由 scripts/gen_ieee34.py 生成，不要手改。**")
    out.append("// 数据源：cases/ieee34/ieee34Mod2.dss（官方三线模型，56 母线 / 51 线路 /")
    out.append("// 8 台变压器（SubXF Δ-Y、XFM1 Y-Y + 6 台单相调节器合并为 2 条支路）/")
    out.append("// 6 个 RegControl / 38 条负荷 / 2 组电容），由 scripts/ieee34_loader.py")
    out.append("// 通过 opendssdirect 逐元件读取，无手工抄数。")
    out.append("// 接入项：线路 3×3 相阻抗与 CMatrix 充电、Model=2/5 的 ZIP 电压特性、")
    out.append("// Vsource 串联序阻抗、SubXF 的 Δ-Y 组别相移与零序阻断、6 路 RegControl 闭环。")
    out.append("")

    out.append("///|")
    out.append("/// 官方 IEEE 34（Mod 2）元件清单计数（由 OpenDSS 逐元件读取，缺一类即测试失败）。")
    out.append("pub struct Ieee34Counts {")
    for field in COUNT_FIELDS:
        out.append("  %s : Int32" % field)
    out.append("}")
    out.append("")
    for field in COUNT_FIELDS:
        out.append("///|")
        out.append("pub fn Ieee34Counts::%s(self : Ieee34Counts) -> Int32 {" % field)
        out.append("  self.%s" % field)
        out.append("}")
    out.append("")
    out.append("///|")
    out.append("pub fn ieee34_counts() -> Ieee34Counts {")
    out.append("  {")
    vals = {}
    for field in COUNT_FIELDS:
        if field in counts:
            vals[field] = counts[field]
        else:
            vals[field] = partial[field]
    for field in COUNT_FIELDS:
        out.append("    %s: %d," % (field, vals[field]))
    out.append("  }")
    out.append("}")
    out.append("")

    out.append("///|")
    out.append("/// 56 个官方母线名，与节点表下标一致。")
    out.append("pub fn ieee34_bus_names() -> Array[String] {")
    out.append("  [")
    for name in bus_names:
        out.append('    "%s",' % name)
    out.append("  ]")
    out.append("}")
    out.append("")
    out.append("///|")
    out.append("/// 按官方母线名找节点表下标（找不到返回 None）。")
    out.append("pub fn ieee34_bus_index(name : String) -> Int32? {")
    out.append("  let names = ieee34_bus_names()")
    out.append("  for i, n in names {")
    out.append("    if n == name {")
    out.append("      return Some(i)")
    out.append("    }")
    out.append("  }")
    out.append("  None")
    out.append("}")
    out.append("")
    out.append("///|")
    out.append("/// 51 条官方 line 元件名，与支路表前 51 条一致。")
    out.append("pub fn ieee34_line_names() -> Array[String] {")
    out.append("  [")
    for line in lines:
        out.append('    "%s",' % line["name"])
    out.append("  ]")
    out.append("}")
    out.append("")
    out.append("///|")
    out.append("/// 每条 line 的电流方向符号：+1 表示生成网支路方向与 OpenDSS Bus1->Bus2 一致，-1 相反。")
    out.append("pub fn ieee34_line_sign() -> Array[Int32] {")
    out.append("  [")
    sign_vals = [e["sign"] for e in edges if e["kind"] == "line"]
    out.append("    " + ", ".join(str(v) for v in sign_vals) + ",")
    out.append("  ]")
    out.append("}")
    out.append("")

    out.append("///|")
    out.append("fn ieee34_base_net() -> DistNet {")
    out.append("  let zero = @model.cx(0.0, 0.0)")
    out.append("  let nodes = [")
    for i, name in enumerate(bus_names):
        s = phasor_expr(d["node_s"][name])
        sh = phasor_expr(d["node_shunt"][name])
        dl = phasor_expr(d["node_delta"][name])
        z = d["node_zip"][name]
        a0, a1, a2, v0 = z
        if a0 == 1.0 and a1 == 0.0 and a2 == 0.0:
            node_expr = "DistNode::make_with_shunt_delta(%d, %s, %s, %s)" % (i, s, sh, dl)
        else:
            node_expr = (
                "DistNode::make_with_shunt_delta(%d, %s, %s, %s).with_load_zip(LoadZip::new(%s, %s, %s, %s).unwrap())"
                % (i, s, sh, dl, f(a0), f(a1), f(a2), f(v0))
            )
        out.append("    %s, // %s" % (node_expr, name))
    out.append("  ]")
    for j, b in enumerate(tx_banks):
        mat = [[complex(0.0, 0.0) for _ in range(3)] for _ in range(3)]
        for p in range(3):
            mat[p][p] = b["phase_z"][p]
        active = b["active_phases"]
        k_vals = b["phase_k"]
        scalar_ratio = k_vals[active[0] - 1] if active else 1.0
        out.append("  // %s %s -> %s active=%s taps=%s shift=%s blocked=%s" % (
            b["kind"], b["from_bus"], b["to_bus"], active, b["taps"],
            b.get("phase_shift_deg", 0.0), b.get("zero_seq_blocked", False)))
        out.append("  let tx_%d = match TxSpec::new(%s, %s) {" % (
            j, f(scalar_ratio), z3_expr(mat)))
        ok_expr = (
            "t.with_phase_ratios(phasor(@model.cx(%s, 0.0), @model.cx(%s, 0.0), @model.cx(%s, 0.0)))"
            % (f(k_vals[0]), f(k_vals[1]), f(k_vals[2]))
        )
        if b.get("phase_shift_deg", 0.0) != 0.0:
            ok_expr += ".with_phase_shift(%s)" % f(b["phase_shift_deg"])
        if b.get("zero_seq_blocked"):
            ok_expr += ".with_zero_sequence_blocked(true)"
        out.append("    Ok(t) => " + ok_expr)
        out.append("    Err(_) => TxSpec::disabled()")
        out.append("  }")
    out.append("  let edges = [")
    for ei, e in enumerate(edges):
        if e["kind"] == "line":
            line = lines[e["index"]]
            mat = embed_matrix(line["nodes"], line["z_pu"])
            sw = switch_expr(line["nodes"])
            if sw == "Switch::closed()":
                expr = "DistEdge::make(%d, %d, %s)" % (
                    bus_index[e["from_bus"]], bus_index[e["to_bus"]], z3_expr(mat))
            else:
                expr = "DistEdge::make(%d, %d, %s).with_switch(%s)" % (
                    bus_index[e["from_bus"]], bus_index[e["to_bus"]], z3_expr(mat), sw)
            out.append("    %s, // %s" % (expr, line["name"]))
        else:
            j = e["index"]
            b = tx_banks[j]
            sw = switch_expr(b["active_phases"])
            expr = "DistEdge::make_tx(%d, %d, tx_%d)" % (
                bus_index[e["from_bus"]], bus_index[e["to_bus"]], j)
            if sw != "Switch::closed()":
                expr += ".with_switch(%s)" % sw
            out.append("    %s, // %s" % (expr, b["kind"]))
    out.append("  ]")
    source = d["source"]
    angle_rad = math.radians(source["angle_deg"])
    out.append(
        "  DistNet::make(nodes, edges, %d, Phasor::balanced(%s, %s)).with_source_impedance("
        % (root_id, f(source["pu"]), f(angle_rad))
    )
    out.append("    %s," % z3_expr(source["z_pu"]))
    out.append("  )")
    out.append("}")
    out.append("")

    out.append("///|")
    out.append("/// 逐支路 3×3 线路相间充电导纳（与 edges 同序；变压器支路为零）。")
    out.append("fn ieee34_edge_charging() -> Array[Y3] {")
    out.append("  let zero = @model.cx(0.0, 0.0)")
    out.append("  [")
    for ei, e in enumerate(edges):
        if e["kind"] == "line":
            line = lines[e["index"]]
            mat = embed_matrix(line["nodes"], line["y_c_pu"])
            out.append("    %s, // %s" % (y3_expr(mat), line["name"]))
        else:
            out.append("    y3_zero(), // %s" % e["name"])
    out.append("  ]")
    out.append("}")
    out.append("")
    out.append("///|")
    out.append("/// 官方 IEEE 34（Mod 2，三线，56 母线 / 55 支路）：线路充电 CMatrix 已并入，")
    out.append("/// Model=2/5 负荷按 OpenDSS ZIP 系数随电压缩放，源串联阻抗串入根母线，")
    out.append("/// SubXF Δ-Y 组别相移与零序阻断已接入（见文件头）。")
    out.append("pub fn case_ieee34() -> DistNet {")
    out.append("  let base = ieee34_base_net()")
    out.append("  with_line_charging_matrix(base, ieee34_edge_charging()).unwrap()")
    out.append("}")
    out.append("")

    transformers_by_name = {t["name"]: t for t in d["transformers"]}
    reg_banks = d["regulator_banks"]
    out.append("///|")
    out.append("/// IEEE 34 6 个 RegControl 的闭环参数：PT/CT/R/X/Vreg/Band/winding/")
    out.append("/// 档距/上下限/延时全部取自 opendssdirect；初始档位取加载时的 tap_number。")
    out.append("pub fn ieee34_regcontrol_specs() -> Array[RegControlSpec] {")
    out.append("  [")
    for rc in d["regcontrols"]:
        tr_name = rc["transformer"]
        tr = transformers_by_name[tr_name]
        bank_idx = next(
            i for i, b in enumerate(reg_banks) if tr_name in b["units"]
        )
        edge_idx = len(lines) + bank_idx
        phases = [int(n) - 1 for n in tr["nodes"]]
        phase_expr = "[" + ", ".join(str(p) for p in phases) + "]"
        comp_expr = "LdcCompensator::new(%s, %s, 5.0, %s, %s, %s, %s, %d, %d, %d).unwrap()" % (
            f(rc["ptratio"]),
            f(rc["ctprim"]),
            f(rc["r"]),
            f(rc["x"]),
            f(rc["vreg"]),
            f(rc["band"]),
            int(rc["tap_number"]),
            int(tr["tap_min"]),
            int(tr["tap_max"]),
        )
        out.append(
            '    RegControlSpec::new("%s", %d, %s, %d, %s, %s).unwrap().with_delay_seconds(%s, %s),'
            % (
                rc["name"],
                edge_idx,
                phase_expr,
                int(rc["winding"]),
                f(tr["tap_step"]),
                comp_expr,
                f(rc["delay"]),
                f(rc["tap_delay"]),
            )
        )
    out.append("  ]")
    out.append("}")
    out.append("")
    out.append("///|")
    out.append("/// IEEE 34 加 RegControl 闭环（稳态抽头步进）：返回最终网络、最终潮流解、")
    out.append("/// 每个控制器最终档位与入带/终止状态。")
    out.append("pub fn case_ieee34_regulated(")
    out.append("  max_control_steps : Int32,")
    out.append(") -> Result[RegControlRun, RegControlErr] {")
    out.append("  let base = case_ieee34()")
    out.append("  let topo = match build_topology(base) {")
    out.append("    Ok(t) => t")
    out.append("    Err(e) => return Err(RegControlErr::Control(e.describe()))")
    out.append("  }")
    out.append("  let zone = match ZoneBase::new(24.9, 5000.0) {")
    out.append("    Ok(z) => z")
    out.append("    Err(e) => return Err(RegControlErr::Control(e))")
    out.append("  }")
    out.append("  run_regcontrol_opendss_static(")
    out.append("    base,")
    out.append("    topo,")
    out.append("    ieee34_regcontrol_specs(),")
    out.append("    zone,")
    out.append("    1.0e-10,")
    out.append("    300,")
    out.append("    max_control_steps,")
    out.append("  )")
    out.append("}")
    out.append("")

    OUT.write_text("\n".join(out), encoding="utf-8")
    print(f"wrote {OUT}: {len(out)} lines")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
