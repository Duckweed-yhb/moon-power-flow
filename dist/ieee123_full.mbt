// dist/ieee123_full.mbt — 官方 IEEE 123 全模型（M1b 阶段 1 载入 + 自洽求解基线）。
//
// **由 scripts/gen_ieee123_full.py 生成，不要手改。**
// 数据源：cases/ieee123/IEEE123Master.dss（官方三线模型，132 母线 / 126 线路
// 含 8 开关 / 8 台变压器（7 台调节器 + XFM1）/ 7 个 RegControl / 91 条负荷 / 4 组电容），
// 由 scripts/ieee123_full_loader.py 通过 opendssdirect 逐元件读取，无手工抄数。
// 口径：三线模型；不是四线制；M1b 阶段 1 只要求载入正确 + 自洽收敛 + 计数一致。
// 部分接入（详见 docs/evidence/2026-12-18-ieee123-zip-source/README.md）：
//  - 调节器 7/7 作为 4 条合并变压器支路载入；RegControl 闭环 7/7（dist/regcontrol.mbt，
//    PT/CT/R/X/Vreg/Band/winding 取自 opendssdirect，按当前档位步进求解至入带或顶限位）；
//  - 负荷 91/91 载入（Wye 84 经 s，Delta 7 经 s_delta）；Model=1 59 条恒功率，
//    Model=2 17 条 + Model=5 15 条按 OpenDSS 报告的 Model/ZipV 系数接入
//    S(V)=S0·(a0+a1·|V|/v0+a2·(|V|/v0)²)，ZIP 电压敏感 32/32 已接入；
//  - XFM1 1/1 载入为 Δ-Δ 接线变压器支路，零序阻断 1/1（Δ 侧无零序通路）；
//  - 源串联阻抗（Vsource R1/X1/R0/X0）已按序阻抗公式折算并串入根母线，
//    根母线 150 电压由 E_source - Z_source·I_source 求得，不再是理想 1.0 p.u.；
//  - 线路 CMatrix 3×3 相间充电已并入（126 条 line 元件，其中 118 条非零）。

///|
/// 官方 IEEE 123 全模型元件清单计数（由 OpenDSS 逐元件读取，缺一类即测试失败）。
pub struct Ieee123FullCounts {
  buses : Int32
  line_elements : Int32
  linecode_lines : Int32
  switches : Int32
  transformers : Int32
  regulators : Int32
  regcontrols : Int32
  xfm1 : Int32
  loads : Int32
  loads_wye : Int32
  loads_delta : Int32
  loads_model1 : Int32
  loads_model2 : Int32
  loads_model5 : Int32
  loads_three_phase : Int32
  loads_single_phase : Int32
  capacitors : Int32
  regulator_branches : Int32
  transformer_branches : Int32
  network_edges : Int32
  line_charging_edges : Int32
  regulators_fixed_default_tap : Int32
  regulators_dynamic : Int32
  regcontrols_closed_loop : Int32
  loads_model1_constant_power : Int32
  loads_model2_zip : Int32
  loads_model5_zip : Int32
  loads_zip_applied : Int32
  xfm1_delta_delta_modeled : Int32
  source_series_impedance_modeled : Int32
}

///|
pub fn Ieee123FullCounts::buses(self : Ieee123FullCounts) -> Int32 {
  self.buses
}

///|
pub fn Ieee123FullCounts::line_elements(self : Ieee123FullCounts) -> Int32 {
  self.line_elements
}

///|
pub fn Ieee123FullCounts::linecode_lines(self : Ieee123FullCounts) -> Int32 {
  self.linecode_lines
}

///|
pub fn Ieee123FullCounts::switches(self : Ieee123FullCounts) -> Int32 {
  self.switches
}

///|
pub fn Ieee123FullCounts::transformers(self : Ieee123FullCounts) -> Int32 {
  self.transformers
}

///|
pub fn Ieee123FullCounts::regulators(self : Ieee123FullCounts) -> Int32 {
  self.regulators
}

///|
pub fn Ieee123FullCounts::regcontrols(self : Ieee123FullCounts) -> Int32 {
  self.regcontrols
}

///|
pub fn Ieee123FullCounts::xfm1(self : Ieee123FullCounts) -> Int32 {
  self.xfm1
}

///|
pub fn Ieee123FullCounts::loads(self : Ieee123FullCounts) -> Int32 {
  self.loads
}

///|
pub fn Ieee123FullCounts::loads_wye(self : Ieee123FullCounts) -> Int32 {
  self.loads_wye
}

///|
pub fn Ieee123FullCounts::loads_delta(self : Ieee123FullCounts) -> Int32 {
  self.loads_delta
}

///|
pub fn Ieee123FullCounts::loads_model1(self : Ieee123FullCounts) -> Int32 {
  self.loads_model1
}

///|
pub fn Ieee123FullCounts::loads_model2(self : Ieee123FullCounts) -> Int32 {
  self.loads_model2
}

///|
pub fn Ieee123FullCounts::loads_model5(self : Ieee123FullCounts) -> Int32 {
  self.loads_model5
}

///|
pub fn Ieee123FullCounts::loads_three_phase(self : Ieee123FullCounts) -> Int32 {
  self.loads_three_phase
}

///|
pub fn Ieee123FullCounts::loads_single_phase(self : Ieee123FullCounts) -> Int32 {
  self.loads_single_phase
}

///|
pub fn Ieee123FullCounts::capacitors(self : Ieee123FullCounts) -> Int32 {
  self.capacitors
}

///|
pub fn Ieee123FullCounts::regulator_branches(self : Ieee123FullCounts) -> Int32 {
  self.regulator_branches
}

///|
pub fn Ieee123FullCounts::transformer_branches(
  self : Ieee123FullCounts,
) -> Int32 {
  self.transformer_branches
}

///|
pub fn Ieee123FullCounts::network_edges(self : Ieee123FullCounts) -> Int32 {
  self.network_edges
}

///|
pub fn Ieee123FullCounts::line_charging_edges(
  self : Ieee123FullCounts,
) -> Int32 {
  self.line_charging_edges
}

///|
pub fn Ieee123FullCounts::regulators_fixed_default_tap(
  self : Ieee123FullCounts,
) -> Int32 {
  self.regulators_fixed_default_tap
}

///|
pub fn Ieee123FullCounts::regulators_dynamic(self : Ieee123FullCounts) -> Int32 {
  self.regulators_dynamic
}

///|
pub fn Ieee123FullCounts::regcontrols_closed_loop(
  self : Ieee123FullCounts,
) -> Int32 {
  self.regcontrols_closed_loop
}

///|
pub fn Ieee123FullCounts::loads_model1_constant_power(
  self : Ieee123FullCounts,
) -> Int32 {
  self.loads_model1_constant_power
}

///|
pub fn Ieee123FullCounts::loads_model2_zip(self : Ieee123FullCounts) -> Int32 {
  self.loads_model2_zip
}

///|
pub fn Ieee123FullCounts::loads_model5_zip(self : Ieee123FullCounts) -> Int32 {
  self.loads_model5_zip
}

///|
pub fn Ieee123FullCounts::loads_zip_applied(self : Ieee123FullCounts) -> Int32 {
  self.loads_zip_applied
}

///|
pub fn Ieee123FullCounts::xfm1_delta_delta_modeled(
  self : Ieee123FullCounts,
) -> Int32 {
  self.xfm1_delta_delta_modeled
}

///|
pub fn Ieee123FullCounts::source_series_impedance_modeled(
  self : Ieee123FullCounts,
) -> Int32 {
  self.source_series_impedance_modeled
}

///|
pub fn ieee123_full_counts() -> Ieee123FullCounts {
  {
    buses: 132,
    line_elements: 126,
    linecode_lines: 118,
    switches: 8,
    transformers: 8,
    regulators: 7,
    regcontrols: 7,
    xfm1: 1,
    loads: 91,
    loads_wye: 84,
    loads_delta: 7,
    loads_model1: 59,
    loads_model2: 17,
    loads_model5: 15,
    loads_three_phase: 2,
    loads_single_phase: 89,
    capacitors: 4,
    regulator_branches: 4,
    transformer_branches: 5,
    network_edges: 131,
    line_charging_edges: 126,
    regulators_fixed_default_tap: 0,
    regulators_dynamic: 7,
    regcontrols_closed_loop: 7,
    loads_model1_constant_power: 59,
    loads_model2_zip: 17,
    loads_model5_zip: 15,
    loads_zip_applied: 32,
    xfm1_delta_delta_modeled: 1,
    source_series_impedance_modeled: 1,
  }
}

///|
/// 132 个官方母线名，与节点表下标一致。
pub fn ieee123_full_bus_names() -> Array[String] {
  [
    "1", "10", "100", "101", "102", "103", "104", "105", "106", "107", "108", "109",
    "11", "110", "111", "112", "113", "114", "12", "13", "135", "14", "149", "15",
    "150", "150r", "151", "152", "16", "160", "160r", "17", "18", "19", "197", "2",
    "20", "21", "22", "23", "24", "25", "250", "25r", "26", "27", "28", "29", "3",
    "30", "300", "300_open", "31", "32", "33", "34", "35", "36", "37", "38", "39",
    "4", "40", "41", "42", "43", "44", "45", "450", "46", "47", "48", "49", "5",
    "50", "51", "52", "53", "54", "55", "56", "57", "58", "59", "6", "60", "61",
    "610", "61s", "62", "63", "64", "65", "66", "67", "68", "69", "7", "70", "71",
    "72", "73", "74", "75", "76", "77", "78", "79", "8", "80", "81", "82", "83",
    "84", "85", "86", "87", "88", "89", "9", "90", "91", "92", "93", "94", "94_open",
    "95", "96", "97", "98", "99", "9r",
  ]
}

///|
/// 按官方母线名找节点表下标（找不到返回 None）。
pub fn ieee123_full_bus_index(name : String) -> Int32? {
  let names = ieee123_full_bus_names()
  for i, n in names {
    if n == name {
      return Some(i)
    }
  }
  None
}

///|
/// 126 条官方 line 元件名（含 8 个开关 sw1..sw8），与支路表前 126 条一致。
pub fn ieee123_full_line_names() -> Array[String] {
  [
    "l1", "l10", "l100", "l101", "l102", "l103", "l104", "l105", "l106", "l107",
    "l108", "l109", "l11", "l110", "l111", "l112", "l113", "l114", "l115", "l116",
    "l117", "l118", "l12", "l13", "l14", "l15", "l16", "l17", "l18", "l19", "l2",
    "l20", "l21", "l22", "l23", "l24", "l25", "l26", "l27", "l28", "l29", "l3", "l30",
    "l31", "l32", "l33", "l34", "l35", "l36", "l37", "l38", "l39", "l4", "l40", "l41",
    "l42", "l43", "l44", "l45", "l46", "l47", "l48", "l49", "l5", "l50", "l51", "l52",
    "l53", "l54", "l55", "l56", "l57", "l58", "l59", "l6", "l60", "l61", "l62", "l63",
    "l64", "l65", "l66", "l67", "l68", "l69", "l7", "l70", "l71", "l72", "l73", "l74",
    "l75", "l76", "l77", "l78", "l79", "l8", "l80", "l81", "l82", "l83", "l84", "l85",
    "l86", "l87", "l88", "l89", "l9", "l90", "l91", "l92", "l93", "l94", "l95", "l96",
    "l97", "l98", "l99", "sw1", "sw2", "sw3", "sw4", "sw5", "sw6", "sw7", "sw8",
  ]
}

///|
/// 每条 line 的电流方向符号：+1 表示生成网支路方向与 OpenDSS Bus1->Bus2 一致，-1 相反。
pub fn ieee123_full_line_sign() -> Array[Int32] {
  [
    1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1,
    1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1,
    1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1,
    1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1,
    1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1,
  ]
}

///|
fn ieee123_full_base_net() -> DistNet {
  let zero = @model.cx(0.0, 0.0)
  let nodes = [
    DistNode::make_with_shunt_delta(
      0,
      phasor(@model.cx(0.024, 0.012), zero, zero),
      Phasor::zero(),
      Phasor::zero(),
    ), // 1
    DistNode::make_with_shunt_delta(
      1,
      phasor(@model.cx(0.012, 0.006), zero, zero),
      Phasor::zero(),
      Phasor::zero(),
    ).with_load_zip(LoadZip::new(0.0, 1.0, 0.0, 0.9992600812897368).unwrap()), // 10
    DistNode::make_with_shunt_delta(
      2,
      phasor(zero, zero, @model.cx(0.024, 0.012)),
      Phasor::zero(),
      Phasor::zero(),
    ).with_load_zip(LoadZip::new(0.0, 0.0, 1.0, 0.9992600812897368).unwrap()), // 100
    DistNode::make_with_shunt_delta(
      3,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 101
    DistNode::make_with_shunt_delta(
      4,
      phasor(zero, zero, @model.cx(0.012, 0.006)),
      Phasor::zero(),
      Phasor::zero(),
    ), // 102
    DistNode::make_with_shunt_delta(
      5,
      phasor(zero, zero, @model.cx(0.024, 0.012)),
      Phasor::zero(),
      Phasor::zero(),
    ), // 103
    DistNode::make_with_shunt_delta(
      6,
      phasor(zero, zero, @model.cx(0.024, 0.012)),
      Phasor::zero(),
      Phasor::zero(),
    ), // 104
    DistNode::make_with_shunt_delta(
      7,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 105
    DistNode::make_with_shunt_delta(
      8,
      phasor(zero, @model.cx(0.024, 0.012), zero),
      Phasor::zero(),
      Phasor::zero(),
    ), // 106
    DistNode::make_with_shunt_delta(
      9,
      phasor(zero, @model.cx(0.024, 0.012), zero),
      Phasor::zero(),
      Phasor::zero(),
    ), // 107
    DistNode::make_with_shunt_delta(
      10,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 108
    DistNode::make_with_shunt_delta(
      11,
      phasor(@model.cx(0.024, 0.012), zero, zero),
      Phasor::zero(),
      Phasor::zero(),
    ), // 109
    DistNode::make_with_shunt_delta(
      12,
      phasor(@model.cx(0.024, 0.012), zero, zero),
      Phasor::zero(),
      Phasor::zero(),
    ).with_load_zip(LoadZip::new(0.0, 0.0, 1.0, 0.9992600812897368).unwrap()), // 11
    DistNode::make_with_shunt_delta(
      13,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 110
    DistNode::make_with_shunt_delta(
      14,
      phasor(@model.cx(0.012, 0.006), zero, zero),
      Phasor::zero(),
      Phasor::zero(),
    ), // 111
    DistNode::make_with_shunt_delta(
      15,
      phasor(@model.cx(0.012, 0.006), zero, zero),
      Phasor::zero(),
      Phasor::zero(),
    ).with_load_zip(LoadZip::new(0.0, 1.0, 0.0, 0.9992600812897368).unwrap()), // 112
    DistNode::make_with_shunt_delta(
      16,
      phasor(@model.cx(0.024, 0.012), zero, zero),
      Phasor::zero(),
      Phasor::zero(),
    ).with_load_zip(LoadZip::new(0.0, 0.0, 1.0, 0.9992600812897368).unwrap()), // 113
    DistNode::make_with_shunt_delta(
      17,
      phasor(@model.cx(0.012, 0.006), zero, zero),
      Phasor::zero(),
      Phasor::zero(),
    ), // 114
    DistNode::make_with_shunt_delta(
      18,
      phasor(zero, @model.cx(0.012, 0.006), zero),
      Phasor::zero(),
      Phasor::zero(),
    ), // 12
    DistNode::make_with_shunt_delta(
      19,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 13
    DistNode::make_with_shunt_delta(
      20,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 135
    DistNode::make_with_shunt_delta(
      21,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 14
    DistNode::make_with_shunt_delta(
      22,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 149
    DistNode::make_with_shunt_delta(
      23,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 15
    DistNode::make_with_shunt_delta(
      24,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 150
    DistNode::make_with_shunt_delta(
      25,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 150r
    DistNode::make_with_shunt_delta(
      26,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 151
    DistNode::make_with_shunt_delta(
      27,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 152
    DistNode::make_with_shunt_delta(
      28,
      phasor(zero, zero, @model.cx(0.024, 0.012)),
      Phasor::zero(),
      Phasor::zero(),
    ), // 16
    DistNode::make_with_shunt_delta(
      29,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 160
    DistNode::make_with_shunt_delta(
      30,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 160r
    DistNode::make_with_shunt_delta(
      31,
      phasor(zero, zero, @model.cx(0.012, 0.006)),
      Phasor::zero(),
      Phasor::zero(),
    ), // 17
    DistNode::make_with_shunt_delta(
      32,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 18
    DistNode::make_with_shunt_delta(
      33,
      phasor(@model.cx(0.024, 0.012), zero, zero),
      Phasor::zero(),
      Phasor::zero(),
    ), // 19
    DistNode::make_with_shunt_delta(
      34,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 197
    DistNode::make_with_shunt_delta(
      35,
      phasor(zero, @model.cx(0.012, 0.006), zero),
      Phasor::zero(),
      Phasor::zero(),
    ), // 2
    DistNode::make_with_shunt_delta(
      36,
      phasor(@model.cx(0.024, 0.012), zero, zero),
      Phasor::zero(),
      Phasor::zero(),
    ).with_load_zip(LoadZip::new(0.0, 1.0, 0.0, 0.9992600812897368).unwrap()), // 20
    DistNode::make_with_shunt_delta(
      37,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 21
    DistNode::make_with_shunt_delta(
      38,
      phasor(zero, @model.cx(0.024, 0.012), zero),
      Phasor::zero(),
      Phasor::zero(),
    ).with_load_zip(LoadZip::new(0.0, 0.0, 1.0, 0.9992600812897368).unwrap()), // 22
    DistNode::make_with_shunt_delta(
      39,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 23
    DistNode::make_with_shunt_delta(
      40,
      phasor(zero, zero, @model.cx(0.024, 0.012)),
      Phasor::zero(),
      Phasor::zero(),
    ), // 24
    DistNode::make_with_shunt_delta(
      41,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 25
    DistNode::make_with_shunt_delta(
      42,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 250
    DistNode::make_with_shunt_delta(
      43,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 25r
    DistNode::make_with_shunt_delta(
      44,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 26
    DistNode::make_with_shunt_delta(
      45,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 27
    DistNode::make_with_shunt_delta(
      46,
      phasor(@model.cx(0.024, 0.012), zero, zero),
      Phasor::zero(),
      Phasor::zero(),
    ).with_load_zip(LoadZip::new(0.0, 1.0, 0.0, 0.9992600812897368).unwrap()), // 28
    DistNode::make_with_shunt_delta(
      47,
      phasor(@model.cx(0.024, 0.012), zero, zero),
      Phasor::zero(),
      Phasor::zero(),
    ).with_load_zip(LoadZip::new(0.0, 0.0, 1.0, 0.9992600812897368).unwrap()), // 29
    DistNode::make_with_shunt_delta(
      48,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 3
    DistNode::make_with_shunt_delta(
      49,
      phasor(zero, zero, @model.cx(0.024, 0.012)),
      Phasor::zero(),
      Phasor::zero(),
    ), // 30
    DistNode::make_with_shunt_delta(
      50,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 300
    DistNode::make_with_shunt_delta(
      51,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 300_open
    DistNode::make_with_shunt_delta(
      52,
      phasor(zero, zero, @model.cx(0.012, 0.006)),
      Phasor::zero(),
      Phasor::zero(),
    ), // 31
    DistNode::make_with_shunt_delta(
      53,
      phasor(zero, zero, @model.cx(0.012, 0.006)),
      Phasor::zero(),
      Phasor::zero(),
    ), // 32
    DistNode::make_with_shunt_delta(
      54,
      phasor(@model.cx(0.024, 0.012), zero, zero),
      Phasor::zero(),
      Phasor::zero(),
    ).with_load_zip(LoadZip::new(0.0, 1.0, 0.0, 0.9992600812897368).unwrap()), // 33
    DistNode::make_with_shunt_delta(
      55,
      phasor(zero, zero, @model.cx(0.024, 0.012)),
      Phasor::zero(),
      Phasor::zero(),
    ).with_load_zip(LoadZip::new(0.0, 0.0, 1.0, 0.9992600812897368).unwrap()), // 34
    DistNode::make_with_shunt_delta(
      56,
      Phasor::zero(),
      Phasor::zero(),
      phasor(@model.cx(0.024, 0.012), zero, zero),
    ), // 35
    DistNode::make_with_shunt_delta(
      57,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 36
    DistNode::make_with_shunt_delta(
      58,
      phasor(@model.cx(0.024, 0.012), zero, zero),
      Phasor::zero(),
      Phasor::zero(),
    ).with_load_zip(LoadZip::new(0.0, 0.0, 1.0, 0.9992600812897368).unwrap()), // 37
    DistNode::make_with_shunt_delta(
      59,
      phasor(zero, @model.cx(0.012, 0.006), zero),
      Phasor::zero(),
      Phasor::zero(),
    ).with_load_zip(LoadZip::new(0.0, 1.0, 0.0, 0.9992600812897368).unwrap()), // 38
    DistNode::make_with_shunt_delta(
      60,
      phasor(zero, @model.cx(0.012, 0.006), zero),
      Phasor::zero(),
      Phasor::zero(),
    ), // 39
    DistNode::make_with_shunt_delta(
      61,
      phasor(zero, zero, @model.cx(0.024, 0.012)),
      Phasor::zero(),
      Phasor::zero(),
    ), // 4
    DistNode::make_with_shunt_delta(
      62,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 40
    DistNode::make_with_shunt_delta(
      63,
      phasor(zero, zero, @model.cx(0.012, 0.006)),
      Phasor::zero(),
      Phasor::zero(),
    ), // 41
    DistNode::make_with_shunt_delta(
      64,
      phasor(@model.cx(0.012, 0.006), zero, zero),
      Phasor::zero(),
      Phasor::zero(),
    ), // 42
    DistNode::make_with_shunt_delta(
      65,
      phasor(zero, @model.cx(0.024, 0.012), zero),
      Phasor::zero(),
      Phasor::zero(),
    ).with_load_zip(LoadZip::new(0.0, 0.0, 1.0, 0.9992600812897368).unwrap()), // 43
    DistNode::make_with_shunt_delta(
      66,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 44
    DistNode::make_with_shunt_delta(
      67,
      phasor(@model.cx(0.012, 0.006), zero, zero),
      Phasor::zero(),
      Phasor::zero(),
    ).with_load_zip(LoadZip::new(0.0, 1.0, 0.0, 0.9992600812897368).unwrap()), // 45
    DistNode::make_with_shunt_delta(
      68,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 450
    DistNode::make_with_shunt_delta(
      69,
      phasor(@model.cx(0.012, 0.006), zero, zero),
      Phasor::zero(),
      Phasor::zero(),
    ), // 46
    DistNode::make_with_shunt_delta(
      70,
      phasor(
        @model.cx(0.021, 0.015),
        @model.cx(0.021, 0.015),
        @model.cx(0.021, 0.015),
      ),
      Phasor::zero(),
      Phasor::zero(),
    ).with_load_zip(LoadZip::new(0.0, 1.0, 0.0, 1.0).unwrap()), // 47
    DistNode::make_with_shunt_delta(
      71,
      phasor(
        @model.cx(0.042, 0.03),
        @model.cx(0.042, 0.03),
        @model.cx(0.042, 0.03),
      ),
      Phasor::zero(),
      Phasor::zero(),
    ).with_load_zip(LoadZip::new(0.0, 0.0, 1.0, 1.0).unwrap()), // 48
    DistNode::make_with_shunt_delta(
      72,
      phasor(
        @model.cx(0.021, 0.015),
        @model.cx(0.042, 0.03),
        @model.cx(0.021, 0.012),
      ),
      Phasor::zero(),
      Phasor::zero(),
    ), // 49
    DistNode::make_with_shunt_delta(
      73,
      phasor(zero, zero, @model.cx(0.012, 0.006)),
      Phasor::zero(),
      Phasor::zero(),
    ).with_load_zip(LoadZip::new(0.0, 1.0, 0.0, 0.9992600812897368).unwrap()), // 5
    DistNode::make_with_shunt_delta(
      74,
      phasor(zero, zero, @model.cx(0.024, 0.012)),
      Phasor::zero(),
      Phasor::zero(),
    ), // 50
    DistNode::make_with_shunt_delta(
      75,
      phasor(@model.cx(0.012, 0.006), zero, zero),
      Phasor::zero(),
      Phasor::zero(),
    ), // 51
    DistNode::make_with_shunt_delta(
      76,
      phasor(@model.cx(0.024, 0.012), zero, zero),
      Phasor::zero(),
      Phasor::zero(),
    ), // 52
    DistNode::make_with_shunt_delta(
      77,
      phasor(@model.cx(0.024, 0.012), zero, zero),
      Phasor::zero(),
      Phasor::zero(),
    ), // 53
    DistNode::make_with_shunt_delta(
      78,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 54
    DistNode::make_with_shunt_delta(
      79,
      phasor(@model.cx(0.012, 0.006), zero, zero),
      Phasor::zero(),
      Phasor::zero(),
    ).with_load_zip(LoadZip::new(0.0, 0.0, 1.0, 0.9992600812897368).unwrap()), // 55
    DistNode::make_with_shunt_delta(
      80,
      phasor(zero, @model.cx(0.012, 0.006), zero),
      Phasor::zero(),
      Phasor::zero(),
    ), // 56
    DistNode::make_with_shunt_delta(
      81,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 57
    DistNode::make_with_shunt_delta(
      82,
      phasor(zero, @model.cx(0.012, 0.006), zero),
      Phasor::zero(),
      Phasor::zero(),
    ).with_load_zip(LoadZip::new(0.0, 1.0, 0.0, 0.9992600812897368).unwrap()), // 58
    DistNode::make_with_shunt_delta(
      83,
      phasor(zero, @model.cx(0.012, 0.006), zero),
      Phasor::zero(),
      Phasor::zero(),
    ), // 59
    DistNode::make_with_shunt_delta(
      84,
      phasor(zero, zero, @model.cx(0.024, 0.012)),
      Phasor::zero(),
      Phasor::zero(),
    ).with_load_zip(LoadZip::new(0.0, 0.0, 1.0, 0.9992600812897368).unwrap()), // 6
    DistNode::make_with_shunt_delta(
      85,
      phasor(@model.cx(0.012, 0.006), zero, zero),
      Phasor::zero(),
      Phasor::zero(),
    ), // 60
    DistNode::make_with_shunt_delta(
      86,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 61
    DistNode::make_with_shunt_delta(
      87,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 610
    DistNode::make_with_shunt_delta(
      88,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 61s
    DistNode::make_with_shunt_delta(
      89,
      phasor(zero, zero, @model.cx(0.024, 0.012)),
      Phasor::zero(),
      Phasor::zero(),
    ).with_load_zip(LoadZip::new(0.0, 0.0, 1.0, 0.9992600812897368).unwrap()), // 62
    DistNode::make_with_shunt_delta(
      90,
      phasor(@model.cx(0.024, 0.012), zero, zero),
      Phasor::zero(),
      Phasor::zero(),
    ), // 63
    DistNode::make_with_shunt_delta(
      91,
      phasor(zero, @model.cx(0.045, 0.021), zero),
      Phasor::zero(),
      Phasor::zero(),
    ).with_load_zip(LoadZip::new(0.0, 1.0, 0.0, 0.9992600812897368).unwrap()), // 64
    DistNode::make_with_shunt_delta(
      92,
      Phasor::zero(),
      Phasor::zero(),
      phasor(
        @model.cx(0.021, 0.015),
        @model.cx(0.021, 0.015),
        @model.cx(0.042, 0.03),
      ),
    ).with_load_zip(LoadZip::new(0.0, 0.0, 1.0, 1.7320508075688772).unwrap()), // 65
    DistNode::make_with_shunt_delta(
      93,
      phasor(zero, zero, @model.cx(0.045, 0.021)),
      Phasor::zero(),
      Phasor::zero(),
    ), // 66
    DistNode::make_with_shunt_delta(
      94,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 67
    DistNode::make_with_shunt_delta(
      95,
      phasor(@model.cx(0.012, 0.006), zero, zero),
      Phasor::zero(),
      Phasor::zero(),
    ), // 68
    DistNode::make_with_shunt_delta(
      96,
      phasor(@model.cx(0.024, 0.012), zero, zero),
      Phasor::zero(),
      Phasor::zero(),
    ), // 69
    DistNode::make_with_shunt_delta(
      97,
      phasor(@model.cx(0.012, 0.006), zero, zero),
      Phasor::zero(),
      Phasor::zero(),
    ), // 7
    DistNode::make_with_shunt_delta(
      98,
      phasor(@model.cx(0.012, 0.006), zero, zero),
      Phasor::zero(),
      Phasor::zero(),
    ), // 70
    DistNode::make_with_shunt_delta(
      99,
      phasor(@model.cx(0.024, 0.012), zero, zero),
      Phasor::zero(),
      Phasor::zero(),
    ), // 71
    DistNode::make_with_shunt_delta(
      100,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 72
    DistNode::make_with_shunt_delta(
      101,
      phasor(zero, zero, @model.cx(0.024, 0.012)),
      Phasor::zero(),
      Phasor::zero(),
    ), // 73
    DistNode::make_with_shunt_delta(
      102,
      phasor(zero, zero, @model.cx(0.024, 0.012)),
      Phasor::zero(),
      Phasor::zero(),
    ).with_load_zip(LoadZip::new(0.0, 0.0, 1.0, 0.9992600812897368).unwrap()), // 74
    DistNode::make_with_shunt_delta(
      103,
      phasor(zero, zero, @model.cx(0.024, 0.012)),
      Phasor::zero(),
      Phasor::zero(),
    ), // 75
    DistNode::make_with_shunt_delta(
      104,
      Phasor::zero(),
      Phasor::zero(),
      phasor(
        @model.cx(0.063, 0.048),
        @model.cx(0.042, 0.03),
        @model.cx(0.042, 0.03),
      ),
    ).with_load_zip(LoadZip::new(0.0, 1.0, 0.0, 1.7320508075688772).unwrap()), // 76
    DistNode::make_with_shunt_delta(
      105,
      phasor(zero, @model.cx(0.024, 0.012), zero),
      Phasor::zero(),
      Phasor::zero(),
    ), // 77
    DistNode::make_with_shunt_delta(
      106,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 78
    DistNode::make_with_shunt_delta(
      107,
      phasor(@model.cx(0.024, 0.012), zero, zero),
      Phasor::zero(),
      Phasor::zero(),
    ).with_load_zip(LoadZip::new(0.0, 0.0, 1.0, 0.9992600812897368).unwrap()), // 79
    DistNode::make_with_shunt_delta(
      108,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 8
    DistNode::make_with_shunt_delta(
      109,
      phasor(zero, @model.cx(0.024, 0.012), zero),
      Phasor::zero(),
      Phasor::zero(),
    ), // 80
    DistNode::make_with_shunt_delta(
      110,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 81
    DistNode::make_with_shunt_delta(
      111,
      phasor(@model.cx(0.024, 0.012), zero, zero),
      Phasor::zero(),
      Phasor::zero(),
    ), // 82
    DistNode::make_with_shunt_delta(
      112,
      phasor(zero, zero, @model.cx(0.012, 0.006)),
      phasor(@model.cx(0.0, 0.12), @model.cx(0.0, 0.12), @model.cx(0.0, 0.12)),
      Phasor::zero(),
    ), // 83
    DistNode::make_with_shunt_delta(
      113,
      phasor(zero, zero, @model.cx(0.012, 0.006)),
      Phasor::zero(),
      Phasor::zero(),
    ), // 84
    DistNode::make_with_shunt_delta(
      114,
      phasor(zero, zero, @model.cx(0.024, 0.012)),
      Phasor::zero(),
      Phasor::zero(),
    ), // 85
    DistNode::make_with_shunt_delta(
      115,
      phasor(zero, @model.cx(0.012, 0.006), zero),
      Phasor::zero(),
      Phasor::zero(),
    ), // 86
    DistNode::make_with_shunt_delta(
      116,
      phasor(zero, @model.cx(0.024, 0.012), zero),
      Phasor::zero(),
      Phasor::zero(),
    ), // 87
    DistNode::make_with_shunt_delta(
      117,
      phasor(@model.cx(0.024, 0.012), zero, zero),
      phasor(@model.cx(0.0, 0.02999443289348801), zero, zero),
      Phasor::zero(),
    ), // 88
    DistNode::make_with_shunt_delta(
      118,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 89
    DistNode::make_with_shunt_delta(
      119,
      phasor(@model.cx(0.024, 0.012), zero, zero),
      Phasor::zero(),
      Phasor::zero(),
    ), // 9
    DistNode::make_with_shunt_delta(
      120,
      phasor(zero, @model.cx(0.024, 0.012), zero),
      phasor(zero, @model.cx(0.0, 0.02999443289348801), zero),
      Phasor::zero(),
    ).with_load_zip(LoadZip::new(0.0, 1.0, 0.0, 0.9992600812897368).unwrap()), // 90
    DistNode::make_with_shunt_delta(
      121,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 91
    DistNode::make_with_shunt_delta(
      122,
      phasor(zero, zero, @model.cx(0.024, 0.012)),
      phasor(zero, zero, @model.cx(0.0, 0.02999443289348801)),
      Phasor::zero(),
    ), // 92
    DistNode::make_with_shunt_delta(
      123,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 93
    DistNode::make_with_shunt_delta(
      124,
      phasor(@model.cx(0.024, 0.012), zero, zero),
      Phasor::zero(),
      Phasor::zero(),
    ), // 94
    DistNode::make_with_shunt_delta(
      125,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 94_open
    DistNode::make_with_shunt_delta(
      126,
      phasor(zero, @model.cx(0.012, 0.006), zero),
      Phasor::zero(),
      Phasor::zero(),
    ), // 95
    DistNode::make_with_shunt_delta(
      127,
      phasor(zero, @model.cx(0.012, 0.006), zero),
      Phasor::zero(),
      Phasor::zero(),
    ), // 96
    DistNode::make_with_shunt_delta(
      128,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 97
    DistNode::make_with_shunt_delta(
      129,
      phasor(@model.cx(0.024, 0.012), zero, zero),
      Phasor::zero(),
      Phasor::zero(),
    ), // 98
    DistNode::make_with_shunt_delta(
      130,
      phasor(zero, @model.cx(0.024, 0.012), zero),
      Phasor::zero(),
      Phasor::zero(),
    ), // 99
    DistNode::make_with_shunt_delta(
      131,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 9r
  ]
  // regulator_bank 150 -> 150r active=[1, 2, 3] taps=[1.0, 1.0, 1.0]
  let tx_0 = match
    TxSpec::new(
      1.0,
      z3_symmetric(
        @model.cx(1.0000000000000001e-7, 1.0e-5),
        @model.cx(1.0000000000000001e-7, 1.0e-5),
        @model.cx(1.0000000000000001e-7, 1.0e-5),
        zero,
        zero,
        zero,
      ),
    ) {
    Ok(t) =>
      t.with_phase_ratios(
        phasor(@model.cx(1.0, 0.0), @model.cx(1.0, 0.0), @model.cx(1.0, 0.0)),
      )
    Err(_) => TxSpec::disabled()
  }
  // regulator_bank 160 -> 160r active=[1, 2, 3] taps=[1.0, 1.0, 1.0]
  let tx_1 = match
    TxSpec::new(
      1.0,
      z3_symmetric(
        @model.cx(8.334880038831362e-8, 8.334880038831361e-5),
        @model.cx(8.334880038831362e-8, 8.334880038831361e-5),
        @model.cx(8.334880038831362e-8, 8.334880038831361e-5),
        zero,
        zero,
        zero,
      ),
    ) {
    Ok(t) =>
      t.with_phase_ratios(
        phasor(@model.cx(1.0, 0.0), @model.cx(1.0, 0.0), @model.cx(1.0, 0.0)),
      )
    Err(_) => TxSpec::disabled()
  }
  // regulator_bank 25 -> 25r active=[1, 3] taps=[1.0, None, 1.0]
  let tx_2 = match
    TxSpec::new(
      1.0,
      z3_symmetric(
        @model.cx(8.334880038831362e-8, 8.334880038831361e-5),
        zero,
        @model.cx(8.334880038831362e-8, 8.334880038831361e-5),
        zero,
        zero,
        zero,
      ),
    ) {
    Ok(t) =>
      t.with_phase_ratios(
        phasor(@model.cx(1.0, 0.0), @model.cx(1.0, 0.0), @model.cx(1.0, 0.0)),
      )
    Err(_) => TxSpec::disabled()
  }
  // regulator_bank 9 -> 9r active=[1] taps=[1.0, None, None]
  let tx_3 = match
    TxSpec::new(
      1.0,
      z3_symmetric(
        @model.cx(8.334880038831362e-8, 8.334880038831361e-5),
        zero,
        zero,
        zero,
        zero,
        zero,
      ),
    ) {
    Ok(t) =>
      t.with_phase_ratios(
        phasor(@model.cx(1.0, 0.0), @model.cx(1.0, 0.0), @model.cx(1.0, 0.0)),
      )
    Err(_) => TxSpec::disabled()
  }
  // xfm1 61s -> 610 active=[1, 2, 3] taps=[1.0, 1.0, 1.0]
  let tx_4 = match
    TxSpec::new(
      1.0,
      z3_symmetric(
        @model.cx(0.42333333333333334, 0.9066666666666668),
        @model.cx(0.42333333333333334, 0.9066666666666668),
        @model.cx(0.42333333333333334, 0.9066666666666668),
        zero,
        zero,
        zero,
      ),
    ) {
    Ok(t) =>
      t
      .with_phase_ratios(
        phasor(@model.cx(1.0, 0.0), @model.cx(1.0, 0.0), @model.cx(1.0, 0.0)),
      )
      .with_zero_sequence_blocked(true)
    Err(_) => TxSpec::disabled()
  }
  let edges = [
    DistEdge::make(
      0,
      35,
      z3_symmetric(
        zero,
        @model.cx(0.012728516838480029, 0.012903758978307598),
        zero,
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(0).open_phase(2)), // l1
    DistEdge::make(
      108,
      19,
      z3_symmetric(
        @model.cx(0.007512019259661612, 0.01769658379368528),
        @model.cx(0.007659764353735207, 0.01720738318810096),
        @model.cx(0.0075760421193139795, 0.017484815753282174),
        @model.cx(0.002560915686251849, 0.008235970350637943),
        @model.cx(0.0025198753582655322, 0.0063185668511926765),
        @model.cx(0.002593747861963757, 0.006953870972401997),
      ),
    ), // l10
    DistEdge::make(
      3,
      4,
      z3_symmetric(
        zero,
        zero,
        @model.cx(0.01636523593518861, 0.016590547257824058),
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(0).open_phase(1)), // l100
    DistEdge::make(
      3,
      7,
      z3_symmetric(
        @model.cx(0.006944705276037815, 0.016027747773841996),
        @model.cx(0.006886017654689811, 0.01622186847754484),
        @model.cx(0.007021450657590607, 0.01577343458909255),
        @model.cx(0.0023098857450767384, 0.005792019613593287),
        @model.cx(0.002377602206800111, 0.006374381724701831),
        @model.cx(0.0023475060457308623, 0.007549639488084781),
      ),
    ), // l101
    DistEdge::make(
      4,
      5,
      z3_symmetric(
        zero,
        zero,
        @model.cx(0.02363867412860577, 0.02396412381685697),
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(0).open_phase(1)), // l102
    DistEdge::make(
      5,
      6,
      z3_symmetric(
        zero,
        zero,
        @model.cx(0.050914067353920116, 0.05161503591323039),
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(0).open_phase(1)), // l103
    DistEdge::make(
      7,
      8,
      z3_symmetric(
        zero,
        @model.cx(0.01636523593518861, 0.016590547257824058),
        zero,
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(0).open_phase(2)), // l104
    DistEdge::make(
      7,
      10,
      z3_symmetric(
        @model.cx(0.008207378962590144, 0.018941883732722355),
        @model.cx(0.008138020864633413, 0.01917129910982572),
        @model.cx(0.008298078049879807, 0.018641331787109375),
        @model.cx(0.002729864971454327, 0.006845114088792067),
        @model.cx(0.0028098935171274038, 0.007533360220102163),
        @model.cx(0.002774325326772837, 0.008922301213191106),
      ),
    ), // l105
    DistEdge::make(
      8,
      9,
      z3_symmetric(
        zero,
        @model.cx(0.04182226961214867, 0.04239806521443926),
        zero,
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(0).open_phase(2)), // l106
    DistEdge::make(
      10,
      11,
      z3_symmetric(
        @model.cx(0.03273047187037722, 0.033181094515648116),
        zero,
        zero,
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(1).open_phase(2)), // l107
    DistEdge::make(
      10,
      50,
      z3_symmetric(
        @model.cx(0.025253473731046597, 0.058282719177607245),
        @model.cx(0.02504006419887204, 0.0589886126456176),
        @model.cx(0.025532547845784022, 0.05735794396033654),
        @model.cx(0.008399584527551775, 0.02106188950397559),
        @model.cx(0.008645826206545857, 0.023179569908006657),
        @model.cx(0.008536385620839497, 0.027453234502126476),
      ),
    ), // l108
    DistEdge::make(
      11,
      13,
      z3_symmetric(
        @model.cx(0.02182031458025148, 0.02212072967709874),
        zero,
        zero,
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(1).open_phase(2)), // l109
    DistEdge::make(
      131,
      21,
      z3_symmetric(
        @model.cx(0.030912112322022928, 0.031337700375889885),
        zero,
        zero,
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(1).open_phase(2)), // l11
    DistEdge::make(
      13,
      14,
      z3_symmetric(
        @model.cx(0.04182226961214867, 0.04239806521443926),
        zero,
        zero,
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(1).open_phase(2)), // l110
    DistEdge::make(
      13,
      15,
      z3_symmetric(
        @model.cx(0.00909179774177145, 0.009216970698791143),
        zero,
        zero,
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(1).open_phase(2)), // l111
    DistEdge::make(
      15,
      16,
      z3_symmetric(
        @model.cx(0.03818555051544009, 0.038711276934922795),
        zero,
        zero,
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(1).open_phase(2)), // l112
    DistEdge::make(
      16,
      17,
      z3_symmetric(
        @model.cx(0.02363867412860577, 0.02396412381685697),
        zero,
        zero,
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(1).open_phase(2)), // l113
    DistEdge::make(
      20,
      56,
      z3_symmetric(
        @model.cx(0.009470052649142474, 0.021856019691602717),
        @model.cx(0.009574705442169009, 0.0215092289851262),
        @model.cx(0.009390024074577015, 0.0221207297421066),
        @model.cx(0.0032421848274546963, 0.008692338715502497),
        @model.cx(0.003149844197831915, 0.007898208563990846),
        @model.cx(0.0032011446078148115, 0.010294962938297427),
      ),
    ), // l114
    DistEdge::make(
      22,
      0,
      z3_symmetric(
        @model.cx(0.010016025679548816, 0.023595445058247042),
        @model.cx(0.010213019138313609, 0.022943177584134618),
        @model.cx(0.01010138949241864, 0.0233130876710429),
        @model.cx(0.003414554248335799, 0.010981293800850592),
        @model.cx(0.0033598338110207102, 0.008424755801590236),
        @model.cx(0.003458330482618343, 0.009271827963202663),
      ),
    ), // l115
    DistEdge::make(
      27,
      76,
      z3_symmetric(
        @model.cx(0.010016025679548816, 0.023595445058247042),
        @model.cx(0.010213019138313609, 0.022943177584134618),
        @model.cx(0.01010138949241864, 0.0233130876710429),
        @model.cx(0.003414554248335799, 0.010981293800850592),
        @model.cx(0.0033598338110207102, 0.008424755801590236),
        @model.cx(0.003458330482618343, 0.009271827963202663),
      ),
    ), // l116
    DistEdge::make(
      30,
      94,
      z3_symmetric(
        @model.cx(0.008764022469605214, 0.02064601442596616),
        @model.cx(0.008838715805866308, 0.020398951712162536),
        @model.cx(0.008936391746024407, 0.020075280386117784),
        @model.cx(0.002939854584643121, 0.007371661326391456),
        @model.cx(0.0029877349672938237, 0.009608632075744266),
        @model.cx(0.00302603917229105, 0.008112849467802328),
      ),
    ), // l117
    DistEdge::make(
      34,
      3,
      z3_symmetric(
        @model.cx(0.006313368432761649, 0.014570679794401811),
        @model.cx(0.00626001604971801, 0.0147471531614044),
        @model.cx(0.0063831369614460055, 0.014339485990084135),
        @model.cx(0.0020998961318879437, 0.005265472375993898),
        @model.cx(0.0021614565516364643, 0.005794892477001664),
        @model.cx(0.002134096405209874, 0.006863308625531619),
      ),
    ), // l118
    DistEdge::make(
      19,
      55,
      z3_symmetric(
        zero,
        zero,
        @model.cx(0.01091015729012574, 0.01106036483854937),
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(0).open_phase(1)), // l12
    DistEdge::make(
      19,
      32,
      z3_symmetric(
        @model.cx(0.021064351972771816, 0.04732030376727764),
        @model.cx(0.020834115828113443, 0.04808324332152598),
        @model.cx(0.020658052964069435, 0.04866560543263452),
        @model.cx(0.007132806143676035, 0.01912314517410549),
        @model.cx(0.007042518137192585, 0.02264891846425434),
        @model.cx(0.0069296572352302134, 0.01737605884077986),
      ),
    ), // l13
    DistEdge::make(
      21,
      12,
      z3_symmetric(
        @model.cx(0.0181835954835429, 0.018433941397582285),
        zero,
        zero,
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(1).open_phase(2)), // l14
    DistEdge::make(
      21,
      1,
      z3_symmetric(
        @model.cx(0.0181835954835429, 0.018433941397582285),
        zero,
        zero,
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(1).open_phase(2)), // l15
    DistEdge::make(
      23,
      28,
      z3_symmetric(
        zero,
        zero,
        @model.cx(0.02727539322531435, 0.027650912096373426),
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(0).open_phase(1)), // l16
    DistEdge::make(
      23,
      31,
      z3_symmetric(
        zero,
        zero,
        @model.cx(0.025457033676960058, 0.025807517956615195),
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(0).open_phase(1)), // l17
    DistEdge::make(
      32,
      33,
      z3_symmetric(
        @model.cx(0.0181835954835429, 0.018433941397582285),
        zero,
        zero,
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(1).open_phase(2)), // l18
    DistEdge::make(
      32,
      37,
      z3_symmetric(
        @model.cx(0.007659764353735207, 0.01720738318810096),
        @model.cx(0.0075760421193139795, 0.017484815753282174),
        @model.cx(0.007512019259661612, 0.01769658379368528),
        @model.cx(0.002593747688609467, 0.006953870972401997),
        @model.cx(0.002560915686251849, 0.008235970350637943),
        @model.cx(0.0025198753582655322, 0.0063185668511926765),
      ),
    ), // l19
    DistEdge::make(
      0,
      48,
      z3_symmetric(
        zero,
        zero,
        @model.cx(0.0181835954835429, 0.018433941397582285),
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(0).open_phase(1)), // l2
    DistEdge::make(
      33,
      36,
      z3_symmetric(
        @model.cx(0.02363867412860577, 0.02396412381685697),
        zero,
        zero,
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(1).open_phase(2)), // l20
    DistEdge::make(
      37,
      38,
      z3_symmetric(
        zero,
        @model.cx(0.03818555051544009, 0.038711276934922795),
        zero,
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(0).open_phase(2)), // l21
    DistEdge::make(
      37,
      39,
      z3_symmetric(
        @model.cx(0.0063831369614460055, 0.014339485990084135),
        @model.cx(0.006313368432761649, 0.014570679794401811),
        @model.cx(0.00626001604971801, 0.0147471531614044),
        @model.cx(0.002161456407174556, 0.005794892477001664),
        @model.cx(0.002134096405209874, 0.006863308625531619),
        @model.cx(0.0020998961318879437, 0.005265472375993898),
      ),
    ), // l22
    DistEdge::make(
      39,
      40,
      z3_symmetric(
        zero,
        zero,
        @model.cx(0.04000391006379438, 0.04055467107468103),
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(0).open_phase(1)), // l23
    DistEdge::make(
      39,
      41,
      z3_symmetric(
        @model.cx(0.007021450657590607, 0.01577343458909255),
        @model.cx(0.006944705276037815, 0.016027747773841996),
        @model.cx(0.006886017654689811, 0.01622186847754484),
        @model.cx(0.002377602047892012, 0.006374381724701831),
        @model.cx(0.0023475060457308623, 0.007549639488084781),
        @model.cx(0.0023098857450767384, 0.005792019613593287),
      ),
    ), // l24
    DistEdge::make(
      43,
      44,
      z3_symmetric(
        @model.cx(0.008764022469605214, 0.02064601442596616),
        zero,
        @model.cx(0.008838715805866308, 0.020398951712162536),
        zero,
        @model.cx(0.002939854584643121, 0.007371661326391456),
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(1)), // l25
    DistEdge::make(
      41,
      46,
      z3_symmetric(
        @model.cx(0.0051065095691568045, 0.011471588792067309),
        @model.cx(0.00505069474620932, 0.01165654383552145),
        @model.cx(0.005008012839774408, 0.011797722529123521),
        @model.cx(0.0017291651257396452, 0.004635913981601332),
        @model.cx(0.0017072771241678996, 0.005490646900425296),
        @model.cx(0.0016799169055103551, 0.004212377900795118),
      ),
    ), // l26
    DistEdge::make(
      44,
      45,
      z3_symmetric(
        @model.cx(0.006886017654689811, 0.01622186847754484),
        zero,
        @model.cx(0.006944705276037815, 0.016027747773841996),
        zero,
        @model.cx(0.0023098857450767384, 0.005792019613593287),
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(1)), // l27
    DistEdge::make(
      44,
      52,
      z3_symmetric(
        zero,
        zero,
        @model.cx(0.01636523593518861, 0.016590547257824058),
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(0).open_phase(1)), // l28
    DistEdge::make(
      45,
      54,
      z3_symmetric(
        @model.cx(0.0363671909670858, 0.03686788279516457),
        zero,
        zero,
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(1).open_phase(2)), // l29
    DistEdge::make(
      0,
      97,
      z3_symmetric(
        @model.cx(0.007512019259661612, 0.01769658379368528),
        @model.cx(0.007659764353735207, 0.01720738318810096),
        @model.cx(0.0075760421193139795, 0.017484815753282174),
        @model.cx(0.002560915686251849, 0.008235970350637943),
        @model.cx(0.0025198753582655322, 0.0063185668511926765),
        @model.cx(0.002593747861963757, 0.006953870972401997),
      ),
    ), // l3
    DistEdge::make(
      46,
      47,
      z3_symmetric(
        @model.cx(0.007659764353735207, 0.01720738318810096),
        @model.cx(0.0075760421193139795, 0.017484815753282174),
        @model.cx(0.007512019259661612, 0.01769658379368528),
        @model.cx(0.002593747688609467, 0.006953870972401997),
        @model.cx(0.002560915686251849, 0.008235970350637943),
        @model.cx(0.0025198753582655322, 0.0063185668511926765),
      ),
    ), // l30
    DistEdge::make(
      47,
      49,
      z3_symmetric(
        @model.cx(0.008936391746024407, 0.020075280386117784),
        @model.cx(0.008838715805866308, 0.020398951712162536),
        @model.cx(0.008764022469605214, 0.02064601442596616),
        @model.cx(0.0030260389700443786, 0.008112849467802328),
        @model.cx(0.0029877349672938237, 0.009608632075744266),
        @model.cx(0.002939854584643121, 0.007371661326391456),
      ),
    ), // l31
    DistEdge::make(
      49,
      42,
      z3_symmetric(
        @model.cx(0.0051065095691568045, 0.011471588792067309),
        @model.cx(0.00505069474620932, 0.01165654383552145),
        @model.cx(0.005008012839774408, 0.011797722529123521),
        @model.cx(0.0017291651257396452, 0.004635913981601332),
        @model.cx(0.0017072771241678996, 0.005490646900425296),
        @model.cx(0.0016799169055103551, 0.004212377900795118),
      ),
    ), // l32
    DistEdge::make(
      52,
      53,
      z3_symmetric(
        zero,
        zero,
        @model.cx(0.02182031458025148, 0.02212072967709874),
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(0).open_phase(1)), // l33
    DistEdge::make(
      55,
      23,
      z3_symmetric(
        zero,
        zero,
        @model.cx(0.007273438193417161, 0.007373576559032915),
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(0).open_phase(1)), // l34
    DistEdge::make(
      56,
      57,
      z3_symmetric(
        @model.cx(0.016276041729266826, 0.03834259821965144),
        @model.cx(0.01641475792518029, 0.03788376746544471),
        zero,
        @model.cx(0.005459729942908654, 0.013690228177584134),
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(2)), // l35
    DistEdge::make(
      56,
      62,
      z3_symmetric(
        @model.cx(0.00626001604971801, 0.0147471531614044),
        @model.cx(0.0063831369614460055, 0.014339485990084135),
        @model.cx(0.006313368432761649, 0.014570679794401811),
        @model.cx(0.002134096405209874, 0.006863308625531619),
        @model.cx(0.0020998961318879437, 0.005265472375993898),
        @model.cx(0.0021614565516364643, 0.005794892477001664),
      ),
    ), // l36
    DistEdge::make(
      57,
      58,
      z3_symmetric(
        @model.cx(0.02182031458025148, 0.02212072967709874),
        zero,
        zero,
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(1).open_phase(2)), // l37
    DistEdge::make(
      57,
      59,
      z3_symmetric(
        zero,
        @model.cx(0.0181835954835429, 0.018433941397582285),
        zero,
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(0).open_phase(2)), // l38
    DistEdge::make(
      59,
      60,
      z3_symmetric(
        zero,
        @model.cx(0.02363867412860577, 0.02396412381685697),
        zero,
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(0).open_phase(2)), // l39
    DistEdge::make(
      48,
      61,
      z3_symmetric(
        zero,
        zero,
        @model.cx(0.014546876386834322, 0.01474715311806583),
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(0).open_phase(1)), // l4
    DistEdge::make(
      62,
      63,
      z3_symmetric(
        zero,
        zero,
        @model.cx(0.02363867412860577, 0.02396412381685697),
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(0).open_phase(1)), // l40
    DistEdge::make(
      62,
      64,
      z3_symmetric(
        @model.cx(0.00626001604971801, 0.0147471531614044),
        @model.cx(0.0063831369614460055, 0.014339485990084135),
        @model.cx(0.006313368432761649, 0.014570679794401811),
        @model.cx(0.002134096405209874, 0.006863308625531619),
        @model.cx(0.0020998961318879437, 0.005265472375993898),
        @model.cx(0.0021614565516364643, 0.005794892477001664),
      ),
    ), // l41
    DistEdge::make(
      64,
      65,
      z3_symmetric(
        zero,
        @model.cx(0.0363671909670858, 0.03686788279516457),
        zero,
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(0).open_phase(2)), // l42
    DistEdge::make(
      64,
      66,
      z3_symmetric(
        @model.cx(0.005008012839774408, 0.011797722529123521),
        @model.cx(0.0051065095691568045, 0.011471588792067309),
        @model.cx(0.00505069474620932, 0.01165654383552145),
        @model.cx(0.0017072771241678996, 0.005490646900425296),
        @model.cx(0.0016799169055103551, 0.004212377900795118),
        @model.cx(0.0017291652413091716, 0.004635913981601332),
      ),
    ), // l43
    DistEdge::make(
      66,
      67,
      z3_symmetric(
        @model.cx(0.014546876386834322, 0.01474715311806583),
        zero,
        zero,
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(1).open_phase(2)), // l44
    DistEdge::make(
      66,
      70,
      z3_symmetric(
        @model.cx(0.00626001604971801, 0.0147471531614044),
        @model.cx(0.0063831369614460055, 0.014339485990084135),
        @model.cx(0.006313368432761649, 0.014570679794401811),
        @model.cx(0.002134096405209874, 0.006863308625531619),
        @model.cx(0.0020998961318879437, 0.005265472375993898),
        @model.cx(0.0021614565516364643, 0.005794892477001664),
      ),
    ), // l45
    DistEdge::make(
      67,
      69,
      z3_symmetric(
        @model.cx(0.02182031458025148, 0.02212072967709874),
        zero,
        zero,
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(1).open_phase(2)), // l46
    DistEdge::make(
      70,
      71,
      z3_symmetric(
        @model.cx(0.0037880210596569898, 0.008742407876641087),
        @model.cx(0.0038298821768676036, 0.00860369159405048),
        @model.cx(0.003756009629830806, 0.00884829189684264),
        @model.cx(0.0012968739309818784, 0.0034769354862009983),
        @model.cx(0.0012599376791327661, 0.0031592834255963383),
        @model.cx(0.0012804578431259246, 0.004117985175318971),
      ),
    ), // l47
    DistEdge::make(
      70,
      72,
      z3_symmetric(
        @model.cx(0.006313368432761649, 0.014570679794401811),
        @model.cx(0.0063831369614460055, 0.014339485990084135),
        @model.cx(0.00626001604971801, 0.0147471531614044),
        @model.cx(0.0021614565516364643, 0.005794892477001664),
        @model.cx(0.0020998961318879437, 0.005265472375993898),
        @model.cx(0.002134096405209874, 0.006863308625531619),
      ),
    ), // l48
    DistEdge::make(
      72,
      74,
      z3_symmetric(
        @model.cx(0.006313368432761649, 0.014570679794401811),
        @model.cx(0.0063831369614460055, 0.014339485990084135),
        @model.cx(0.00626001604971801, 0.0147471531614044),
        @model.cx(0.0021614565516364643, 0.005794892477001664),
        @model.cx(0.0020998961318879437, 0.005265472375993898),
        @model.cx(0.002134096405209874, 0.006863308625531619),
      ),
    ), // l49
    DistEdge::make(
      48,
      73,
      z3_symmetric(
        zero,
        zero,
        @model.cx(0.02363867412860577, 0.02396412381685697),
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(0).open_phase(1)), // l5
    DistEdge::make(
      74,
      75,
      z3_symmetric(
        @model.cx(0.006313368432761649, 0.014570679794401811),
        @model.cx(0.0063831369614460055, 0.014339485990084135),
        @model.cx(0.00626001604971801, 0.0147471531614044),
        @model.cx(0.0021614565516364643, 0.005794892477001664),
        @model.cx(0.0020998961318879437, 0.005265472375993898),
        @model.cx(0.002134096405209874, 0.006863308625531619),
      ),
    ), // l50
    DistEdge::make(
      75,
      26,
      z3_symmetric(
        @model.cx(0.012626736865523298, 0.029141359588803623),
        @model.cx(0.012766273922892011, 0.02867897198016827),
        @model.cx(0.01252003209943602, 0.0294943063228088),
        @model.cx(0.004322913103272929, 0.011589784954003328),
        @model.cx(0.004199792263775887, 0.010530944751987795),
        @model.cx(0.004268192810419748, 0.013726617251063238),
      ),
    ), // l51
    DistEdge::make(
      76,
      77,
      z3_symmetric(
        @model.cx(0.005008012839774408, 0.011797722529123521),
        @model.cx(0.0051065095691568045, 0.011471588792067309),
        @model.cx(0.00505069474620932, 0.01165654383552145),
        @model.cx(0.0017072771241678996, 0.005490646900425296),
        @model.cx(0.0016799169055103551, 0.004212377900795118),
        @model.cx(0.0017291652413091716, 0.004635913981601332),
      ),
    ), // l52
    DistEdge::make(
      77,
      78,
      z3_symmetric(
        @model.cx(0.003130008024859005, 0.0073735765807022),
        @model.cx(0.0031915684807230027, 0.007169742995042068),
        @model.cx(0.0031566842163808246, 0.007285339897200906),
        @model.cx(0.001067048202604937, 0.0034316543127658095),
        @model.cx(0.0010499480659439718, 0.002632736187996949),
        @model.cx(0.0010807282758182322, 0.002897446238500832),
      ),
    ), // l53
    DistEdge::make(
      78,
      79,
      z3_symmetric(
        @model.cx(0.006886017654689811, 0.01622186847754484),
        @model.cx(0.007021450657590607, 0.01577343458909255),
        @model.cx(0.006944705276037815, 0.016027747773841996),
        @model.cx(0.0023475060457308623, 0.007549639488084781),
        @model.cx(0.0023098857450767384, 0.005792019613593287),
        @model.cx(0.002377602206800111, 0.006374381724701831),
      ),
    ), // l54
    DistEdge::make(
      78,
      81,
      z3_symmetric(
        @model.cx(0.008838715805866308, 0.020398951712162536),
        @model.cx(0.008764022469605214, 0.02064601442596616),
        @model.cx(0.008936391746024407, 0.020075280386117784),
        @model.cx(0.002939854584643121, 0.007371661326391456),
        @model.cx(0.00302603917229105, 0.008112849467802328),
        @model.cx(0.0029877349672938237, 0.009608632075744266),
      ),
    ), // l55
    DistEdge::make(
      79,
      80,
      z3_symmetric(
        @model.cx(0.006886017654689811, 0.01622186847754484),
        @model.cx(0.007021450657590607, 0.01577343458909255),
        @model.cx(0.006944705276037815, 0.016027747773841996),
        @model.cx(0.0023475060457308623, 0.007549639488084781),
        @model.cx(0.0023098857450767384, 0.005792019613593287),
        @model.cx(0.002377602206800111, 0.006374381724701831),
      ),
    ), // l56
    DistEdge::make(
      81,
      82,
      z3_symmetric(
        zero,
        @model.cx(0.0181835954835429, 0.018433941397582285),
        zero,
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(0).open_phase(2)), // l57
    DistEdge::make(
      81,
      85,
      z3_symmetric(
        @model.cx(0.018940105298284948, 0.043712039383205434),
        @model.cx(0.01878004814915403, 0.0442414594842132),
        @model.cx(0.019149410884338018, 0.0430184579702524),
        @model.cx(0.00629968839566383, 0.01579641712798169),
        @model.cx(0.006484369654909393, 0.017384677431004993),
        @model.cx(0.006402289215629623, 0.020589925876594854),
      ),
    ), // l58
    DistEdge::make(
      82,
      83,
      z3_symmetric(
        zero,
        @model.cx(0.0181835954835429, 0.018433941397582285),
        zero,
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(0).open_phase(2)), // l59
    DistEdge::make(
      73,
      84,
      z3_symmetric(
        zero,
        zero,
        @model.cx(0.0181835954835429, 0.018433941397582285),
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(0).open_phase(1)), // l6
    DistEdge::make(
      85,
      86,
      z3_symmetric(
        @model.cx(0.014042901315181214, 0.0315468691781851),
        @model.cx(0.013772035309379623, 0.03244373695508968),
        @model.cx(0.01388941055207563, 0.03205549554768399),
        @model.cx(0.004695012091461725, 0.015099278976169563),
        @model.cx(0.004755204413600222, 0.012748763449403662),
        @model.cx(0.004619771490153477, 0.011584039227186574),
      ),
    ), // l60
    DistEdge::make(
      85,
      89,
      z3_symmetric(
        @model.cx(0.020806071589543267, 0.010288806946884246),
        @model.cx(0.02097023290148853, 0.00979769113755085),
        @model.cx(0.020806071589543267, 0.010288806946884246),
        @model.cx(0.007110918575490014, 0.003796229110808062),
        @model.cx(0.006736083695451183, 0.0029507986576599483),
        @model.cx(0.007110918575490014, 0.003796229110808062),
      ),
    ), // l61
    DistEdge::make(
      89,
      90,
      z3_symmetric(
        @model.cx(0.014564250112680286, 0.00720216486281897),
        @model.cx(0.014679163031041973, 0.006858383796285595),
        @model.cx(0.014564250112680286, 0.00720216486281897),
        @model.cx(0.00497764300284301, 0.0026573603775656434),
        @model.cx(0.004715258586815827, 0.0020655590603619635),
        @model.cx(0.00497764300284301, 0.0026573603775656434),
      ),
    ), // l62
    DistEdge::make(
      90,
      91,
      z3_symmetric(
        @model.cx(0.029128500225360572, 0.01440432972563794),
        @model.cx(0.029358326062083946, 0.01371676759257119),
        @model.cx(0.029128500225360572, 0.01440432972563794),
        @model.cx(0.00995528600568602, 0.005314720755131287),
        @model.cx(0.009430517173631654, 0.004131118120723927),
        @model.cx(0.00995528600568602, 0.005314720755131287),
      ),
    ), // l63
    DistEdge::make(
      91,
      92,
      z3_symmetric(
        @model.cx(0.03537032170222355, 0.017490971809703215),
        @model.cx(0.035649395932530505, 0.016656074933836446),
        @model.cx(0.03537032170222355, 0.017490971809703215),
        @model.cx(0.012088561578333023, 0.006453589488373705),
        @model.cx(0.01145134228226701, 0.005016357718021912),
        @model.cx(0.012088561578333023, 0.006453589488373705),
      ),
    ), // l64
    DistEdge::make(
      92,
      93,
      z3_symmetric(
        @model.cx(0.02704789306640625, 0.01337544903094952),
        @model.cx(0.027261302771935093, 0.012736998478816104),
        @model.cx(0.02704789306640625, 0.01337544903094952),
        @model.cx(0.009244194148137019, 0.004935097844050481),
        @model.cx(0.008756908804086538, 0.0038360382549579328),
        @model.cx(0.009244194148137019, 0.004935097844050481),
      ),
    ), // l65
    DistEdge::make(
      94,
      95,
      z3_symmetric(
        @model.cx(0.014546876386834322, 0.01474715311806583),
        zero,
        zero,
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(1).open_phase(2)), // l66
    DistEdge::make(
      94,
      100,
      z3_symmetric(
        @model.cx(0.006944705276037815, 0.016027747773841996),
        @model.cx(0.006886017654689811, 0.01622186847754484),
        @model.cx(0.007021450657590607, 0.01577343458909255),
        @model.cx(0.0023098857450767384, 0.005792019613593287),
        @model.cx(0.002377602206800111, 0.006374381724701831),
        @model.cx(0.0023475060457308623, 0.007549639488084781),
      ),
    ), // l67
    DistEdge::make(
      94,
      128,
      z3_symmetric(
        @model.cx(0.006313368432761649, 0.014570679794401811),
        @model.cx(0.00626001604971801, 0.0147471531614044),
        @model.cx(0.0063831369614460055, 0.014339485990084135),
        @model.cx(0.0020998961318879437, 0.005265472375993898),
        @model.cx(0.0021614565516364643, 0.005794892477001664),
        @model.cx(0.002134096405209874, 0.006863308625531619),
      ),
    ), // l68
    DistEdge::make(
      95,
      96,
      z3_symmetric(
        @model.cx(0.02000195503189719, 0.020277335537340516),
        zero,
        zero,
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(1).open_phase(2)), // l69
    DistEdge::make(
      97,
      108,
      z3_symmetric(
        @model.cx(0.005008012839774408, 0.011797722529123521),
        @model.cx(0.0051065095691568045, 0.011471588792067309),
        @model.cx(0.00505069474620932, 0.01165654383552145),
        @model.cx(0.0017072771241678996, 0.005490646900425296),
        @model.cx(0.0016799169055103551, 0.004212377900795118),
        @model.cx(0.0017291652413091716, 0.004635913981601332),
      ),
    ), // l7
    DistEdge::make(
      96,
      98,
      z3_symmetric(
        @model.cx(0.02363867412860577, 0.02396412381685697),
        zero,
        zero,
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(1).open_phase(2)), // l70
    DistEdge::make(
      98,
      99,
      z3_symmetric(
        @model.cx(0.02000195503189719, 0.020277335537340516),
        zero,
        zero,
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(1).open_phase(2)), // l71
    DistEdge::make(
      100,
      101,
      z3_symmetric(
        zero,
        zero,
        @model.cx(0.02000195503189719, 0.020277335537340516),
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(0).open_phase(1)), // l72
    DistEdge::make(
      100,
      104,
      z3_symmetric(
        @model.cx(0.00505069474620932, 0.01165654383552145),
        @model.cx(0.005008012839774408, 0.011797722529123521),
        @model.cx(0.0051065095691568045, 0.011471588792067309),
        @model.cx(0.0016799169055103551, 0.004212377900795118),
        @model.cx(0.0017291652413091716, 0.004635913981601332),
        @model.cx(0.0017072771241678996, 0.005490646900425296),
      ),
    ), // l73
    DistEdge::make(
      101,
      102,
      z3_symmetric(
        zero,
        zero,
        @model.cx(0.025457033676960058, 0.025807517956615195),
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(0).open_phase(1)), // l74
    DistEdge::make(
      102,
      103,
      z3_symmetric(
        zero,
        zero,
        @model.cx(0.029093752773668644, 0.02949430623613166),
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(0).open_phase(1)), // l75
    DistEdge::make(
      104,
      105,
      z3_symmetric(
        @model.cx(0.010016025679548816, 0.023595445058247042),
        @model.cx(0.01010138949241864, 0.0233130876710429),
        @model.cx(0.010213019138313609, 0.022943177584134618),
        @model.cx(0.0033598338110207102, 0.008424755801590236),
        @model.cx(0.003414554248335799, 0.010981293800850592),
        @model.cx(0.003458330482618343, 0.009271827963202663),
      ),
    ), // l76
    DistEdge::make(
      104,
      115,
      z3_symmetric(
        @model.cx(0.017677431611732616, 0.04079790342432507),
        @model.cx(0.017528044939210428, 0.04129202885193232),
        @model.cx(0.017872783492048815, 0.04015056077223557),
        @model.cx(0.005879709169286242, 0.014743322652782912),
        @model.cx(0.0060520783445821, 0.016225698935604656),
        @model.cx(0.0059754699345876475, 0.01921726415148853),
      ),
    ), // l77
    DistEdge::make(
      105,
      106,
      z3_symmetric(
        @model.cx(0.002504006419887204, 0.0058988612645617606),
        @model.cx(0.00252534737310466, 0.005828271917760725),
        @model.cx(0.0025532547845784023, 0.0057357943960336544),
        @model.cx(0.0008399584527551776, 0.002106188950397559),
        @model.cx(0.0008536385620839498, 0.002745323450212648),
        @model.cx(0.0008645826206545858, 0.002317956990800666),
      ),
    ), // l78
    DistEdge::make(
      106,
      107,
      z3_symmetric(
        @model.cx(0.00563401444474621, 0.01327243784526396),
        @model.cx(0.005682031589485485, 0.013113611814961632),
        @model.cx(0.005744823265301406, 0.01290553739107572),
        @model.cx(0.0018899065186991492, 0.004738925138394507),
        @model.cx(0.0019206867646888869, 0.0061769777629784575),
        @model.cx(0.001945310896472818, 0.0052154032293014975),
      ),
    ), // l79
    DistEdge::make(
      108,
      18,
      z3_symmetric(
        zero,
        @model.cx(0.01636523593518861, 0.016590547257824058),
        zero,
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(0).open_phase(2)), // l8
    DistEdge::make(
      106,
      109,
      z3_symmetric(
        @model.cx(0.011894030494464218, 0.028019591006668357),
        @model.cx(0.011995400022247133, 0.027684291609363445),
        @model.cx(0.01212796022674741, 0.027245023381159854),
        @model.cx(0.003989802650587093, 0.010004397514388405),
        @model.cx(0.004054783169898761, 0.013040286388510076),
        @model.cx(0.004106767448109282, 0.011010295706303162),
      ),
    ), // l80
    DistEdge::make(
      109,
      110,
      z3_symmetric(
        @model.cx(0.004382011234802607, 0.01032300721298308),
        @model.cx(0.004419357902933154, 0.010199475856081268),
        @model.cx(0.004468195873012204, 0.010037640193058892),
        @model.cx(0.0014699272923215604, 0.003685830663195728),
        @model.cx(0.0014938674836469119, 0.004804316037872133),
        @model.cx(0.001513019586145525, 0.004056424733901164),
      ),
    ), // l81
    DistEdge::make(
      110,
      111,
      z3_symmetric(
        @model.cx(0.00626001604971801, 0.0147471531614044),
        @model.cx(0.006313368432761649, 0.014570679794401811),
        @model.cx(0.0063831369614460055, 0.014339485990084135),
        @model.cx(0.0020998961318879437, 0.005265472375993898),
        @model.cx(0.002134096405209874, 0.006863308625531619),
        @model.cx(0.0021614565516364643, 0.005794892477001664),
      ),
    ), // l82
    DistEdge::make(
      110,
      113,
      z3_symmetric(
        zero,
        zero,
        @model.cx(0.04909570780556583, 0.049771641773472174),
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(0).open_phase(1)), // l83
    DistEdge::make(
      111,
      112,
      z3_symmetric(
        @model.cx(0.00626001604971801, 0.0147471531614044),
        @model.cx(0.006313368432761649, 0.014570679794401811),
        @model.cx(0.0063831369614460055, 0.014339485990084135),
        @model.cx(0.0020998961318879437, 0.005265472375993898),
        @model.cx(0.002134096405209874, 0.006863308625531619),
        @model.cx(0.0021614565516364643, 0.005794892477001664),
      ),
    ), // l84
    DistEdge::make(
      113,
      114,
      z3_symmetric(
        zero,
        zero,
        @model.cx(0.03454883141873151, 0.03502448865540634),
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(0).open_phase(1)), // l85
    DistEdge::make(
      115,
      116,
      z3_symmetric(
        @model.cx(0.01126802888949242, 0.02654487569052792),
        @model.cx(0.01136406317897097, 0.026227223629923264),
        @model.cx(0.011489646530602813, 0.02581107478215144),
        @model.cx(0.0037798130373982984, 0.009477850276789015),
        @model.cx(0.0038413735293777737, 0.012353955525956915),
        @model.cx(0.003890621792945636, 0.010430806458602995),
      ),
    ), // l86
    DistEdge::make(
      116,
      117,
      z3_symmetric(
        @model.cx(0.012728516838480029, 0.012903758978307598),
        zero,
        zero,
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(1).open_phase(2)), // l87
    DistEdge::make(
      116,
      118,
      z3_symmetric(
        @model.cx(0.006886017654689811, 0.01622186847754484),
        @model.cx(0.006944705276037815, 0.016027747773841996),
        @model.cx(0.007021450657590607, 0.01577343458909255),
        @model.cx(0.0023098857450767384, 0.005792019613593287),
        @model.cx(0.0023475060457308623, 0.007549639488084781),
        @model.cx(0.002377602206800111, 0.006374381724701831),
      ),
    ), // l88
    DistEdge::make(
      118,
      120,
      z3_symmetric(
        zero,
        @model.cx(0.0181835954835429, 0.018433941397582285),
        zero,
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(0).open_phase(2)), // l89
    DistEdge::make(
      108,
      119,
      z3_symmetric(
        @model.cx(0.01636523593518861, 0.016590547257824058),
        zero,
        zero,
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(1).open_phase(2)), // l9
    DistEdge::make(
      118,
      121,
      z3_symmetric(
        @model.cx(0.00563401444474621, 0.01327243784526396),
        @model.cx(0.005682031589485485, 0.013113611814961632),
        @model.cx(0.005744823265301406, 0.01290553739107572),
        @model.cx(0.0018899065186991492, 0.004738925138394507),
        @model.cx(0.0019206867646888869, 0.0061769777629784575),
        @model.cx(0.001945310896472818, 0.0052154032293014975),
      ),
    ), // l90
    DistEdge::make(
      121,
      122,
      z3_symmetric(
        zero,
        zero,
        @model.cx(0.02182031458025148, 0.02212072967709874),
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(0).open_phase(1)), // l91
    DistEdge::make(
      121,
      123,
      z3_symmetric(
        @model.cx(0.00563401444474621, 0.01327243784526396),
        @model.cx(0.005682031589485485, 0.013113611814961632),
        @model.cx(0.005744823265301406, 0.01290553739107572),
        @model.cx(0.0018899065186991492, 0.004738925138394507),
        @model.cx(0.0019206867646888869, 0.0061769777629784575),
        @model.cx(0.001945310896472818, 0.0052154032293014975),
      ),
    ), // l92
    DistEdge::make(
      123,
      124,
      z3_symmetric(
        @model.cx(0.02000195503189719, 0.020277335537340516),
        zero,
        zero,
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(1).open_phase(2)), // l93
    DistEdge::make(
      123,
      126,
      z3_symmetric(
        @model.cx(0.007512019259661612, 0.01769658379368528),
        @model.cx(0.0075760421193139795, 0.017484815753282174),
        @model.cx(0.007659764353735207, 0.01720738318810096),
        @model.cx(0.0025198753582655322, 0.0063185668511926765),
        @model.cx(0.002560915686251849, 0.008235970350637943),
        @model.cx(0.002593747861963757, 0.006953870972401997),
      ),
    ), // l94
    DistEdge::make(
      126,
      127,
      z3_symmetric(
        zero,
        @model.cx(0.014546876386834322, 0.01474715311806583),
        zero,
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(0).open_phase(2)), // l95
    DistEdge::make(
      128,
      129,
      z3_symmetric(
        @model.cx(0.006944705276037815, 0.016027747773841996),
        @model.cx(0.006886017654689811, 0.01622186847754484),
        @model.cx(0.007021450657590607, 0.01577343458909255),
        @model.cx(0.0023098857450767384, 0.005792019613593287),
        @model.cx(0.002377602206800111, 0.006374381724701831),
        @model.cx(0.0023475060457308623, 0.007549639488084781),
      ),
    ), // l96
    DistEdge::make(
      129,
      130,
      z3_symmetric(
        @model.cx(0.01388941055207563, 0.03205549554768399),
        @model.cx(0.013772035309379623, 0.03244373695508968),
        @model.cx(0.014042901315181214, 0.0315468691781851),
        @model.cx(0.004619771490153477, 0.011584039227186574),
        @model.cx(0.004755204413600222, 0.012748763449403662),
        @model.cx(0.004695012091461725, 0.015099278976169563),
      ),
    ), // l97
    DistEdge::make(
      130,
      2,
      z3_symmetric(
        @model.cx(0.0075760421193139795, 0.017484815753282174),
        @model.cx(0.007512019259661612, 0.01769658379368528),
        @model.cx(0.007659764353735207, 0.01720738318810096),
        @model.cx(0.0025198753582655322, 0.0063185668511926765),
        @model.cx(0.002593747861963757, 0.006953870972401997),
        @model.cx(0.002560915686251849, 0.008235970350637943),
      ),
    ), // l98
    DistEdge::make(
      2,
      68,
      z3_symmetric(
        @model.cx(0.02020277898483728, 0.0466261753420858),
        @model.cx(0.020032051359097632, 0.047190890116494084),
        @model.cx(0.020426038276627218, 0.045886355168269236),
        @model.cx(0.0067196676220414205, 0.016849511603180472),
        @model.cx(0.006916660965236686, 0.018543655926405327),
        @model.cx(0.006829108496671598, 0.021962587601701184),
      ),
    ), // l99
    DistEdge::make(
      25,
      22,
      z3_symmetric(
        @model.cx(2.889238165680473e-7, 0.0),
        @model.cx(2.889238165680473e-7, 0.0),
        @model.cx(2.889238165680473e-7, 0.0),
        zero,
        zero,
        zero,
      ),
    ), // sw1
    DistEdge::make(
      19,
      27,
      z3_symmetric(
        @model.cx(2.889238165680473e-7, 0.0),
        @model.cx(2.889238165680473e-7, 0.0),
        @model.cx(2.889238165680473e-7, 0.0),
        zero,
        zero,
        zero,
      ),
    ), // sw2
    DistEdge::make(
      32,
      20,
      z3_symmetric(
        @model.cx(2.889238165680473e-7, 0.0),
        @model.cx(2.889238165680473e-7, 0.0),
        @model.cx(2.889238165680473e-7, 0.0),
        zero,
        zero,
        zero,
      ),
    ), // sw3
    DistEdge::make(
      85,
      29,
      z3_symmetric(
        @model.cx(2.889238165680473e-7, 0.0),
        @model.cx(2.889238165680473e-7, 0.0),
        @model.cx(2.889238165680473e-7, 0.0),
        zero,
        zero,
        zero,
      ),
    ), // sw4
    DistEdge::make(
      128,
      34,
      z3_symmetric(
        @model.cx(2.889238165680473e-7, 0.0),
        @model.cx(2.889238165680473e-7, 0.0),
        @model.cx(2.889238165680473e-7, 0.0),
        zero,
        zero,
        zero,
      ),
    ), // sw5
    DistEdge::make(
      86,
      88,
      z3_symmetric(
        @model.cx(2.889238165680473e-7, 0.0),
        @model.cx(2.889238165680473e-7, 0.0),
        @model.cx(2.889238165680473e-7, 0.0),
        zero,
        zero,
        zero,
      ),
    ), // sw6
    DistEdge::make(
      26,
      51,
      z3_symmetric(
        @model.cx(2.889238165680473e-7, 0.0),
        @model.cx(2.889238165680473e-7, 0.0),
        @model.cx(2.889238165680473e-7, 0.0),
        zero,
        zero,
        zero,
      ),
    ), // sw7
    DistEdge::make(
      78,
      125,
      z3_symmetric(
        @model.cx(2.889238165680473e-7, 0.0),
        zero,
        zero,
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(1).open_phase(2)), // sw8
    DistEdge::make_tx(24, 25, tx_0), // regulator_bank
    DistEdge::make_tx(29, 30, tx_1), // regulator_bank
    DistEdge::make_tx(41, 43, tx_2).with_switch(Switch::closed().open_phase(1)), // regulator_bank
    DistEdge::make_tx(119, 131, tx_3).with_switch(
      Switch::closed().open_phase(1).open_phase(2),
    ), // regulator_bank
    DistEdge::make_tx(88, 87, tx_4), // xfm1
  ]
  DistNet::make(nodes, edges, 24, Phasor::balanced(1.0, 0.0)).with_source_impedance(
    z3_symmetric(
      @model.cx(0.0, 2.8892381656804732e-5),
      @model.cx(0.0, 2.8892381656804732e-5),
      @model.cx(0.0, 2.8892381656804732e-5),
      @model.cx(-3.3881317890172014e-21, -1.1293772630057337e-21),
      @model.cx(-3.3881317890172014e-21, -1.1293772630057337e-21),
      @model.cx(-3.3881317890172014e-21, -1.1293772630057337e-21),
    ),
  )
}

///|
/// 逐支路 3×3 线路相间充电导纳（与 edges 同序；变压器支路为零）。
fn ieee123_full_edge_charging() -> Array[Y3] {
  let zero = @model.cx(0.0, 0.0)
  [
    y3_symmetric(
      zero,
      @model.cx(0.0, 5.184199707090775e-7),
      zero,
      zero,
      zero,
      zero,
    ), // l1
    y3_symmetric(
      @model.cx(0.0, 1.1162832288321088e-6),
      @model.cx(0.0, 1.1761434618817702e-6),
      @model.cx(0.0, 1.0613392428916108e-6),
      @model.cx(0.0, -3.6024297494801197e-7),
      @model.cx(0.0, -1.3730096884313068e-7),
      @model.cx(0.0, -2.289988231321006e-7),
    ), // l10
    y3_symmetric(
      zero,
      zero,
      @model.cx(0.0, 6.665399623402426e-7),
      zero,
      zero,
      zero,
    ), // l100
    y3_symmetric(
      @model.cx(0.0, 9.728943059839766e-7),
      @model.cx(0.0, 1.0232596264294335e-6),
      @model.cx(0.0, 1.0781315067249563e-6),
      @model.cx(0.0, -1.2585922143953648e-7),
      @model.cx(0.0, -2.0991558787109228e-7),
      @model.cx(0.0, -3.3022272703567766e-7),
    ), // l101
    y3_symmetric(
      zero,
      zero,
      @model.cx(0.0, 9.627799456025728e-7),
      zero,
      zero,
      zero,
    ), // l102
    y3_symmetric(
      zero,
      zero,
      @model.cx(0.0, 2.07367988283631e-6),
      zero,
      zero,
      zero,
    ), // l103
    y3_symmetric(
      zero,
      @model.cx(0.0, 6.665399623402426e-7),
      zero,
      zero,
      zero,
      zero,
    ), // l104
    y3_symmetric(
      @model.cx(0.0, 1.1497841797992451e-6),
      @model.cx(0.0, 1.2093068312347847e-6),
      @model.cx(0.0, 1.2741554170385844e-6),
      @model.cx(0.0, -1.4874271624672492e-7),
      @model.cx(0.0, -2.4808205839310903e-7),
      @model.cx(0.0, -3.9026322286034634e-7),
    ), // l105
    y3_symmetric(
      zero,
      @model.cx(0.0, 1.7033799037583976e-6),
      zero,
      zero,
      zero,
      zero,
    ), // l106
    y3_symmetric(
      @model.cx(0.0, 1.3330799246804851e-6),
      zero,
      zero,
      zero,
      zero,
      zero,
    ), // l107
    y3_symmetric(
      @model.cx(0.0, 3.5377974763053698e-6),
      @model.cx(0.0, 3.72094409610703e-6),
      @model.cx(0.0, 3.9204782062725675e-6),
      @model.cx(0.0, -4.5766989614376895e-7),
      @model.cx(0.0, -7.633294104403354e-7),
      @model.cx(0.0, -1.2008099164933732e-6),
    ), // l108
    y3_symmetric(
      @model.cx(0.0, 8.8871994978699e-7),
      zero,
      zero,
      zero,
      zero,
      zero,
    ), // l109
    y3_symmetric(
      @model.cx(0.0, 1.2590199288649026e-6),
      zero,
      zero,
      zero,
      zero,
      zero,
    ), // l11
    y3_symmetric(
      @model.cx(0.0, 1.7033799037583976e-6),
      zero,
      zero,
      zero,
      zero,
      zero,
    ), // l110
    y3_symmetric(
      @model.cx(0.0, 3.7029997907791253e-7),
      zero,
      zero,
      zero,
      zero,
      zero,
    ), // l111
    y3_symmetric(
      @model.cx(0.0, 1.5552599121272326e-6),
      zero,
      zero,
      zero,
      zero,
      zero,
    ), // l112
    y3_symmetric(
      @model.cx(0.0, 9.627799456025728e-7),
      zero,
      zero,
      zero,
      zero,
      zero,
    ), // l113
    y3_symmetric(
      @model.cx(0.0, 1.3266740536145134e-6),
      @model.cx(0.0, 1.470179327352213e-6),
      @model.cx(0.0, 1.3953540360401362e-6),
      @model.cx(0.0, 2.862485289151258e-7),
      @model.cx(0.0, -1.7162621105391338e-7),
      @model.cx(0.0, -4.5030371868501496e-7),
    ), // l114
    y3_symmetric(
      @model.cx(0.0, 1.488377638442812e-6),
      @model.cx(0.0, 1.568191282509027e-6),
      @model.cx(0.0, 1.415118990522148e-6),
      @model.cx(0.0, -4.803239665973493e-7),
      @model.cx(0.0, -1.830679584575076e-7),
      @model.cx(0.0, -3.053317641761342e-7),
    ), // l115
    y3_symmetric(
      @model.cx(0.0, 1.488377638442812e-6),
      @model.cx(0.0, 1.568191282509027e-6),
      @model.cx(0.0, 1.415118990522148e-6),
      @model.cx(0.0, -4.803239665973493e-7),
      @model.cx(0.0, -1.830679584575076e-7),
      @model.cx(0.0, -3.053317641761342e-7),
    ), // l116
    y3_symmetric(
      @model.cx(0.0, 1.3023304336374605e-6),
      @model.cx(0.0, 1.2382291167068793e-6),
      @model.cx(0.0, 1.3721673721953986e-6),
      @model.cx(0.0, -1.6018446365031914e-7),
      @model.cx(0.0, -4.2028347077268065e-7),
      @model.cx(0.0, -2.6716529365411733e-7),
    ), // l117
    y3_symmetric(
      @model.cx(0.0, 8.844493690763424e-7),
      @model.cx(0.0, 9.302360240267575e-7),
      @model.cx(0.0, 9.801195515681419e-7),
      @model.cx(0.0, -1.1441747403594224e-7),
      @model.cx(0.0, -1.9083235261008385e-7),
      @model.cx(0.0, -3.002024791233433e-7),
    ), // l118
    y3_symmetric(
      zero,
      zero,
      @model.cx(0.0, 4.44359974893495e-7),
      zero,
      zero,
      zero,
    ), // l12
    y3_symmetric(
      @model.cx(0.0, 3.234394520174868e-6),
      @model.cx(0.0, 2.91868291795193e-6),
      @model.cx(0.0, 3.0697788792882995e-6),
      @model.cx(0.0, -6.297467636132767e-7),
      @model.cx(0.0, -9.90668181107033e-7),
      @model.cx(0.0, -3.7757766431860935e-7),
    ), // l13
    y3_symmetric(
      @model.cx(0.0, 7.405999581558251e-7),
      zero,
      zero,
      zero,
      zero,
      zero,
    ), // l14
    y3_symmetric(
      @model.cx(0.0, 7.405999581558251e-7),
      zero,
      zero,
      zero,
      zero,
      zero,
    ), // l15
    y3_symmetric(
      zero,
      zero,
      @model.cx(0.0, 1.1108999372337374e-6),
      zero,
      zero,
      zero,
    ), // l16
    y3_symmetric(
      zero,
      zero,
      @model.cx(0.0, 1.036839941418155e-6),
      zero,
      zero,
      zero,
    ), // l17
    y3_symmetric(
      @model.cx(0.0, 7.405999581558251e-7),
      zero,
      zero,
      zero,
      zero,
      zero,
    ), // l18
    y3_symmetric(
      @model.cx(0.0, 1.1761434618817702e-6),
      @model.cx(0.0, 1.0613392428916108e-6),
      @model.cx(0.0, 1.1162832288321088e-6),
      @model.cx(0.0, -2.289988231321006e-7),
      @model.cx(0.0, -3.6024297494801197e-7),
      @model.cx(0.0, -1.3730096884313068e-7),
    ), // l19
    y3_symmetric(
      zero,
      zero,
      @model.cx(0.0, 7.405999581558251e-7),
      zero,
      zero,
      zero,
    ), // l2
    y3_symmetric(
      @model.cx(0.0, 9.627799456025728e-7),
      zero,
      zero,
      zero,
      zero,
      zero,
    ), // l20
    y3_symmetric(
      zero,
      @model.cx(0.0, 1.5552599121272326e-6),
      zero,
      zero,
      zero,
      zero,
    ), // l21
    y3_symmetric(
      @model.cx(0.0, 9.801195515681419e-7),
      @model.cx(0.0, 8.844493690763424e-7),
      @model.cx(0.0, 9.302360240267575e-7),
      @model.cx(0.0, -1.9083235261008385e-7),
      @model.cx(0.0, -3.002024791233433e-7),
      @model.cx(0.0, -1.1441747403594224e-7),
    ), // l22
    y3_symmetric(
      zero,
      zero,
      @model.cx(0.0, 1.6293199079428153e-6),
      zero,
      zero,
      zero,
    ), // l23
    y3_symmetric(
      @model.cx(0.0, 1.0781315067249563e-6),
      @model.cx(0.0, 9.728943059839766e-7),
      @model.cx(0.0, 1.0232596264294335e-6),
      @model.cx(0.0, -2.0991558787109228e-7),
      @model.cx(0.0, -3.3022272703567766e-7),
      @model.cx(0.0, -1.2585922143953648e-7),
    ), // l24
    y3_symmetric(
      @model.cx(0.0, 1.1736001233063149e-6),
      zero,
      @model.cx(0.0, 1.1862184924392248e-6),
      zero,
      @model.cx(0.0, -2.420203246730569e-7),
      zero,
    ), // l25
    y3_symmetric(
      @model.cx(0.0, 7.840956412545135e-7),
      @model.cx(0.0, 7.07559495261074e-7),
      @model.cx(0.0, 7.44188819221406e-7),
      @model.cx(0.0, -1.526658820880671e-7),
      @model.cx(0.0, -2.4016198329867466e-7),
      @model.cx(0.0, -9.15339792287538e-8),
    ), // l26
    y3_symmetric(
      @model.cx(0.0, 9.221143825978189e-7),
      zero,
      @model.cx(0.0, 9.320288154879626e-7),
      zero,
      @model.cx(0.0, -1.9015882652883044e-7),
      zero,
    ), // l27
    y3_symmetric(
      zero,
      zero,
      @model.cx(0.0, 6.665399623402426e-7),
      zero,
      zero,
      zero,
    ), // l28
    y3_symmetric(
      @model.cx(0.0, 1.4811999163116501e-6),
      zero,
      zero,
      zero,
      zero,
      zero,
    ), // l29
    y3_symmetric(
      @model.cx(0.0, 1.1162832288321088e-6),
      @model.cx(0.0, 1.1761434618817702e-6),
      @model.cx(0.0, 1.0613392428916108e-6),
      @model.cx(0.0, -3.6024297494801197e-7),
      @model.cx(0.0, -1.3730096884313068e-7),
      @model.cx(0.0, -2.289988231321006e-7),
    ), // l3
    y3_symmetric(
      @model.cx(0.0, 1.1761434618817702e-6),
      @model.cx(0.0, 1.0613392428916108e-6),
      @model.cx(0.0, 1.1162832288321088e-6),
      @model.cx(0.0, -2.289988231321006e-7),
      @model.cx(0.0, -3.6024297494801197e-7),
      @model.cx(0.0, -1.3730096884313068e-7),
    ), // l30
    y3_symmetric(
      @model.cx(0.0, 1.3721673721953986e-6),
      @model.cx(0.0, 1.2382291167068793e-6),
      @model.cx(0.0, 1.3023304336374605e-6),
      @model.cx(0.0, -2.6716529365411733e-7),
      @model.cx(0.0, -4.2028347077268065e-7),
      @model.cx(0.0, -1.6018446365031914e-7),
    ), // l31
    y3_symmetric(
      @model.cx(0.0, 7.840956412545135e-7),
      @model.cx(0.0, 7.07559495261074e-7),
      @model.cx(0.0, 7.44188819221406e-7),
      @model.cx(0.0, -1.526658820880671e-7),
      @model.cx(0.0, -2.4016198329867466e-7),
      @model.cx(0.0, -9.15339792287538e-8),
    ), // l32
    y3_symmetric(
      zero,
      zero,
      @model.cx(0.0, 8.8871994978699e-7),
      zero,
      zero,
      zero,
    ), // l33
    y3_symmetric(
      zero,
      zero,
      @model.cx(0.0, 2.962399832623301e-7),
      zero,
      zero,
      zero,
    ), // l34
    y3_symmetric(
      @model.cx(0.0, 2.1795430861402994e-6),
      @model.cx(0.0, 2.202977200244275e-6),
      zero,
      @model.cx(0.0, -4.494663172499628e-7),
      zero,
      zero,
    ), // l35
    y3_symmetric(
      @model.cx(0.0, 9.302360240267575e-7),
      @model.cx(0.0, 9.801195515681419e-7),
      @model.cx(0.0, 8.844493690763424e-7),
      @model.cx(0.0, -3.002024791233433e-7),
      @model.cx(0.0, -1.1441747403594224e-7),
      @model.cx(0.0, -1.9083235261008385e-7),
    ), // l36
    y3_symmetric(
      @model.cx(0.0, 8.8871994978699e-7),
      zero,
      zero,
      zero,
      zero,
      zero,
    ), // l37
    y3_symmetric(
      zero,
      @model.cx(0.0, 7.405999581558251e-7),
      zero,
      zero,
      zero,
      zero,
    ), // l38
    y3_symmetric(
      zero,
      @model.cx(0.0, 9.627799456025728e-7),
      zero,
      zero,
      zero,
      zero,
    ), // l39
    y3_symmetric(
      zero,
      zero,
      @model.cx(0.0, 5.924799665246602e-7),
      zero,
      zero,
      zero,
    ), // l4
    y3_symmetric(
      zero,
      zero,
      @model.cx(0.0, 9.627799456025728e-7),
      zero,
      zero,
      zero,
    ), // l40
    y3_symmetric(
      @model.cx(0.0, 9.302360240267575e-7),
      @model.cx(0.0, 9.801195515681419e-7),
      @model.cx(0.0, 8.844493690763424e-7),
      @model.cx(0.0, -3.002024791233433e-7),
      @model.cx(0.0, -1.1441747403594224e-7),
      @model.cx(0.0, -1.9083235261008385e-7),
    ), // l41
    y3_symmetric(
      zero,
      @model.cx(0.0, 1.4811999163116501e-6),
      zero,
      zero,
      zero,
      zero,
    ), // l42
    y3_symmetric(
      @model.cx(0.0, 7.44188819221406e-7),
      @model.cx(0.0, 7.840956412545135e-7),
      @model.cx(0.0, 7.07559495261074e-7),
      @model.cx(0.0, -2.4016198329867466e-7),
      @model.cx(0.0, -9.15339792287538e-8),
      @model.cx(0.0, -1.526658820880671e-7),
    ), // l43
    y3_symmetric(
      @model.cx(0.0, 5.924799665246602e-7),
      zero,
      zero,
      zero,
      zero,
      zero,
    ), // l44
    y3_symmetric(
      @model.cx(0.0, 9.302360240267575e-7),
      @model.cx(0.0, 9.801195515681419e-7),
      @model.cx(0.0, 8.844493690763424e-7),
      @model.cx(0.0, -3.002024791233433e-7),
      @model.cx(0.0, -1.1441747403594224e-7),
      @model.cx(0.0, -1.9083235261008385e-7),
    ), // l45
    y3_symmetric(
      @model.cx(0.0, 8.8871994978699e-7),
      zero,
      zero,
      zero,
      zero,
      zero,
    ), // l46
    y3_symmetric(
      @model.cx(0.0, 5.306696214458054e-7),
      @model.cx(0.0, 5.880717309408851e-7),
      @model.cx(0.0, 5.581416144160544e-7),
      @model.cx(0.0, 1.144994115660503e-7),
      @model.cx(0.0, -6.865048442156534e-8),
      @model.cx(0.0, -1.8012148747400599e-7),
    ), // l47
    y3_symmetric(
      @model.cx(0.0, 8.844493690763424e-7),
      @model.cx(0.0, 9.801195515681419e-7),
      @model.cx(0.0, 9.302360240267575e-7),
      @model.cx(0.0, 1.9083235261008385e-7),
      @model.cx(0.0, -1.1441747403594224e-7),
      @model.cx(0.0, -3.002024791233433e-7),
    ), // l48
    y3_symmetric(
      @model.cx(0.0, 8.844493690763424e-7),
      @model.cx(0.0, 9.801195515681419e-7),
      @model.cx(0.0, 9.302360240267575e-7),
      @model.cx(0.0, 1.9083235261008385e-7),
      @model.cx(0.0, -1.1441747403594224e-7),
      @model.cx(0.0, -3.002024791233433e-7),
    ), // l49
    y3_symmetric(
      zero,
      zero,
      @model.cx(0.0, 9.627799456025728e-7),
      zero,
      zero,
      zero,
    ), // l5
    y3_symmetric(
      @model.cx(0.0, 8.844493690763424e-7),
      @model.cx(0.0, 9.801195515681419e-7),
      @model.cx(0.0, 9.302360240267575e-7),
      @model.cx(0.0, 1.9083235261008385e-7),
      @model.cx(0.0, -1.1441747403594224e-7),
      @model.cx(0.0, -3.002024791233433e-7),
    ), // l50
    y3_symmetric(
      @model.cx(0.0, 1.7688987381526849e-6),
      @model.cx(0.0, 1.9602391031362837e-6),
      @model.cx(0.0, 1.860472048053515e-6),
      @model.cx(0.0, 3.816647052201677e-7),
      @model.cx(0.0, -2.2883494807188448e-7),
      @model.cx(0.0, -6.004049582466866e-7),
    ), // l51
    y3_symmetric(
      @model.cx(0.0, 7.44188819221406e-7),
      @model.cx(0.0, 7.840956412545135e-7),
      @model.cx(0.0, 7.07559495261074e-7),
      @model.cx(0.0, -2.4016198329867466e-7),
      @model.cx(0.0, -9.15339792287538e-8),
      @model.cx(0.0, -1.526658820880671e-7),
    ), // l52
    y3_symmetric(
      @model.cx(0.0, 4.6511801201337874e-7),
      @model.cx(0.0, 4.900597757840709e-7),
      @model.cx(0.0, 4.422246845381712e-7),
      @model.cx(0.0, -1.5010123956167165e-7),
      @model.cx(0.0, -5.720873701797112e-8),
      @model.cx(0.0, -9.541617630504192e-8),
    ), // l53
    y3_symmetric(
      @model.cx(0.0, 1.0232596264294335e-6),
      @model.cx(0.0, 1.0781315067249563e-6),
      @model.cx(0.0, 9.728943059839766e-7),
      @model.cx(0.0, -3.3022272703567766e-7),
      @model.cx(0.0, -1.2585922143953648e-7),
      @model.cx(0.0, -2.0991558787109228e-7),
    ), // l54
    y3_symmetric(
      @model.cx(0.0, 1.2382291167068793e-6),
      @model.cx(0.0, 1.3023304336374605e-6),
      @model.cx(0.0, 1.3721673721953986e-6),
      @model.cx(0.0, -1.6018446365031914e-7),
      @model.cx(0.0, -2.6716529365411733e-7),
      @model.cx(0.0, -4.2028347077268065e-7),
    ), // l55
    y3_symmetric(
      @model.cx(0.0, 1.0232596264294335e-6),
      @model.cx(0.0, 1.0781315067249563e-6),
      @model.cx(0.0, 9.728943059839766e-7),
      @model.cx(0.0, -3.3022272703567766e-7),
      @model.cx(0.0, -1.2585922143953648e-7),
      @model.cx(0.0, -2.0991558787109228e-7),
    ), // l56
    y3_symmetric(
      zero,
      @model.cx(0.0, 7.405999581558251e-7),
      zero,
      zero,
      zero,
      zero,
    ), // l57
    y3_symmetric(
      @model.cx(0.0, 2.653348107229027e-6),
      @model.cx(0.0, 2.7907080720802723e-6),
      @model.cx(0.0, 2.940358654704426e-6),
      @model.cx(0.0, -3.4325242210782677e-7),
      @model.cx(0.0, -5.724970578302516e-7),
      @model.cx(0.0, -9.006074373700299e-7),
    ), // l58
    y3_symmetric(
      zero,
      @model.cx(0.0, 7.405999581558251e-7),
      zero,
      zero,
      zero,
      zero,
    ), // l59
    y3_symmetric(
      zero,
      zero,
      @model.cx(0.0, 7.405999581558251e-7),
      zero,
      zero,
      zero,
    ), // l6
    y3_symmetric(
      @model.cx(0.0, 2.1562630134499125e-6),
      @model.cx(0.0, 2.046519252858867e-6),
      @model.cx(0.0, 1.945788611967953e-6),
      @model.cx(0.0, -6.604454540713553e-7),
      @model.cx(0.0, -4.1983117574218456e-7),
      @model.cx(0.0, -2.5171844287907297e-7),
    ), // l60
    y3_symmetric(
      @model.cx(0.0, 1.1016360877611447e-5),
      @model.cx(0.0, 1.1016360877611447e-5),
      @model.cx(0.0, 1.1016360877611447e-5),
      zero,
      zero,
      zero,
    ), // l61
    y3_symmetric(
      @model.cx(0.0, 7.711452614328012e-6),
      @model.cx(0.0, 7.711452614328012e-6),
      @model.cx(0.0, 7.711452614328012e-6),
      zero,
      zero,
      zero,
    ), // l62
    y3_symmetric(
      @model.cx(0.0, 1.5422905228656024e-5),
      @model.cx(0.0, 1.5422905228656024e-5),
      @model.cx(0.0, 1.5422905228656024e-5),
      zero,
      zero,
      zero,
    ), // l63
    y3_symmetric(
      @model.cx(0.0, 1.872781349193946e-5),
      @model.cx(0.0, 1.872781349193946e-5),
      @model.cx(0.0, 1.872781349193946e-5),
      zero,
      zero,
      zero,
    ), // l64
    y3_symmetric(
      @model.cx(0.0, 1.4321269140894883e-5),
      @model.cx(0.0, 1.4321269140894883e-5),
      @model.cx(0.0, 1.4321269140894883e-5),
      zero,
      zero,
      zero,
    ), // l65
    y3_symmetric(
      @model.cx(0.0, 5.924799665246602e-7),
      zero,
      zero,
      zero,
      zero,
      zero,
    ), // l66
    y3_symmetric(
      @model.cx(0.0, 9.728943059839766e-7),
      @model.cx(0.0, 1.0232596264294335e-6),
      @model.cx(0.0, 1.0781315067249563e-6),
      @model.cx(0.0, -1.2585922143953648e-7),
      @model.cx(0.0, -2.0991558787109228e-7),
      @model.cx(0.0, -3.3022272703567766e-7),
    ), // l67
    y3_symmetric(
      @model.cx(0.0, 8.844493690763424e-7),
      @model.cx(0.0, 9.302360240267575e-7),
      @model.cx(0.0, 9.801195515681419e-7),
      @model.cx(0.0, -1.1441747403594224e-7),
      @model.cx(0.0, -1.9083235261008385e-7),
      @model.cx(0.0, -3.002024791233433e-7),
    ), // l68
    y3_symmetric(
      @model.cx(0.0, 8.146599539714077e-7),
      zero,
      zero,
      zero,
      zero,
      zero,
    ), // l69
    y3_symmetric(
      @model.cx(0.0, 7.44188819221406e-7),
      @model.cx(0.0, 7.840956412545135e-7),
      @model.cx(0.0, 7.07559495261074e-7),
      @model.cx(0.0, -2.4016198329867466e-7),
      @model.cx(0.0, -9.15339792287538e-8),
      @model.cx(0.0, -1.526658820880671e-7),
    ), // l7
    y3_symmetric(
      @model.cx(0.0, 9.627799456025728e-7),
      zero,
      zero,
      zero,
      zero,
      zero,
    ), // l70
    y3_symmetric(
      @model.cx(0.0, 8.146599539714077e-7),
      zero,
      zero,
      zero,
      zero,
      zero,
    ), // l71
    y3_symmetric(
      zero,
      zero,
      @model.cx(0.0, 8.146599539714077e-7),
      zero,
      zero,
      zero,
    ), // l72
    y3_symmetric(
      @model.cx(0.0, 7.07559495261074e-7),
      @model.cx(0.0, 7.44188819221406e-7),
      @model.cx(0.0, 7.840956412545135e-7),
      @model.cx(0.0, -9.15339792287538e-8),
      @model.cx(0.0, -1.526658820880671e-7),
      @model.cx(0.0, -2.4016198329867466e-7),
    ), // l73
    y3_symmetric(
      zero,
      zero,
      @model.cx(0.0, 1.036839941418155e-6),
      zero,
      zero,
      zero,
    ), // l74
    y3_symmetric(
      zero,
      zero,
      @model.cx(0.0, 1.1849599330493203e-6),
      zero,
      zero,
      zero,
    ), // l75
    y3_symmetric(
      @model.cx(0.0, 1.488377638442812e-6),
      @model.cx(0.0, 1.415118990522148e-6),
      @model.cx(0.0, 1.568191282509027e-6),
      @model.cx(0.0, -1.830679584575076e-7),
      @model.cx(0.0, -4.803239665973493e-7),
      @model.cx(0.0, -3.053317641761342e-7),
    ), // l76
    y3_symmetric(
      @model.cx(0.0, 2.4764582334137586e-6),
      @model.cx(0.0, 2.604660867274921e-6),
      @model.cx(0.0, 2.7443347443907972e-6),
      @model.cx(0.0, -3.203689273006383e-7),
      @model.cx(0.0, -5.343305873082347e-7),
      @model.cx(0.0, -8.405669415453613e-7),
    ), // l77
    y3_symmetric(
      @model.cx(0.0, 3.72094409610703e-7),
      @model.cx(0.0, 3.53779747630537e-7),
      @model.cx(0.0, 3.9204782062725675e-7),
      @model.cx(0.0, -4.57669896143769e-8),
      @model.cx(0.0, -1.2008099164933733e-7),
      @model.cx(0.0, -7.633294104403355e-8),
    ), // l78
    y3_symmetric(
      @model.cx(0.0, 8.372124216240818e-7),
      @model.cx(0.0, 7.960044321687082e-7),
      @model.cx(0.0, 8.821075964113278e-7),
      @model.cx(0.0, -1.0297572663234803e-7),
      @model.cx(0.0, -2.70182231211009e-7),
      @model.cx(0.0, -1.7174911734907547e-7),
    ), // l79
    y3_symmetric(
      zero,
      @model.cx(0.0, 6.665399623402426e-7),
      zero,
      zero,
      zero,
      zero,
    ), // l8
    y3_symmetric(
      @model.cx(0.0, 1.767448445650839e-6),
      @model.cx(0.0, 1.6804538012450503e-6),
      @model.cx(0.0, 1.8622271479794698e-6),
      @model.cx(0.0, -2.1739320066829026e-7),
      @model.cx(0.0, -5.703847103343524e-7),
      @model.cx(0.0, -3.625814699591593e-7),
    ), // l80
    y3_symmetric(
      @model.cx(0.0, 6.511652168187302e-7),
      @model.cx(0.0, 6.191145583534396e-7),
      @model.cx(0.0, 6.860836860976993e-7),
      @model.cx(0.0, -8.009223182515957e-8),
      @model.cx(0.0, -2.1014173538634032e-7),
      @model.cx(0.0, -1.3358264682705867e-7),
    ), // l81
    y3_symmetric(
      @model.cx(0.0, 9.302360240267575e-7),
      @model.cx(0.0, 8.844493690763424e-7),
      @model.cx(0.0, 9.801195515681419e-7),
      @model.cx(0.0, -1.1441747403594224e-7),
      @model.cx(0.0, -3.002024791233433e-7),
      @model.cx(0.0, -1.9083235261008385e-7),
    ), // l82
    y3_symmetric(
      zero,
      zero,
      @model.cx(0.0, 1.999619887020728e-6),
      zero,
      zero,
      zero,
    ), // l83
    y3_symmetric(
      @model.cx(0.0, 9.302360240267575e-7),
      @model.cx(0.0, 8.844493690763424e-7),
      @model.cx(0.0, 9.801195515681419e-7),
      @model.cx(0.0, -1.1441747403594224e-7),
      @model.cx(0.0, -3.002024791233433e-7),
      @model.cx(0.0, -1.9083235261008385e-7),
    ), // l84
    y3_symmetric(
      zero,
      zero,
      @model.cx(0.0, 1.4071399204960676e-6),
      zero,
      zero,
      zero,
    ), // l85
    y3_symmetric(
      @model.cx(0.0, 1.6744248432481635e-6),
      @model.cx(0.0, 1.5920088643374164e-6),
      @model.cx(0.0, 1.7642151928226556e-6),
      @model.cx(0.0, -2.0595145326469607e-7),
      @model.cx(0.0, -5.40364462422018e-7),
      @model.cx(0.0, -3.4349823469815094e-7),
    ), // l86
    y3_symmetric(
      @model.cx(0.0, 5.184199707090775e-7),
      zero,
      zero,
      zero,
      zero,
      zero,
    ), // l87
    y3_symmetric(
      @model.cx(0.0, 1.0232596264294335e-6),
      @model.cx(0.0, 9.728943059839766e-7),
      @model.cx(0.0, 1.0781315067249563e-6),
      @model.cx(0.0, -1.2585922143953648e-7),
      @model.cx(0.0, -3.3022272703567766e-7),
      @model.cx(0.0, -2.0991558787109228e-7),
    ), // l88
    y3_symmetric(
      zero,
      @model.cx(0.0, 7.405999581558251e-7),
      zero,
      zero,
      zero,
      zero,
    ), // l89
    y3_symmetric(
      @model.cx(0.0, 6.665399623402426e-7),
      zero,
      zero,
      zero,
      zero,
      zero,
    ), // l9
    y3_symmetric(
      @model.cx(0.0, 8.372124216240818e-7),
      @model.cx(0.0, 7.960044321687082e-7),
      @model.cx(0.0, 8.821075964113278e-7),
      @model.cx(0.0, -1.0297572663234803e-7),
      @model.cx(0.0, -2.70182231211009e-7),
      @model.cx(0.0, -1.7174911734907547e-7),
    ), // l90
    y3_symmetric(
      zero,
      zero,
      @model.cx(0.0, 8.8871994978699e-7),
      zero,
      zero,
      zero,
    ), // l91
    y3_symmetric(
      @model.cx(0.0, 8.372124216240818e-7),
      @model.cx(0.0, 7.960044321687082e-7),
      @model.cx(0.0, 8.821075964113278e-7),
      @model.cx(0.0, -1.0297572663234803e-7),
      @model.cx(0.0, -2.70182231211009e-7),
      @model.cx(0.0, -1.7174911734907547e-7),
    ), // l92
    y3_symmetric(
      @model.cx(0.0, 8.146599539714077e-7),
      zero,
      zero,
      zero,
      zero,
      zero,
    ), // l93
    y3_symmetric(
      @model.cx(0.0, 1.1162832288321088e-6),
      @model.cx(0.0, 1.0613392428916108e-6),
      @model.cx(0.0, 1.1761434618817702e-6),
      @model.cx(0.0, -1.3730096884313068e-7),
      @model.cx(0.0, -3.6024297494801197e-7),
      @model.cx(0.0, -2.289988231321006e-7),
    ), // l94
    y3_symmetric(
      zero,
      @model.cx(0.0, 5.924799665246602e-7),
      zero,
      zero,
      zero,
      zero,
    ), // l95
    y3_symmetric(
      @model.cx(0.0, 9.728943059839766e-7),
      @model.cx(0.0, 1.0232596264294335e-6),
      @model.cx(0.0, 1.0781315067249563e-6),
      @model.cx(0.0, -1.2585922143953648e-7),
      @model.cx(0.0, -2.0991558787109228e-7),
      @model.cx(0.0, -3.3022272703567766e-7),
    ), // l96
    y3_symmetric(
      @model.cx(0.0, 1.945788611967953e-6),
      @model.cx(0.0, 2.046519252858867e-6),
      @model.cx(0.0, 2.1562630134499125e-6),
      @model.cx(0.0, -2.5171844287907297e-7),
      @model.cx(0.0, -4.1983117574218456e-7),
      @model.cx(0.0, -6.604454540713553e-7),
    ), // l97
    y3_symmetric(
      @model.cx(0.0, 1.0613392428916108e-6),
      @model.cx(0.0, 1.1162832288321088e-6),
      @model.cx(0.0, 1.1761434618817702e-6),
      @model.cx(0.0, -1.3730096884313068e-7),
      @model.cx(0.0, -2.289988231321006e-7),
      @model.cx(0.0, -3.6024297494801197e-7),
    ), // l98
    y3_symmetric(
      @model.cx(0.0, 2.830237981044296e-6),
      @model.cx(0.0, 2.976755276885624e-6),
      @model.cx(0.0, 3.136382565018054e-6),
      @model.cx(0.0, -3.661359169150152e-7),
      @model.cx(0.0, -6.106635283522684e-7),
      @model.cx(0.0, -9.606479331946987e-7),
    ), // l99
    y3_zero(), // sw1
    y3_zero(), // sw2
    y3_zero(), // sw3
    y3_zero(), // sw4
    y3_zero(), // sw5
    y3_zero(), // sw6
    y3_zero(), // sw7
    y3_zero(), // sw8
    y3_zero(), // bank:150-150r
    y3_zero(), // bank:160-160r
    y3_zero(), // bank:25-25r
    y3_zero(), // bank:9-9r
    y3_zero(), // xfm1
  ]
}

///|
/// 官方 IEEE 123 全模型（三线，132 母线 / 131 支路）：线路充电 CMatrix 3×3 已并入，
/// Model=2/5 负荷按 OpenDSS ZIP 系数随电压缩放，源串联阻抗串入根母线（见文件头）。
pub fn case_ieee123_full() -> DistNet {
  let base = ieee123_full_base_net()
  with_line_charging_matrix(base, ieee123_full_edge_charging()).unwrap()
}

///|
/// IEEE 123 全模型 7 个 RegControl 的闭环参数：PT/CT/R/X/Vreg/Band/winding/
/// 档距/上下限/延时全部取自 opendssdirect；初始档位取加载时的 tap_number。
pub fn ieee123_full_regcontrol_specs() -> Array[RegControlSpec] {
  [
    RegControlSpec::new(
      "creg1a",
      126,
      [0, 1, 2],
      2,
      0.006250000000000002,
      LdcCompensator::new(20.0, 700.0, 5.0, 3.0, 7.5, 120.0, 2.0, 0, -16, 16).unwrap(),
    )
    .unwrap()
    .with_delay_seconds(15.0, 2.0),
    RegControlSpec::new(
      "creg2a",
      129,
      [0],
      2,
      0.006250000000000002,
      LdcCompensator::new(20.0, 50.0, 5.0, 0.4, 0.4, 120.0, 2.0, 0, -16, 16).unwrap(),
    )
    .unwrap()
    .with_delay_seconds(15.0, 2.0),
    RegControlSpec::new(
      "creg3a",
      128,
      [0],
      2,
      0.006250000000000002,
      LdcCompensator::new(20.0, 50.0, 5.0, 0.4, 0.4, 120.0, 1.0, 0, -16, 16).unwrap(),
    )
    .unwrap()
    .with_delay_seconds(15.0, 2.0),
    RegControlSpec::new(
      "creg3c",
      128,
      [2],
      2,
      0.006250000000000002,
      LdcCompensator::new(20.0, 50.0, 5.0, 0.4, 0.4, 120.0, 1.0, 0, -16, 16).unwrap(),
    )
    .unwrap()
    .with_delay_seconds(15.0, 2.0),
    RegControlSpec::new(
      "creg4a",
      127,
      [0],
      2,
      0.006250000000000002,
      LdcCompensator::new(20.0, 300.0, 5.0, 0.6, 1.3, 124.0, 2.0, 0, -16, 16).unwrap(),
    )
    .unwrap()
    .with_delay_seconds(15.0, 2.0),
    RegControlSpec::new(
      "creg4b",
      127,
      [1],
      2,
      0.006250000000000002,
      LdcCompensator::new(20.0, 300.0, 5.0, 1.4, 2.6, 124.0, 2.0, 0, -16, 16).unwrap(),
    )
    .unwrap()
    .with_delay_seconds(15.0, 2.0),
    RegControlSpec::new(
      "creg4c",
      127,
      [2],
      2,
      0.006250000000000002,
      LdcCompensator::new(20.0, 300.0, 5.0, 0.2, 1.4, 124.0, 2.0, 0, -16, 16).unwrap(),
    )
    .unwrap()
    .with_delay_seconds(15.0, 2.0),
  ]
}

///|
/// 全模型加 RegControl 闭环（稳态抽头步进）：返回最终网络、最终潮流解、
/// 每个控制器最终档位与入带/终止状态。
pub fn case_ieee123_full_regulated(
  max_control_steps : Int32,
) -> Result[RegControlRun, RegControlErr] {
  let base = case_ieee123_full()
  let topo = match build_topology(base) {
    Ok(t) => t
    Err(e) => return Err(RegControlErr::Control(e.describe()))
  }
  let zone = match ZoneBase::new(4.16, 5000.0) {
    Ok(z) => z
    Err(e) => return Err(RegControlErr::Control(e))
  }
  run_regcontrol(
    base,
    topo,
    ieee123_full_regcontrol_specs(),
    zone,
    1.0e-10,
    300,
    max_control_steps,
  )
}
