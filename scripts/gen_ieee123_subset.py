"""Generate dist/ieee123_subset.mbt from the OpenDSS subset dump (subset.json).

Single source: docs/evidence/2026-12-16-ieee123-baseline/subset.json, written by
scripts/check_ieee123_subset.py from OpenDSS on the official IEEE 123 model with
everything outside the official-node subset {150, 150r, 149, 1} disabled.
"""

from __future__ import annotations

import json
import pathlib

ROOT = pathlib.Path(__file__).resolve().parents[1]
SRC = ROOT / "docs" / "evidence" / "2026-12-16-ieee123-baseline" / "subset.json"
OUT = ROOT / "dist" / "ieee123_subset.mbt"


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


def main() -> int:
    d = json.loads(SRC.read_text(encoding="utf-8"))
    meta = d["meta"]
    zb = float(meta["z_base_ohm"])
    length = float(meta["l115_length"])
    r = [[v * length for v in row] for row in d["l115_rmat"]]
    x = [[v * length for v in row] for row in d["l115_xmat"]]
    s_phase_kva = float(meta["s_base_kva"]) / 3.0
    load = meta["load_s1a"]
    sp = float(load["kw"]) / s_phase_kva
    sq = float(load["kvar"]) / s_phase_kva
    reg = meta["reg1a"]
    sw_len = float(meta["sw1_length"])
    sw_r = [[float(v) * sw_len for v in row] for row in d["sw1_rmat"]]
    sw_x = [[float(v) * sw_len for v in row] for row in d["sw1_xmat"]]

    out = []
    out.append("// dist/ieee123_subset.mbt — IEEE 123 官方节点子集 {150, 150r, 149, 1}（三线）。")
    out.append("//")
    out.append("// **由 scripts/gen_ieee123_subset.py 生成，不要手改。**")
    out.append("// 数据源：docs/evidence/2026-12-16-ieee123-baseline/subset.json（OpenDSS 在官方")
    out.append("// cases/ieee123/IEEE123Master.dss 上只保留该子集元素后 dump 的阻抗/负荷/结果）。")
    out.append("// 口径：官方三线模型的两侧子集对照；不是全模型，也不是四线制算例。")
    out.append("")
    out.append("///|")
    out.append("pub fn case_ieee123_subset() -> DistNet {")
    out.append("  let zero = @model.cx(0.0, 0.0)")
    out.append(f"  // sw1: 150r -> 149, length={f(sw_len)}, 3x3 RMatrix/XMatrix x length -> pu")
    out.append("  let z_sw1 = z3_symmetric(")
    out.append(f"    @model.cx({f(sw_r[0][0] / zb)}, {f(sw_x[0][0] / zb)}),")
    out.append(f"    @model.cx({f(sw_r[1][1] / zb)}, {f(sw_x[1][1] / zb)}),")
    out.append(f"    @model.cx({f(sw_r[2][2] / zb)}, {f(sw_x[2][2] / zb)}),")
    out.append(f"    @model.cx({f(sw_r[0][1] / zb)}, {f(sw_x[0][1] / zb)}),")
    out.append(f"    @model.cx({f(sw_r[0][2] / zb)}, {f(sw_x[0][2] / zb)}),")
    out.append(f"    @model.cx({f(sw_r[1][2] / zb)}, {f(sw_x[1][2] / zb)}),")
    out.append("  )")
    out.append("  // l115: 3x3 matrix from OpenDSS Lines.RMatrix()/XMatrix() (ohms) -> pu")
    out.append("  let z_l115 = z3_symmetric(")
    out.append(f"    @model.cx({f(r[0][0] / zb)}, {f(x[0][0] / zb)}),")
    out.append(f"    @model.cx({f(r[1][1] / zb)}, {f(x[1][1] / zb)}),")
    out.append(f"    @model.cx({f(r[2][2] / zb)}, {f(x[2][2] / zb)}),")
    out.append(f"    @model.cx({f(r[0][1] / zb)}, {f(x[0][1] / zb)}),")
    out.append(f"    @model.cx({f(r[0][2] / zb)}, {f(x[0][2] / zb)}),")
    out.append(f"    @model.cx({f(r[1][2] / zb)}, {f(x[1][2] / zb)}),")
    out.append("  )")
    out.append("  // reg1a: 3-phase wye-wye 5000 kVA 4.16/4.16 kV, XHL 0.001%, %LoadLoss 0.00001%")
    out.append("  let zone = match ZoneBase::new(4.16, 5000.0) {")
    out.append("    Ok(z) => z")
    out.append("    Err(_) => { v_kv: 4.16, s_kva: 5000.0 }")
    out.append("  }")
    out.append(
        "  let np = match TxNameplate::from_windings(4.16, 4.16, 5000.0, %s, 0.0, %s, 1.0) {"
        % (f(reg["pct_loadloss"]), f(reg["xhl_pct"]))
    )
    out.append("    Ok(x) => x")
    out.append(
        "    Err(_) => { v1_nom_kv: 4.16, v2_nom_kv: 4.16, s_tx_kva: 5000.0, r_pct: %s, x_pct: %s, tap: 1.0 }"
        % (f(reg["pct_loadloss"]), f(reg["xhl_pct"]))
    )
    out.append("  }")
    out.append("  let tx = match TxSpec::from_nameplate(np, zone, zone) {")
    out.append("    Ok(t) => t")
    out.append("    Err(_) => TxSpec::disabled()")
    out.append("  }")
    out.append("  let nodes = [")
    out.append("    DistNode::make(0, Phasor::zero()), // 150 (root)")
    out.append("    DistNode::make(1, Phasor::zero()), // 150r")
    out.append("    DistNode::make(2, Phasor::zero()), // 149")
    out.append(
        f"    DistNode::make(3, phasor(@model.cx({f(sp)}, {f(sq)}), zero, zero)), // 1, load S1a on phase a"
    )
    out.append("  ]")
    out.append("  let edges = [")
    out.append("    DistEdge::make_tx(0, 1, tx),")
    out.append("    DistEdge::make(1, 2, z_sw1),")
    out.append("    DistEdge::make(2, 3, z_l115),")
    out.append("  ]")
    out.append("  DistNet::make(nodes, edges, 0, Phasor::balanced(1.0, 0.0))")
    out.append("}")
    out.append("")
    OUT.write_text("\n".join(out), encoding="utf-8")
    print(f"wrote {OUT}: l115 diag r={r[0][0]:.6g} ohm, offdiag r={r[0][1]:.6g} ohm")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
