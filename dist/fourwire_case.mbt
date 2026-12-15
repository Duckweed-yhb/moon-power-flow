// dist/fourwire_case.mbt — 显式四线制算例（3 母线、4 导体、单点直接接地）。
//
// **本文件由 `scripts/gen_fourwire_case.py` 生成，不要手改。**
// 单一数据源：`docs/evidence/2026-12-16-four-wire-reference/four_wire_case.json`。
// 4x4 的构造假设（中性线自阻抗、相—中性互阻抗的来源）见同目录 README.md。
// OpenDSS 侧（`scripts/check_fourwire_opendss.py`）读的是**同一个** JSON，
// 两侧不各自写常量。

///|
pub fn case_fourwire_demo() -> Result[FwNet, String] {
  let zero = @model.cx(0.0, 0.0)
  // L1: 0 -> 1（p.u.，Z_base = 3.46112 ohm）
  let zs0 = @model.cx(0.115569526627, 0.260031434911)
  let zm0 = @model.cx(0.028892381657, 0.072230954142)
  let zmn0 = @model.cx(0.023113905325, 0.052006286982)
  let znn0 = @model.cx(0.173354289941, 0.202246671598)
  let z3_0 = z3_symmetric(zs0, zs0, zs0, zm0, zm0, zm0)
  let z4_0 = z4_full(zs0, zs0, zs0, znn0, zm0, zm0, zm0, zmn0, zmn0, zmn0)
  // L2: 1 -> 2（p.u.，Z_base = 3.46112 ohm）
  let zs1 = @model.cx(0.08667714497, 0.202246671598)
  let zm1 = @model.cx(0.023113905325, 0.057784763314)
  let zmn1 = @model.cx(0.017335428994, 0.04044933432)
  let znn1 = @model.cx(0.130015717456, 0.158908099112)
  let z3_1 = z3_symmetric(zs1, zs1, zs1, zm1, zm1, zm1)
  let z4_1 = z4_full(zs1, zs1, zs1, znn1, zm1, zm1, zm1, zmn1, zmn1, zmn1)
  let nodes = [
    DistNode::make(0, Phasor::zero()),
    DistNode::make(1, phasor(@model.cx(0.36, 0.12), zero, zero)),
    DistNode::make(
      2,
      phasor(zero, @model.cx(0.24, 0.09), @model.cx(0.15, 0.048)),
    ),
  ]
  let edges = [DistEdge::make(0, 1, z3_0), DistEdge::make(1, 2, z3_1)]
  let net = DistNet::make(nodes, edges, 0, Phasor::balanced(1.0, 0.0))
  FwNet::from_dist(net, [z4_0, z4_1], Solid)
}
