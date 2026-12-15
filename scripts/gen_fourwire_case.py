"""Generate dist/fourwire_case.mbt from the single-source JSON case file.

The 4x4 R/X matrices live in
``docs/evidence/2026-12-16-four-wire-reference/four_wire_case.json`` and are read from
there by BOTH sides: this generator turns them into the MoonBit case, and
``scripts/check_fourwire_opendss.py`` feeds the very same file to OpenDSS. There is no
second copy of the numbers anywhere.
"""

from __future__ import annotations

import json
import pathlib

ROOT = pathlib.Path(__file__).resolve().parents[1]
CASE = ROOT / "docs" / "evidence" / "2026-12-16-four-wire-reference" / "four_wire_case.json"
OUT = ROOT / "dist" / "fourwire_case.mbt"
PHASES = {"a": 0, "b": 1, "c": 2}


def fmt(value: float) -> str:
    return repr(round(float(value), 12))


def main() -> int:
    case = json.loads(CASE.read_text(encoding="utf-8"))
    s_kva = float(case["base"]["s_kva"])
    v_ll = float(case["base"]["v_ll_kv"])
    z_base = v_ll * v_ll / (s_kva / 1000.0)  # ohm, LL^2 / MVA
    s_phase_kva = s_kva / 3.0

    lines = []
    for line in case["lines"]:
        r = line["r_ohm"]
        x = line["x_ohm"]
        lines.append(
            {
                "name": line["name"],
                "from": int(line["from"]),
                "to": int(line["to"]),
                "zs": (r[0][0] / z_base, x[0][0] / z_base),
                "zm": (r[0][1] / z_base, x[0][1] / z_base),
                "zmn": (r[0][3] / z_base, x[0][3] / z_base),
                "znn": (r[3][3] / z_base, x[3][3] / z_base),
            }
        )

    loads = {0: [None, None, None], 1: [None, None, None], 2: [None, None, None]}
    for load in case["loads"]:
        bus = int(load["bus"])
        idx = PHASES[load["phase"]]
        p = float(load["p_kw"]) / s_phase_kva
        q = float(load["q_kvar"]) / s_phase_kva
        loads.setdefault(bus, [None, None, None])[idx] = (p, q)

    def cx(pair):
        return f"@model.cx({fmt(pair[0])}, {fmt(pair[1])})"

    out = []
    out.append(
        "// dist/fourwire_case.mbt — 显式四线制算例（3 母线、4 导体、单点直接接地）。\n"
        "//\n"
        "// **本文件由 `scripts/gen_fourwire_case.py` 生成，不要手改。**\n"
        "// 单一数据源：`docs/evidence/2026-12-16-four-wire-reference/four_wire_case.json`。\n"
        "// 4x4 的构造假设（中性线自阻抗、相—中性互阻抗的来源）见同目录 README.md。\n"
        "// OpenDSS 侧（`scripts/check_fourwire_opendss.py`）读的是**同一个** JSON，\n"
        "// 两侧不各自写常量。\n"
    )
    out.append("///|")
    out.append("pub fn case_fourwire_demo() -> Result[FwNet, String] {")
    out.append(f"  let zero = @model.cx(0.0, 0.0)")
    for k, line in enumerate(lines):
        out.append(f"  // {line['name']}: {line['from']} -> {line['to']}（p.u.，Z_base = {fmt(z_base)} ohm）")
        out.append(f"  let zs{k} = {cx(line['zs'])}")
        out.append(f"  let zm{k} = {cx(line['zm'])}")
        out.append(f"  let zmn{k} = {cx(line['zmn'])}")
        out.append(f"  let znn{k} = {cx(line['znn'])}")
        out.append(
            f"  let z3_{k} = z3_symmetric(zs{k}, zs{k}, zs{k}, zm{k}, zm{k}, zm{k})"
        )
        out.append(
            f"  let z4_{k} = z4_full(zs{k}, zs{k}, zs{k}, znn{k}, zm{k}, zm{k}, zm{k}, zmn{k}, zmn{k}, zmn{k})"
        )
    nodes = []
    for bus in sorted(loads):
        parts = []
        for slot in loads[bus]:
            if slot is None:
                parts.append("zero")
            else:
                parts.append(f"@model.cx({fmt(slot[0])}, {fmt(slot[1])})")
        if bus == 0:
            nodes.append(f"    DistNode::make(0, Phasor::zero()),")
        else:
            nodes.append(
                f"    DistNode::make({bus}, phasor({parts[0]}, {parts[1]}, {parts[2]})),"
            )
    out.append("  let nodes = [")
    out.extend(nodes)
    out.append("  ]")
    edge_strs = ", ".join(f"DistEdge::make({l['from']}, {l['to']}, z3_{k})" for k, l in enumerate(lines))
    out.append(f"  let edges = [{edge_strs}]")
    out.append("  let net = DistNet::make(nodes, edges, 0, Phasor::balanced(1.0, 0.0))")
    z4s = ", ".join(f"z4_{k}" for k in range(len(lines)))
    out.append(f"  FwNet::from_dist(net, [{z4s}], Solid)")
    out.append("}")
    out.append("")
    OUT.write_text("\n".join(out), encoding="utf-8")
    print(f"wrote {OUT} ({len(out)} lines)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
