// dist/ieee34.mbt — 官方 IEEE 34 节点算例（Mod 2，跨 69/24.9/4.16 kV 三电压等级）。
//
// **由 scripts/gen_ieee34.py 生成，不要手改。**
// 数据源：cases/ieee34/ieee34Mod2.dss（官方三线模型，56 母线 / 51 线路 /
// 8 台变压器（SubXF Δ-Y、XFM1 Y-Y + 6 台单相调节器合并为 2 条支路）/
// 6 个 RegControl / 38 条负荷 / 2 组电容），由 scripts/ieee34_loader.py
// 通过 opendssdirect 逐元件读取，无手工抄数。
// 接入项：线路 3×3 相阻抗与 CMatrix 充电、Model=2/5 的 ZIP 电压特性、
// Vsource 串联序阻抗、SubXF 的 Δ-Y 组别相移与零序阻断、6 路 RegControl 闭环。

///|
/// 官方 IEEE 34（Mod 2）元件清单计数（由 OpenDSS 逐元件读取，缺一类即测试失败）。
pub struct Ieee34Counts {
  buses : Int32
  lines : Int32
  transformers : Int32
  regulators : Int32
  regcontrols : Int32
  capacitors : Int32
  loads : Int32
  loads_wye : Int32
  loads_delta : Int32
  loads_model1 : Int32
  loads_model2 : Int32
  loads_model5 : Int32
  loads_three_phase : Int32
  loads_single_phase : Int32
  regulator_banks : Int32
  transformer_branches : Int32
  network_edges : Int32
  line_charging_edges : Int32
  loads_model1_constant_power : Int32
  loads_model2_zip : Int32
  loads_model5_zip : Int32
  loads_zip_applied : Int32
  regulators_fixed_default_tap : Int32
  regulators_dynamic : Int32
  regcontrols_closed_loop : Int32
  source_series_impedance_modeled : Int32
  station_transformers_delta_wye : Int32
  station_transformers_wye_wye : Int32
}

///|
pub fn Ieee34Counts::buses(self : Ieee34Counts) -> Int32 {
  self.buses
}

///|
pub fn Ieee34Counts::lines(self : Ieee34Counts) -> Int32 {
  self.lines
}

///|
pub fn Ieee34Counts::transformers(self : Ieee34Counts) -> Int32 {
  self.transformers
}

///|
pub fn Ieee34Counts::regulators(self : Ieee34Counts) -> Int32 {
  self.regulators
}

///|
pub fn Ieee34Counts::regcontrols(self : Ieee34Counts) -> Int32 {
  self.regcontrols
}

///|
pub fn Ieee34Counts::capacitors(self : Ieee34Counts) -> Int32 {
  self.capacitors
}

///|
pub fn Ieee34Counts::loads(self : Ieee34Counts) -> Int32 {
  self.loads
}

///|
pub fn Ieee34Counts::loads_wye(self : Ieee34Counts) -> Int32 {
  self.loads_wye
}

///|
pub fn Ieee34Counts::loads_delta(self : Ieee34Counts) -> Int32 {
  self.loads_delta
}

///|
pub fn Ieee34Counts::loads_model1(self : Ieee34Counts) -> Int32 {
  self.loads_model1
}

///|
pub fn Ieee34Counts::loads_model2(self : Ieee34Counts) -> Int32 {
  self.loads_model2
}

///|
pub fn Ieee34Counts::loads_model5(self : Ieee34Counts) -> Int32 {
  self.loads_model5
}

///|
pub fn Ieee34Counts::loads_three_phase(self : Ieee34Counts) -> Int32 {
  self.loads_three_phase
}

///|
pub fn Ieee34Counts::loads_single_phase(self : Ieee34Counts) -> Int32 {
  self.loads_single_phase
}

///|
pub fn Ieee34Counts::regulator_banks(self : Ieee34Counts) -> Int32 {
  self.regulator_banks
}

///|
pub fn Ieee34Counts::transformer_branches(self : Ieee34Counts) -> Int32 {
  self.transformer_branches
}

///|
pub fn Ieee34Counts::network_edges(self : Ieee34Counts) -> Int32 {
  self.network_edges
}

///|
pub fn Ieee34Counts::line_charging_edges(self : Ieee34Counts) -> Int32 {
  self.line_charging_edges
}

///|
pub fn Ieee34Counts::loads_model1_constant_power(self : Ieee34Counts) -> Int32 {
  self.loads_model1_constant_power
}

///|
pub fn Ieee34Counts::loads_model2_zip(self : Ieee34Counts) -> Int32 {
  self.loads_model2_zip
}

///|
pub fn Ieee34Counts::loads_model5_zip(self : Ieee34Counts) -> Int32 {
  self.loads_model5_zip
}

///|
pub fn Ieee34Counts::loads_zip_applied(self : Ieee34Counts) -> Int32 {
  self.loads_zip_applied
}

///|
pub fn Ieee34Counts::regulators_fixed_default_tap(self : Ieee34Counts) -> Int32 {
  self.regulators_fixed_default_tap
}

///|
pub fn Ieee34Counts::regulators_dynamic(self : Ieee34Counts) -> Int32 {
  self.regulators_dynamic
}

///|
pub fn Ieee34Counts::regcontrols_closed_loop(self : Ieee34Counts) -> Int32 {
  self.regcontrols_closed_loop
}

///|
pub fn Ieee34Counts::source_series_impedance_modeled(
  self : Ieee34Counts,
) -> Int32 {
  self.source_series_impedance_modeled
}

///|
pub fn Ieee34Counts::station_transformers_delta_wye(
  self : Ieee34Counts,
) -> Int32 {
  self.station_transformers_delta_wye
}

///|
pub fn Ieee34Counts::station_transformers_wye_wye(self : Ieee34Counts) -> Int32 {
  self.station_transformers_wye_wye
}

///|
pub fn ieee34_counts() -> Ieee34Counts {
  {
    buses: 56,
    lines: 51,
    transformers: 8,
    regulators: 6,
    regcontrols: 6,
    capacitors: 2,
    loads: 38,
    loads_wye: 18,
    loads_delta: 20,
    loads_model1: 20,
    loads_model2: 11,
    loads_model5: 7,
    loads_three_phase: 5,
    loads_single_phase: 33,
    regulator_banks: 2,
    transformer_branches: 4,
    network_edges: 55,
    line_charging_edges: 51,
    loads_model1_constant_power: 20,
    loads_model2_zip: 11,
    loads_model5_zip: 7,
    loads_zip_applied: 18,
    regulators_fixed_default_tap: 0,
    regulators_dynamic: 6,
    regcontrols_closed_loop: 6,
    source_series_impedance_modeled: 1,
    station_transformers_delta_wye: 1,
    station_transformers_wye_wye: 1,
  }
}

///|
/// 56 个官方母线名，与节点表下标一致。
pub fn ieee34_bus_names() -> Array[String] {
  [
    "800", "802", "806", "808", "810", "812", "814", "814r", "816", "818", "820",
    "822", "824", "826", "828", "830", "832", "834", "836", "838", "840", "842",
    "844", "846", "848", "850", "852", "852r", "854", "856", "858", "860", "862",
    "864", "888", "890", "mid806", "mid810", "mid820", "mid822", "mid824", "mid826",
    "mid828", "mid830", "mid834", "mid836", "mid838", "mid840", "mid844", "mid846",
    "mid848", "mid856", "mid858", "mid860", "mid864", "sourcebus",
  ]
}

///|
/// 按官方母线名找节点表下标（找不到返回 None）。
pub fn ieee34_bus_index(name : String) -> Int32? {
  let names = ieee34_bus_names()
  for i, n in names {
    if n == name {
      return Some(i)
    }
  }
  None
}

///|
/// 51 条官方 line 元件名，与支路表前 51 条一致。
pub fn ieee34_line_names() -> Array[String] {
  [
    "l1", "l10a", "l10b", "l11a", "l11b", "l12a", "l12b", "l13a", "l13b", "l14a",
    "l14b", "l15", "l16a", "l16b", "l17a", "l17b", "l18", "l19a", "l19b", "l20",
    "l21a", "l21b", "l22a", "l22b", "l23a", "l23b", "l24", "l25", "l26a", "l26b",
    "l27", "l28a", "l28b", "l29a", "l29b", "l2a", "l2b", "l3", "l30a", "l30b", "l31a",
    "l31b", "l32", "l4a", "l4b", "l5", "l6", "l7", "l8", "l9a", "l9b",
  ]
}

///|
/// 每条 line 的电流方向符号：+1 表示生成网支路方向与 OpenDSS Bus1->Bus2 一致，-1 相反。
pub fn ieee34_line_sign() -> Array[Int32] {
  [
    1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1,
    1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1,
  ]
}

///|
fn ieee34_base_net() -> DistNet {
  let zero = @model.cx(0.0, 0.0)
  let nodes = [
    DistNode::make_with_shunt_delta(
      0,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 800
    DistNode::make_with_shunt_delta(
      1,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 802
    DistNode::make_with_shunt_delta(
      2,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 806
    DistNode::make_with_shunt_delta(
      3,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 808
    DistNode::make_with_shunt_delta(
      4,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 810
    DistNode::make_with_shunt_delta(
      5,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 812
    DistNode::make_with_shunt_delta(
      6,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 814
    DistNode::make_with_shunt_delta(
      7,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 814r
    DistNode::make_with_shunt_delta(
      8,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 816
    DistNode::make_with_shunt_delta(
      9,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 818
    DistNode::make_with_shunt_delta(
      10,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 820
    DistNode::make_with_shunt_delta(
      11,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 822
    DistNode::make_with_shunt_delta(
      12,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 824
    DistNode::make_with_shunt_delta(
      13,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 826
    DistNode::make_with_shunt_delta(
      14,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 828
    DistNode::make_with_shunt_delta(
      15,
      Phasor::zero(),
      Phasor::zero(),
      phasor(
        @model.cx(0.006, 0.003),
        @model.cx(0.006, 0.003),
        @model.cx(0.015, 0.006),
      ),
    ).with_load_zip(LoadZip::new(0.0, 0.0, 1.0, 1.7320508075688772).unwrap()), // 830
    DistNode::make_with_shunt_delta(
      16,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 832
    DistNode::make_with_shunt_delta(
      17,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 834
    DistNode::make_with_shunt_delta(
      18,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 836
    DistNode::make_with_shunt_delta(
      19,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 838
    DistNode::make_with_shunt_delta(
      20,
      phasor(
        @model.cx(0.0054, 0.0042),
        @model.cx(0.0054, 0.0042),
        @model.cx(0.0054, 0.0042),
      ),
      Phasor::zero(),
      Phasor::zero(),
    ).with_load_zip(LoadZip::new(0.0, 1.0, 0.0, 1.0).unwrap()), // 840
    DistNode::make_with_shunt_delta(
      21,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 842
    DistNode::make_with_shunt_delta(
      22,
      phasor(
        @model.cx(0.081, 0.063),
        @model.cx(0.081, 0.063),
        @model.cx(0.081, 0.063),
      ),
      phasor(@model.cx(0.0, 0.06), @model.cx(0.0, 0.06), @model.cx(0.0, 0.06)),
      Phasor::zero(),
    ).with_load_zip(LoadZip::new(0.0, 0.0, 1.0, 1.0).unwrap()), // 844
    DistNode::make_with_shunt_delta(
      23,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 846
    DistNode::make_with_shunt_delta(
      24,
      Phasor::zero(),
      phasor(@model.cx(0.0, 0.09), @model.cx(0.0, 0.09), @model.cx(0.0, 0.09)),
      phasor(
        @model.cx(0.012, 0.0096),
        @model.cx(0.012, 0.0096),
        @model.cx(0.012, 0.0096),
      ),
    ), // 848
    DistNode::make_with_shunt_delta(
      25,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 850
    DistNode::make_with_shunt_delta(
      26,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 852
    DistNode::make_with_shunt_delta(
      27,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 852r
    DistNode::make_with_shunt_delta(
      28,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 854
    DistNode::make_with_shunt_delta(
      29,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 856
    DistNode::make_with_shunt_delta(
      30,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 858
    DistNode::make_with_shunt_delta(
      31,
      phasor(
        @model.cx(0.012, 0.0096),
        @model.cx(0.012, 0.0096),
        @model.cx(0.012, 0.0096),
      ),
      Phasor::zero(),
      Phasor::zero(),
    ), // 860
    DistNode::make_with_shunt_delta(
      32,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 862
    DistNode::make_with_shunt_delta(
      33,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 864
    DistNode::make_with_shunt_delta(
      34,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // 888
    DistNode::make_with_shunt_delta(
      35,
      Phasor::zero(),
      Phasor::zero(),
      phasor(
        @model.cx(0.09, 0.045),
        @model.cx(0.09, 0.045),
        @model.cx(0.09, 0.045),
      ),
    ).with_load_zip(LoadZip::new(0.0, 1.0, 0.0, 1.7320508075688772).unwrap()), // 890
    DistNode::make_with_shunt_delta(
      36,
      phasor(zero, @model.cx(0.018, 0.009), @model.cx(0.015, 0.0084)),
      Phasor::zero(),
      Phasor::zero(),
    ), // mid806
    DistNode::make_with_shunt_delta(
      37,
      phasor(zero, @model.cx(0.0096, 0.0048), zero),
      Phasor::zero(),
      Phasor::zero(),
    ).with_load_zip(LoadZip::new(0.0, 1.0, 0.0, 0.9999984903457904).unwrap()), // mid810
    DistNode::make_with_shunt_delta(
      38,
      phasor(@model.cx(0.0204, 0.0102), zero, zero),
      Phasor::zero(),
      Phasor::zero(),
    ).with_load_zip(LoadZip::new(0.0, 0.0, 1.0, 0.9999984903457904).unwrap()), // mid820
    DistNode::make_with_shunt_delta(
      39,
      phasor(@model.cx(0.081, 0.042), zero, zero),
      Phasor::zero(),
      Phasor::zero(),
    ), // mid822
    DistNode::make_with_shunt_delta(
      40,
      Phasor::zero(),
      Phasor::zero(),
      phasor(zero, @model.cx(0.003, 0.0012), zero),
    ).with_load_zip(LoadZip::new(0.0, 1.0, 0.0, 1.7320508075688772).unwrap()), // mid824
    DistNode::make_with_shunt_delta(
      41,
      phasor(zero, @model.cx(0.024, 0.012), zero),
      Phasor::zero(),
      Phasor::zero(),
    ).with_load_zip(LoadZip::new(0.0, 1.0, 0.0, 0.9999984903457904).unwrap()), // mid826
    DistNode::make_with_shunt_delta(
      42,
      phasor(zero, zero, @model.cx(0.0024, 0.0012)),
      Phasor::zero(),
      Phasor::zero(),
    ), // mid828
    DistNode::make_with_shunt_delta(
      43,
      phasor(@model.cx(0.0042, 0.0018), zero, zero),
      Phasor::zero(),
      Phasor::zero(),
    ), // mid830
    DistNode::make_with_shunt_delta(
      44,
      Phasor::zero(),
      Phasor::zero(),
      phasor(
        @model.cx(0.0024, 0.0012),
        @model.cx(0.009, 0.0048),
        @model.cx(0.0078, 0.0042),
      ),
    ), // mid834
    DistNode::make_with_shunt_delta(
      45,
      Phasor::zero(),
      Phasor::zero(),
      phasor(
        @model.cx(0.018, 0.009),
        @model.cx(0.006, 0.0036),
        @model.cx(0.0252, 0.0132),
      ),
    ), // mid836
    DistNode::make_with_shunt_delta(
      46,
      phasor(zero, @model.cx(0.0168, 0.0084), zero),
      Phasor::zero(),
      Phasor::zero(),
    ), // mid838
    DistNode::make_with_shunt_delta(
      47,
      Phasor::zero(),
      Phasor::zero(),
      phasor(@model.cx(0.0108, 0.0054), @model.cx(0.0132, 0.0066), zero),
    ).with_load_zip(LoadZip::new(0.0, 1.0, 0.0, 1.7320508075688772).unwrap()), // mid840
    DistNode::make_with_shunt_delta(
      48,
      phasor(@model.cx(0.0054, 0.003), zero, zero),
      Phasor::zero(),
      Phasor::zero(),
    ), // mid844
    DistNode::make_with_shunt_delta(
      49,
      phasor(zero, @model.cx(0.015, 0.0072), @model.cx(0.012, 0.0066)),
      Phasor::zero(),
      Phasor::zero(),
    ), // mid846
    DistNode::make_with_shunt_delta(
      50,
      phasor(zero, @model.cx(0.0138, 0.0066), zero),
      Phasor::zero(),
      Phasor::zero(),
    ), // mid848
    DistNode::make_with_shunt_delta(
      51,
      phasor(zero, @model.cx(0.0024, 0.0012), zero),
      Phasor::zero(),
      Phasor::zero(),
    ), // mid856
    DistNode::make_with_shunt_delta(
      52,
      Phasor::zero(),
      Phasor::zero(),
      phasor(
        @model.cx(0.0042, 0.0018),
        @model.cx(0.0012, 0.0006),
        @model.cx(0.0036, 0.0018),
      ),
    ).with_load_zip(LoadZip::new(0.0, 0.0, 1.0, 1.7320508075688772).unwrap()), // mid858
    DistNode::make_with_shunt_delta(
      53,
      Phasor::zero(),
      Phasor::zero(),
      phasor(
        @model.cx(0.0096, 0.0048),
        @model.cx(0.012, 0.006),
        @model.cx(0.066, 0.033),
      ),
    ).with_load_zip(LoadZip::new(0.0, 0.0, 1.0, 1.7320508075688772).unwrap()), // mid860
    DistNode::make_with_shunt_delta(
      54,
      phasor(@model.cx(0.0012, 0.0006), zero, zero),
      Phasor::zero(),
      Phasor::zero(),
    ), // mid864
    DistNode::make_with_shunt_delta(
      55,
      Phasor::zero(),
      Phasor::zero(),
      Phasor::zero(),
    ), // sourcebus
  ]
  // regulator_bank 814 -> 814r active=[1, 2, 3] taps=[1.0, 1.0, 1.0] shift=0.0 blocked=False
  let tx_0 = match
    TxSpec::new(
      1.0,
      z3_symmetric(
        @model.cx(1.6666616344897663e-6, 8.333308172448832e-5),
        @model.cx(1.6666616344897663e-6, 8.333308172448832e-5),
        @model.cx(1.6666616344897663e-6, 8.333308172448832e-5),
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
  // regulator_bank 852 -> 852r active=[1, 2, 3] taps=[1.0, 1.0, 1.0] shift=0.0 blocked=False
  let tx_1 = match
    TxSpec::new(
      1.0,
      z3_symmetric(
        @model.cx(1.6666616344897663e-6, 8.333308172448832e-5),
        @model.cx(1.6666616344897663e-6, 8.333308172448832e-5),
        @model.cx(1.6666616344897663e-6, 8.333308172448832e-5),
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
  // subxf sourcebus -> 800 active=[1, 2, 3] taps=[1.0, 1.0, 1.0] shift=-30.0 blocked=True
  let tx_2 = match
    TxSpec::new(
      1.0,
      z3_symmetric(
        @model.cx(2.0e-6, 2.0e-6),
        @model.cx(2.0e-6, 2.0e-6),
        @model.cx(2.0e-6, 2.0e-6),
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
      .with_phase_shift(-30.0)
      .with_zero_sequence_blocked(true)
    Err(_) => TxSpec::disabled()
  }
  // xfm1 832 -> 888 active=[1, 2, 3] taps=[1.0, 1.0, 1.0] shift=0.0 blocked=False
  let tx_3 = match
    TxSpec::new(
      1.0,
      z3_symmetric(
        @model.cx(0.19000000000000003, 0.4080000000000001),
        @model.cx(0.19000000000000003, 0.4080000000000001),
        @model.cx(0.19000000000000003, 0.4080000000000001),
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
  let edges = [
    DistEdge::make(
      0,
      1,
      z3_symmetric(
        @model.cx(0.0052677302820922246, 0.005257878898243577),
        @model.cx(0.005216503106885375, 0.005346935379106789),
        @model.cx(0.005238570198383898, 0.00530831797938743),
        @model.cx(0.0008279100406445059, 0.0022772451705617655),
        @model.cx(0.0008393376334252674, 0.0019761869758552287),
        @model.cx(0.0008141181032563992, 0.001809107559878067),
      ),
    ), // l1
    DistEdge::make(
      9,
      38,
      z3_symmetric(
        @model.cx(0.10293993322688345, 0.054623158295833946),
        zero,
        zero,
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(1).open_phase(2)), // l10a
    DistEdge::make(
      38,
      10,
      z3_symmetric(
        @model.cx(0.10293993322688345, 0.054623158295833946),
        zero,
        zero,
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(1).open_phase(2)), // l10b
    DistEdge::make(
      10,
      39,
      z3_symmetric(
        @model.cx(0.029374759761939328, 0.015587169158561962),
        zero,
        zero,
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(1).open_phase(2)), // l11a
    DistEdge::make(
      39,
      11,
      z3_symmetric(
        @model.cx(0.029374759761939328, 0.015587169158561962),
        zero,
        zero,
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(1).open_phase(2)), // l11b
    DistEdge::make(
      12,
      41,
      z3_symmetric(
        zero,
        @model.cx(0.006477840034838148, 0.0034373451637876814),
        zero,
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(0).open_phase(2)), // l12a
    DistEdge::make(
      41,
      13,
      z3_symmetric(
        zero,
        @model.cx(0.006477840034838148, 0.0034373451637876814),
        zero,
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(0).open_phase(2)), // l12b
    DistEdge::make(
      12,
      42,
      z3_symmetric(
        @model.cx(0.0012380665413461074, 0.0009054564353800747),
        @model.cx(0.0012288933033338173, 0.0009161050926597959),
        @model.cx(0.0012328705104756377, 0.0009114863966710214),
        @model.cx(0.00014927361978032613, 0.0004132448018580346),
        @model.cx(0.00015132637054241063, 0.00036506925872163356),
        @model.cx(0.00014677182513185273, 0.00033600997483911553),
      ),
    ), // l13a
    DistEdge::make(
      42,
      14,
      z3_symmetric(
        @model.cx(0.0012380665413461074, 0.0009054564353800747),
        @model.cx(0.0012288933033338173, 0.0009161050926597959),
        @model.cx(0.0012328705104756377, 0.0009114863966710214),
        @model.cx(0.00014927361978032613, 0.0004132448018580346),
        @model.cx(0.00015132637054241063, 0.00036506925872163356),
        @model.cx(0.00014677182513185273, 0.00033600997483911553),
      ),
    ), // l13b
    DistEdge::make(
      14,
      43,
      z3_symmetric(
        @model.cx(0.03012628583942195, 0.02203277326091515),
        @model.cx(0.02990307038112289, 0.022291890588055037),
        @model.cx(0.029999849088240518, 0.02217950231899486),
        @model.cx(0.003632324747987937, 0.010055623511878843),
        @model.cx(0.003682275016531992, 0.008883351962226416),
        @model.cx(0.0035714477448750837, 0.008176242721085147),
      ),
    ), // l14a
    DistEdge::make(
      43,
      15,
      z3_symmetric(
        @model.cx(0.03012628583942195, 0.02203277326091515),
        @model.cx(0.02990307038112289, 0.022291890588055037),
        @model.cx(0.029999849088240518, 0.02217950231899486),
        @model.cx(0.003632324747987937, 0.010055623511878843),
        @model.cx(0.003682275016531992, 0.008883351962226416),
        @model.cx(0.0035714477448750837, 0.008176242721085147),
      ),
    ), // l14b
    DistEdge::make(
      15,
      28,
      z3_symmetric(
        @model.cx(0.0015328442892856568, 0.0011210413009467592),
        @model.cx(0.0015214869469847264, 0.0011342253528168903),
        @model.cx(0.0015264111082079325, 0.0011285069673069791),
        @model.cx(0.00018481495782326094, 0.0005116364213480429),
        @model.cx(0.0001873564587667941, 0.000451990510798213),
        @model.cx(0.00018171749778229387, 0.00041601234980080974),
      ),
    ), // l15
    DistEdge::make(
      16,
      52,
      z3_symmetric(
        @model.cx(0.007222054824518961, 0.005281829206383769),
        @model.cx(0.007168544269447269, 0.00534394637384881),
        @model.cx(0.00719174464444122, 0.005317003980580959),
        @model.cx(0.0008707627820519026, 0.0024105946775052024),
        @model.cx(0.0008827371614973954, 0.002129570675876196),
        @model.cx(0.0008561689799358077, 0.0019600581865615078),
      ),
    ), // l16a
    DistEdge::make(
      52,
      30,
      z3_symmetric(
        @model.cx(0.007222054824518961, 0.005281829206383769),
        @model.cx(0.007168544269447269, 0.00534394637384881),
        @model.cx(0.00719174464444122, 0.005317003980580959),
        @model.cx(0.0008707627820519026, 0.0024105946775052024),
        @model.cx(0.0008827371614973954, 0.002129570675876196),
        @model.cx(0.0008561689799358077, 0.0019600581865615078),
      ),
    ), // l16b
    DistEdge::make(
      17,
      53,
      z3_symmetric(
        @model.cx(0.002977255254189449, 0.002177407142223513),
        @model.cx(0.0029551958008741798, 0.0022030146275866525),
        @model.cx(0.0029647600370961763, 0.002191907763423171),
        @model.cx(0.0003589675142336415, 0.0009937553568490833),
        @model.cx(0.0003639038910662732, 0.0008779046459734522),
        @model.cx(0.0003529512937694554, 0.0008080239871131112),
      ),
    ), // l17a
    DistEdge::make(
      53,
      31,
      z3_symmetric(
        @model.cx(0.002977255254189449, 0.002177407142223513),
        @model.cx(0.0029551958008741798, 0.0022030146275866525),
        @model.cx(0.0029647600370961763, 0.002191907763423171),
        @model.cx(0.0003589675142336415, 0.0009937553568490833),
        @model.cx(0.0003639038910662732, 0.0008779046459734522),
        @model.cx(0.0003529512937694554, 0.0008080239871131112),
      ),
    ), // l17b
    DistEdge::make(
      17,
      21,
      z3_symmetric(
        @model.cx(0.0008253776942307384, 0.0006036376235867165),
        @model.cx(0.000819262202222545, 0.000610736728439864),
        @model.cx(0.0008219136736504251, 0.000607657597780681),
        @model.cx(9.951574652021744e-5, 0.0002754965345720231),
        @model.cx(0.00010088424702827376, 0.0002433795058144224),
        @model.cx(9.784788342123517e-5, 0.00022400664989274372),
      ),
    ), // l18
    DistEdge::make(
      18,
      47,
      z3_symmetric(
        @model.cx(0.0012675443161400625, 0.0009270149219367431),
        @model.cx(0.0012581526676989083, 0.0009379171186755053),
        @model.cx(0.0012622245702488672, 0.0009331884537346172),
        @model.cx(0.00015282775358461964, 0.0004230839638070354),
        @model.cx(0.000154929379364849, 0.0003737613839292915),
        @model.cx(0.00015026639239689685, 0.00034401021233528494),
      ),
    ), // l19a
    DistEdge::make(
      47,
      20,
      z3_symmetric(
        @model.cx(0.0012675443161400625, 0.0009270149219367431),
        @model.cx(0.0012581526676989083, 0.0009379171186755053),
        @model.cx(0.0012622245702488672, 0.0009331884537346172),
        @model.cx(0.00015282775358461964, 0.0004230839638070354),
        @model.cx(0.000154929379364849, 0.0003737613839292915),
        @model.cx(0.00015026639239689685, 0.00034401021233528494),
      ),
    ), // l19b
    DistEdge::make(
      18,
      32,
      z3_symmetric(
        @model.cx(0.0008253776942307384, 0.0006036376235867165),
        @model.cx(0.000819262202222545, 0.000610736728439864),
        @model.cx(0.0008219136736504251, 0.000607657597780681),
        @model.cx(9.951574652021744e-5, 0.0002754965345720231),
        @model.cx(0.00010088424702827376, 0.0002433795058144224),
        @model.cx(9.784788342123517e-5, 0.00022400664989274372),
      ),
    ), // l20
    DistEdge::make(
      21,
      48,
      z3_symmetric(
        @model.cx(0.0019897497985919585, 0.00145519784257512),
        @model.cx(0.0019750070946436354, 0.0014723117560603866),
        @model.cx(0.001981399034692989, 0.001464888851792713),
        @model.cx(0.00023990403178980992, 0.0006641434315575557),
        @model.cx(0.00024320309551458853, 0.0005867184515169112),
        @model.cx(0.00023588329039047763, 0.0005400160309914357),
      ),
    ), // l21a
    DistEdge::make(
      48,
      22,
      z3_symmetric(
        @model.cx(0.0019897497985919585, 0.00145519784257512),
        @model.cx(0.0019750070946436354, 0.0014723117560603866),
        @model.cx(0.001981399034692989, 0.001464888851792713),
        @model.cx(0.00023990403178980992, 0.0006641434315575557),
        @model.cx(0.00024320309551458853, 0.0005867184515169112),
        @model.cx(0.00023588329039047763, 0.0005400160309914357),
      ),
    ), // l21b
    DistEdge::make(
      22,
      49,
      z3_symmetric(
        @model.cx(0.005364955012499799, 0.0039236445533136575),
        @model.cx(0.005325204314446543, 0.003969788734859116),
        @model.cx(0.005342438878727763, 0.003949774385574427),
        @model.cx(0.0006468523523814133, 0.0017907274747181502),
        @model.cx(0.0006557476056837794, 0.0015819667877937456),
        @model.cx(0.0006360112422380286, 0.001456043224302834),
      ),
    ), // l22a
    DistEdge::make(
      49,
      23,
      z3_symmetric(
        @model.cx(0.005364955012499799, 0.0039236445533136575),
        @model.cx(0.005325204314446543, 0.003969788734859116),
        @model.cx(0.005342438878727763, 0.003949774385574427),
        @model.cx(0.0006468523523814133, 0.0017907274747181502),
        @model.cx(0.0006557476056837794, 0.0015819667877937456),
        @model.cx(0.0006360112422380286, 0.001456043224302834),
      ),
    ), // l22b
    DistEdge::make(
      23,
      50,
      z3_symmetric(
        @model.cx(0.000781161032039806, 0.0005712998937517137),
        @model.cx(0.0007753731556749086, 0.0005780186894162999),
        @model.cx(0.000777882583990581, 0.0005751045121852875),
        @model.cx(9.418454581377722e-5, 0.00026073779164852184),
        @model.cx(9.547973379461623e-5, 0.00023034131800293546),
        @model.cx(9.2606032523669e-5, 0.0002120062936484896),
      ),
    ), // l23a
    DistEdge::make(
      50,
      24,
      z3_symmetric(
        @model.cx(0.000781161032039806, 0.0005712998937517137),
        @model.cx(0.0007753731556749086, 0.0005780186894162999),
        @model.cx(0.000777882583990581, 0.0005751045121852875),
        @model.cx(9.418454581377722e-5, 0.00026073779164852184),
        @model.cx(9.547973379461623e-5, 0.00023034131800293546),
        @model.cx(9.2606032523669e-5, 0.0002120062936484896),
      ),
    ), // l23b
    DistEdge::make(
      25,
      8,
      z3_symmetric(
        @model.cx(0.0009138110186126032, 0.0006683130832567217),
        @model.cx(0.0009070402953178175, 0.0006761728064869923),
        @model.cx(0.0009099758529701135, 0.0006727637689714683),
        @model.cx(0.00011017814793309787, 0.00030501402041902556),
        @model.cx(0.0001116932734955888, 0.0002694558814373962),
        @model.cx(0.0001083315852163675, 0.00024800736238125197),
      ),
    ), // l24
    DistEdge::make(
      27,
      16,
      z3_symmetric(
        @model.cx(2.9477774793954942e-5, 2.1558486556668442e-5),
        @model.cx(2.925936436509089e-5, 2.181202601570943e-5),
        @model.cx(2.9354059773229468e-5, 2.170205706359575e-5),
        @model.cx(3.5541338042934798e-6, 9.839161949000826e-6),
        @model.cx(3.6030088224383485e-6, 8.692125207657943e-6),
        @model.cx(3.4945672650441128e-6, 8.00023749616942e-6),
      ),
    ), // l25
    DistEdge::make(
      28,
      51,
      z3_symmetric(
        zero,
        @model.cx(0.04987723036725215, 0.026466423323817358),
        zero,
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(0).open_phase(2)), // l26a
    DistEdge::make(
      51,
      29,
      z3_symmetric(
        zero,
        @model.cx(0.04987723036725215, 0.026466423323817358),
        zero,
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(0).open_phase(2)), // l26b
    DistEdge::make(
      28,
      26,
      z3_symmetric(
        @model.cx(0.10856664456613604, 0.07939990598820988),
        @model.cx(0.10776223895662974, 0.08033369181585782),
        @model.cx(0.10811100214480412, 0.07992867616522314),
        @model.cx(0.013089874801212886, 0.036237633458170035),
        @model.cx(0.013269881493040437, 0.0320130971398042),
        @model.cx(0.012870491237157467, 0.029464874698391968),
      ),
    ), // l27
    DistEdge::make(
      30,
      54,
      z3_symmetric(
        @model.cx(0.0034633996225867333, 0.0018377885034112358),
        zero,
        zero,
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(1).open_phase(2)), // l28a
    DistEdge::make(
      54,
      33,
      z3_symmetric(
        @model.cx(0.0034633996225867333, 0.0018377885034112358),
        zero,
        zero,
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(1).open_phase(2)), // l28b
    DistEdge::make(
      30,
      44,
      z3_symmetric(
        @model.cx(0.008592771352437864, 0.006284298831268851),
        @model.cx(0.008529104712423994, 0.006358205583579298),
        @model.cx(0.00855670842389639, 0.006326149634038161),
        @model.cx(0.0010360300039515494, 0.0028681157081337405),
        @model.cx(0.0010502770717407785, 0.0025337544980322904),
        @model.cx(0.0010186663577603588, 0.0023320692301333854),
      ),
    ), // l29a
    DistEdge::make(
      44,
      17,
      z3_symmetric(
        @model.cx(0.008592771352437864, 0.006284298831268851),
        @model.cx(0.008529104712423994, 0.006358205583579298),
        @model.cx(0.00855670842389639, 0.006326149634038161),
        @model.cx(0.0010360300039515494, 0.0028681157081337405),
        @model.cx(0.0010502770717407785, 0.0025337544980322904),
        @model.cx(0.0010186663577603588, 0.0023320692301333854),
      ),
    ), // l29b
    DistEdge::make(
      1,
      36,
      z3_symmetric(
        @model.cx(0.0017661188736471994, 0.0017628159872018197),
        @model.cx(0.0017489438711069181, 0.0017926740709020826),
        @model.cx(0.0017563423339542912, 0.0017797267644070259),
        @model.cx(0.0002775744903711231, 0.0007634949893550104),
        @model.cx(0.00028140583446234745, 0.0006625588116723924),
        @model.cx(0.0002729504493475912, 0.0006065418756955533),
      ),
    ), // l2a
    DistEdge::make(
      36,
      2,
      z3_symmetric(
        @model.cx(0.0017661188736471994, 0.0017628159872018197),
        @model.cx(0.0017489438711069181, 0.0017926740709020826),
        @model.cx(0.0017563423339542912, 0.0017797267644070259),
        @model.cx(0.0002775744903711231, 0.0007634949893550104),
        @model.cx(0.00028140583446234745, 0.0006625588116723924),
        @model.cx(0.0002729504493475912, 0.0006065418756955533),
      ),
    ), // l2b
    DistEdge::make(
      2,
      3,
      z3_symmetric(
        @model.cx(0.06580579340768698, 0.06568272747689555),
        @model.cx(0.06516585082748666, 0.06679524312736891),
        @model.cx(0.06544151840849341, 0.06631282499056466),
        @model.cx(0.010342457600764505, 0.028447911568684377),
        @model.cx(0.010485213924533476, 0.024687017919307757),
        @model.cx(0.01017016529765649, 0.022599820408864373),
      ),
    ), // l3
    DistEdge::make(
      31,
      45,
      z3_symmetric(
        @model.cx(0.003950021822389962, 0.0028888371985935717),
        @model.cx(0.003920754824922179, 0.0029228114861050637),
        @model.cx(0.0039334440096127484, 0.002908075646521831),
        @model.cx(0.00047625392977532633, 0.0013184477011661106),
        @model.cx(0.0004828031822067387, 0.0011647447778261643),
        @model.cx(0.00046827201351591115, 0.001072031824486702),
      ),
    ), // l30a
    DistEdge::make(
      45,
      18,
      z3_symmetric(
        @model.cx(0.003950021822389962, 0.0028888371985935717),
        @model.cx(0.003920754824922179, 0.0029228114861050637),
        @model.cx(0.0039334440096127484, 0.002908075646521831),
        @model.cx(0.00047625392977532633, 0.0013184477011661106),
        @model.cx(0.0004828031822067387, 0.0011647447778261643),
        @model.cx(0.00046827201351591115, 0.001072031824486702),
      ),
    ), // l30b
    DistEdge::make(
      32,
      46,
      z3_symmetric(
        zero,
        @model.cx(0.007132287705037017, 0.005274719843228336),
        zero,
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(0).open_phase(2)), // l31a
    DistEdge::make(
      46,
      19,
      z3_symmetric(
        zero,
        @model.cx(0.007132287705037017, 0.005274719843228336),
        zero,
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(0).open_phase(2)), // l31b
    DistEdge::make(
      34,
      35,
      z3_symmetric(
        @model.cx(0.7724667154215976, 0.7710220958764793),
        @model.cx(0.7649546968380178, 0.7840814522928994),
        @model.cx(0.7681906433986685, 0.7784185473372781),
        @model.cx(0.12140578873890533, 0.3339381484837278),
        @model.cx(0.1230815455806213, 0.28979058921967454),
        @model.cx(0.11938332137573963, 0.26528984966715974),
      ),
    ), // l32
    DistEdge::make(
      3,
      37,
      z3_symmetric(
        zero,
        @model.cx(0.01240837741326753, 0.006584274366542477),
        zero,
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(0).open_phase(2)), // l4a
    DistEdge::make(
      37,
      4,
      z3_symmetric(
        zero,
        @model.cx(0.01240837741326753, 0.006584274366542477),
        zero,
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(0).open_phase(2)), // l4b
    DistEdge::make(
      3,
      5,
      z3_symmetric(
        @model.cx(0.0765658471234335, 0.07642265840470316),
        @model.cx(0.0758212660884502, 0.0777170839986452),
        @model.cx(0.07614200869744037, 0.07715578458411962),
        @model.cx(0.012033576172158517, 0.0330994937581652),
        @model.cx(0.012199674904437028, 0.028723647904872508),
        @model.cx(0.011833111965936035, 0.02629516802148353),
      ),
    ), // l5
    DistEdge::make(
      5,
      6,
      z3_symmetric(
        @model.cx(0.06070140359945808, 0.060587883583248674),
        @model.cx(0.06011109975492332, 0.06161410419412591),
        @model.cx(0.06036538449533073, 0.06116910601829004),
        @model.cx(0.009540219189287272, 0.026241278651473365),
        @model.cx(0.009671902264237675, 0.022772108058982922),
        @model.cx(0.00938129116659409, 0.020846809207432142),
      ),
    ), // l6
    DistEdge::make(
      7,
      25,
      z3_symmetric(
        @model.cx(2.9477774793954942e-5, 2.1558486556668442e-5),
        @model.cx(2.925936436509089e-5, 2.181202601570943e-5),
        @model.cx(2.9354059773229468e-5, 2.170205706359575e-5),
        @model.cx(3.5541338042934798e-6, 9.839161949000826e-6),
        @model.cx(3.6030088224383485e-6, 8.692125207657943e-6),
        @model.cx(3.4945672650441128e-6, 8.00023749616942e-6),
      ),
    ), // l7
    DistEdge::make(
      8,
      9,
      z3_symmetric(
        @model.cx(0.007311621425460881, 0.0038797757294237196),
        zero,
        zero,
        zero,
        zero,
        zero,
      ),
    ).with_switch(Switch::closed().open_phase(1).open_phase(2)), // l8
    DistEdge::make(
      8,
      40,
      z3_symmetric(
        @model.cx(0.015048404032313998, 0.011005607387179242),
        @model.cx(0.0149369055083789, 0.011135039281019663),
        @model.cx(0.014985247514233644, 0.011078900130965632),
        @model.cx(0.0018143853070918215, 0.005022892174964921),
        @model.cx(0.001839336003854777, 0.00443732991850938),
        @model.cx(0.0017839765888050198, 0.0040841212417944885),
      ),
    ), // l9a
    DistEdge::make(
      40,
      12,
      z3_symmetric(
        @model.cx(0.015048404032313998, 0.011005607387179242),
        @model.cx(0.0149369055083789, 0.011135039281019663),
        @model.cx(0.014985247514233644, 0.011078900130965632),
        @model.cx(0.0018143853070918215, 0.005022892174964921),
        @model.cx(0.001839336003854777, 0.00443732991850938),
        @model.cx(0.0017839765888050198, 0.0040841212417944885),
      ),
    ), // l9b
    DistEdge::make_tx(6, 7, tx_0), // regulator_bank
    DistEdge::make_tx(26, 27, tx_1), // regulator_bank
    DistEdge::make_tx(55, 0, tx_2), // subxf
    DistEdge::make_tx(16, 34, tx_3), // xfm1
  ]
  DistNet::make(nodes, edges, 55, Phasor::balanced(1.05, 0.5235987755982988)).with_source_impedance(
    z3_symmetric(
      @model.cx(0.0007517104657863263, 0.0022591736577762477),
      @model.cx(0.0007517104657863263, 0.0022591736577762477),
      @model.cx(0.0007517104657863263, 0.0022591736577762477),
      @model.cx(0.000745647075160418, 0.0022349200952726145),
      @model.cx(0.000745647075160418, 0.0022349200952726145),
      @model.cx(0.000745647075160418, 0.0022349200952726145),
    ),
  )
}

///|
/// 逐支路 3×3 线路相间充电导纳（与 edges 同序；变压器支路为零）。
fn ieee34_edge_charging() -> Array[Y3] {
  let zero = @model.cx(0.0, 0.0)
  [
    y3_symmetric(
      @model.cx(0.0, 0.00032325009821496575),
      @model.cx(0.0, 0.00030888410048395893),
      @model.cx(0.0, 0.00029616616318419917),
      @model.cx(0.0, -9.278216968256153e-5),
      @model.cx(0.0, -6.024509326358431e-5),
      @model.cx(0.0, -3.763879301451427e-5),
    ), // l1
    y3_symmetric(
      @model.cx(0.0, 0.002388845850330933),
      zero,
      zero,
      zero,
      zero,
      zero,
    ), // l10a
    y3_symmetric(
      @model.cx(0.0, 0.002388845850330933),
      zero,
      zero,
      zero,
      zero,
      zero,
    ), // l10b
    y3_symmetric(
      @model.cx(0.0, 0.0006816768843934998),
      zero,
      zero,
      zero,
      zero,
      zero,
    ), // l11a
    y3_symmetric(
      @model.cx(0.0, 0.0006816768843934998),
      zero,
      zero,
      zero,
      zero,
      zero,
    ), // l11b
    y3_symmetric(
      zero,
      @model.cx(0.0, 0.00015032612516101198),
      zero,
      zero,
      zero,
      zero,
    ), // l12a
    y3_symmetric(
      zero,
      @model.cx(0.0, 0.00015032612516101198),
      zero,
      zero,
      zero,
      zero,
    ), // l12b
    y3_symmetric(
      @model.cx(0.0, 5.0508347452997e-5),
      @model.cx(0.0, 4.838570866928105e-5),
      @model.cx(0.0, 4.6510645340028717e-5),
      @model.cx(0.0, -1.416802200069536e-5),
      @model.cx(0.0, -9.273722010916717e-6),
      @model.cx(0.0, -5.86980638031852e-6),
    ), // l13a
    y3_symmetric(
      @model.cx(0.0, 5.0508347452997e-5),
      @model.cx(0.0, 4.838570866928105e-5),
      @model.cx(0.0, 4.6510645340028717e-5),
      @model.cx(0.0, -1.416802200069536e-5),
      @model.cx(0.0, -9.273722010916717e-6),
      @model.cx(0.0, -5.86980638031852e-6),
    ), // l13b
    y3_symmetric(
      @model.cx(0.0, 0.001229036454689594),
      @model.cx(0.0, 0.001177385577619172),
      @model.cx(0.0, 0.0011317590366073653),
      @model.cx(0.0, -0.0003447552020169205),
      @model.cx(0.0, -0.00022566056893230684),
      @model.cx(0.0, -0.00014283195525441732),
    ), // l14a
    y3_symmetric(
      @model.cx(0.0, 0.001229036454689594),
      @model.cx(0.0, 0.001177385577619172),
      @model.cx(0.0, 0.0011317590366073653),
      @model.cx(0.0, -0.0003447552020169205),
      @model.cx(0.0, -0.00022566056893230684),
      @model.cx(0.0, -0.00014283195525441732),
    ), // l14b
    y3_symmetric(
      @model.cx(0.0, 6.253414446561533e-5),
      @model.cx(0.0, 5.990611549530035e-5),
      @model.cx(0.0, 5.7584608516226025e-5),
      @model.cx(0.0, -1.7541360572289495e-5),
      @model.cx(0.0, -1.1481751061134986e-5),
      @model.cx(0.0, -7.267379328013406e-6),
    ), // l15
    y3_symmetric(
      @model.cx(0.0, 0.0002946320268091492),
      @model.cx(0.0, 0.0002822499672374728),
      @model.cx(0.0, 0.0002713120978168342),
      @model.cx(0.0, -8.264679500405629e-5),
      @model.cx(0.0, -5.409671173034753e-5),
      @model.cx(0.0, -3.42405372185247e-5),
    ), // l16a
    y3_symmetric(
      @model.cx(0.0, 0.0002946320268091492),
      @model.cx(0.0, 0.0002822499672374728),
      @model.cx(0.0, 0.0002713120978168342),
      @model.cx(0.0, -8.264679500405629e-5),
      @model.cx(0.0, -5.409671173034753e-5),
      @model.cx(0.0, -3.42405372185247e-5),
    ), // l16b
    y3_symmetric(
      @model.cx(0.0, 0.00012146054982744516),
      @model.cx(0.0, 0.0001163561089427949),
      @model.cx(0.0, 0.00011184702807959287),
      @model.cx(0.0, -3.407071957310075e-5),
      @model.cx(0.0, -2.2301093407204493e-5),
      @model.cx(0.0, -1.4115486771718346e-5),
    ), // l17a
    y3_symmetric(
      @model.cx(0.0, 0.00012146054982744516),
      @model.cx(0.0, 0.0001163561089427949),
      @model.cx(0.0, 0.00011184702807959287),
      @model.cx(0.0, -3.407071957310075e-5),
      @model.cx(0.0, -2.2301093407204493e-5),
      @model.cx(0.0, -1.4115486771718346e-5),
    ), // l17b
    y3_symmetric(
      @model.cx(0.0, 3.367223163533134e-5),
      @model.cx(0.0, 3.225713911285404e-5),
      @model.cx(0.0, 3.1007096893352475e-5),
      @model.cx(0.0, -9.445348000463575e-6),
      @model.cx(0.0, -6.182481340611147e-6),
      @model.cx(0.0, -3.913204253545681e-6),
    ), // l18
    y3_symmetric(
      @model.cx(0.0, 5.1710927154258835e-5),
      @model.cx(0.0, 4.953774935188298e-5),
      @model.cx(0.0, 4.7618041657648445e-5),
      @model.cx(0.0, -1.4505355857854774e-5),
      @model.cx(0.0, -9.494524915938545e-6),
      @model.cx(0.0, -6.009563675088009e-6),
    ), // l19a
    y3_symmetric(
      @model.cx(0.0, 5.1710927154258835e-5),
      @model.cx(0.0, 4.953774935188298e-5),
      @model.cx(0.0, 4.7618041657648445e-5),
      @model.cx(0.0, -1.4505355857854774e-5),
      @model.cx(0.0, -9.494524915938545e-6),
      @model.cx(0.0, -6.009563675088009e-6),
    ), // l19b
    y3_symmetric(
      @model.cx(0.0, 3.367223163533134e-5),
      @model.cx(0.0, 3.225713911285404e-5),
      @model.cx(0.0, 3.1007096893352475e-5),
      @model.cx(0.0, -9.445348000463575e-6),
      @model.cx(0.0, -6.182481340611147e-6),
      @model.cx(0.0, -3.913204253545681e-6),
    ), // l20
    y3_symmetric(
      @model.cx(0.0, 8.117412983517376e-5),
      @model.cx(0.0, 7.776274607563025e-5),
      @model.cx(0.0, 7.474925143933186e-5),
      @model.cx(0.0, -2.2770035358260404e-5),
      @model.cx(0.0, -1.4904196088973299e-5),
      @model.cx(0.0, -9.43361739694048e-6),
    ), // l21a
    y3_symmetric(
      @model.cx(0.0, 8.117412983517376e-5),
      @model.cx(0.0, 7.776274607563025e-5),
      @model.cx(0.0, 7.474925143933186e-5),
      @model.cx(0.0, -2.2770035358260404e-5),
      @model.cx(0.0, -1.4904196088973299e-5),
      @model.cx(0.0, -9.43361739694048e-6),
    ), // l21b
    y3_symmetric(
      @model.cx(0.0, 0.0002188695056296537),
      @model.cx(0.0, 0.00020967140423355118),
      @model.cx(0.0, 0.00020154612980679111),
      @model.cx(0.0, -6.139476200301323e-5),
      @model.cx(0.0, -4.018612871397245e-5),
      @model.cx(0.0, -2.543582764804692e-5),
    ), // l22a
    y3_symmetric(
      @model.cx(0.0, 0.0002188695056296537),
      @model.cx(0.0, 0.00020967140423355118),
      @model.cx(0.0, 0.00020154612980679111),
      @model.cx(0.0, -6.139476200301323e-5),
      @model.cx(0.0, -4.018612871397245e-5),
      @model.cx(0.0, -2.543582764804692e-5),
    ), // l22b
    y3_symmetric(
      @model.cx(0.0, 3.186836208343859e-5),
      @model.cx(0.0, 3.0529078088951136e-5),
      @model.cx(0.0, 2.9346002416922876e-5),
      @model.cx(0.0, -8.939347214724453e-6),
      @model.cx(0.0, -5.851276983078406e-6),
      @model.cx(0.0, -3.7035683113914477e-6),
    ), // l23a
    y3_symmetric(
      @model.cx(0.0, 3.186836208343859e-5),
      @model.cx(0.0, 3.0529078088951136e-5),
      @model.cx(0.0, 2.9346002416922876e-5),
      @model.cx(0.0, -8.939347214724453e-6),
      @model.cx(0.0, -5.851276983078406e-6),
      @model.cx(0.0, -3.7035683113914477e-6),
    ), // l23b
    y3_symmetric(
      @model.cx(0.0, 3.727997073911683e-5),
      @model.cx(0.0, 3.571326116065982e-5),
      @model.cx(0.0, 3.4329285846211667e-5),
      @model.cx(0.0, -1.0457349571941814e-5),
      @model.cx(0.0, -6.844890055676626e-6),
      @model.cx(0.0, -4.332476137854145e-6),
    ), // l24
    y3_symmetric(
      @model.cx(0.0, 1.2025797012618332e-6),
      @model.cx(0.0, 1.15204068260193e-6),
      @model.cx(0.0, 1.1073963176197313e-6),
      @model.cx(0.0, -3.3733385715941333e-7),
      @model.cx(0.0, -2.2080290502182663e-7),
      @model.cx(0.0, -1.3975729476948857e-7),
    ), // l25
    y3_symmetric(
      zero,
      @model.cx(0.0, 0.0011574615511572306),
      zero,
      zero,
      zero,
      zero,
    ), // l26a
    y3_symmetric(
      zero,
      @model.cx(0.0, 0.0011574615511572306),
      zero,
      zero,
      zero,
      zero,
    ), // l26b
    y3_symmetric(
      @model.cx(0.0, 0.0044291010397473326),
      @model.cx(0.0, 0.004242965834022907),
      @model.cx(0.0, 0.004078540637793469),
      @model.cx(0.0, -0.0012424005959181192),
      @model.cx(0.0, -0.0008132170991953876),
      @model.cx(0.0, -0.0005147261166360263),
    ), // l27
    y3_symmetric(
      @model.cx(0.0, 8.037238374945196e-5),
      zero,
      zero,
      zero,
      zero,
      zero,
    ), // l28a
    y3_symmetric(
      @model.cx(0.0, 8.037238374945196e-5),
      zero,
      zero,
      zero,
      zero,
      zero,
    ), // l28b
    y3_symmetric(
      @model.cx(0.0, 0.0003505519829178244),
      @model.cx(0.0, 0.0003358198589784625),
      @model.cx(0.0, 0.00032280602658615165),
      @model.cx(0.0, -9.8332819361969e-5),
      @model.cx(0.0, -6.436404681386246e-5),
      @model.cx(0.0, -4.073925142530592e-5),
    ), // l29a
    y3_symmetric(
      @model.cx(0.0, 0.0003505519829178244),
      @model.cx(0.0, 0.0003358198589784625),
      @model.cx(0.0, 0.00032280602658615165),
      @model.cx(0.0, -9.8332819361969e-5),
      @model.cx(0.0, -6.436404681386246e-5),
      @model.cx(0.0, -4.073925142530592e-5),
    ), // l29b
    y3_symmetric(
      @model.cx(0.0, 0.0001083764864170331),
      @model.cx(0.0, 0.00010355997942582342),
      @model.cx(0.0, 9.929601982726057e-5),
      @model.cx(0.0, -3.110720030054873e-5),
      @model.cx(0.0, -2.0198451811240475e-5),
      @model.cx(0.0, -1.261920773548637e-5),
    ), // l2a
    y3_symmetric(
      @model.cx(0.0, 0.0001083764864170331),
      @model.cx(0.0, 0.00010355997942582342),
      @model.cx(0.0, 9.929601982726057e-5),
      @model.cx(0.0, -3.110720030054873e-5),
      @model.cx(0.0, -2.0198451811240475e-5),
      @model.cx(0.0, -1.261920773548637e-5),
    ), // l2b
    y3_symmetric(
      @model.cx(0.0, 0.004038120412972228),
      @model.cx(0.0, 0.0038586568056581364),
      @model.cx(0.0, 0.0036997811780723794),
      @model.cx(0.0, -0.001159057879406573),
      @model.cx(0.0, -0.0007525966495679543),
      @model.cx(0.0, -0.00047019313909216844),
    ), // l3
    y3_symmetric(
      @model.cx(0.0, 0.0001611456799690857),
      @model.cx(0.0, 0.00015437345146865857),
      @model.cx(0.0, 0.00014839110656104397),
      @model.cx(0.0, -4.5202736859361395e-5),
      @model.cx(0.0, -2.958758927292477e-5),
      @model.cx(0.0, -1.8727477499111467e-5),
    ), // l30a
    y3_symmetric(
      @model.cx(0.0, 0.0001611456799690857),
      @model.cx(0.0, 0.00015437345146865857),
      @model.cx(0.0, 0.00014839110656104397),
      @model.cx(0.0, -4.5202736859361395e-5),
      @model.cx(0.0, -2.958758927292477e-5),
      @model.cx(0.0, -1.8727477499111467e-5),
    ), // l30b
    y3_symmetric(
      zero,
      @model.cx(0.0, 0.00024902689615261014),
      zero,
      zero,
      zero,
      zero,
    ), // l31a
    y3_symmetric(
      zero,
      @model.cx(0.0, 0.00024902689615261014),
      zero,
      zero,
      zero,
      zero,
    ), // l31b
    y3_symmetric(
      @model.cx(0.0, 3.692928037326212e-5),
      @model.cx(0.0, 3.528805594369615e-5),
      @model.cx(0.0, 3.3835112000582295e-5),
      @model.cx(0.0, -1.0599776386048631e-5),
      @model.cx(0.0, -6.88262108048828e-6),
      @model.cx(0.0, -4.299994177325278e-6),
    ), // l32
    y3_symmetric(
      zero,
      @model.cx(0.0, 0.0002879514291863081),
      zero,
      zero,
      zero,
      zero,
    ), // l4a
    y3_symmetric(
      zero,
      @model.cx(0.0, 0.0002879514291863081),
      zero,
      zero,
      zero,
      zero,
    ), // l4b
    y3_symmetric(
      @model.cx(0.0, 0.004698402590333804),
      @model.cx(0.0, 0.004489594483778472),
      @model.cx(0.0, 0.004304740743956383),
      @model.cx(0.0, -0.0013485780477116502),
      @model.cx(0.0, -0.0008756554253427953),
      @model.cx(0.0, -0.0005470754798621259),
    ), // l5
    y3_symmetric(
      @model.cx(0.0, 0.0037248935736166407),
      @model.cx(0.0, 0.003559350506739573),
      @model.cx(0.0, 0.0034127984618086203),
      @model.cx(0.0, -0.0010691526762257961),
      @model.cx(0.0, -0.0006942196212117682),
      @model.cx(0.0, -0.00043372144043469347),
    ), // l6
    y3_symmetric(
      @model.cx(0.0, 1.2025797012618332e-6),
      @model.cx(0.0, 1.15204068260193e-6),
      @model.cx(0.0, 1.1073963176197313e-6),
      @model.cx(0.0, -3.3733385715941333e-7),
      @model.cx(0.0, -2.2080290502182663e-7),
      @model.cx(0.0, -1.3975729476948857e-7),
    ), // l7
    y3_symmetric(
      @model.cx(0.0, 0.00016967503235995412),
      zero,
      zero,
      zero,
      zero,
      zero,
    ), // l8
    y3_symmetric(
      @model.cx(0.0, 0.0006139169374941659),
      @model.cx(0.0, 0.0005881167684682852),
      @model.cx(0.0, 0.0005653258201448728),
      @model.cx(0.0, -0.00017220893407988053),
      @model.cx(0.0, -0.00011271988301364253),
      @model.cx(0.0, -7.134609897982393e-5),
    ), // l9a
    y3_symmetric(
      @model.cx(0.0, 0.0006139169374941659),
      @model.cx(0.0, 0.0005881167684682852),
      @model.cx(0.0, 0.0005653258201448728),
      @model.cx(0.0, -0.00017220893407988053),
      @model.cx(0.0, -0.00011271988301364253),
      @model.cx(0.0, -7.134609897982393e-5),
    ), // l9b
    y3_zero(), // bank:814-814r
    y3_zero(), // bank:852-852r
    y3_zero(), // subxf
    y3_zero(), // xfm1
  ]
}

///|
/// 官方 IEEE 34（Mod 2，三线，56 母线 / 55 支路）：线路充电 CMatrix 已并入，
/// Model=2/5 负荷按 OpenDSS ZIP 系数随电压缩放，源串联阻抗串入根母线，
/// SubXF Δ-Y 组别相移与零序阻断已接入（见文件头）。
pub fn case_ieee34() -> DistNet {
  let base = ieee34_base_net()
  with_line_charging_matrix(base, ieee34_edge_charging()).unwrap()
}

///|
/// IEEE 34 6 个 RegControl 的闭环参数：PT/CT/R/X/Vreg/Band/winding/
/// 档距/上下限/延时全部取自 opendssdirect；初始档位取加载时的 tap_number。
pub fn ieee34_regcontrol_specs() -> Array[RegControlSpec] {
  [
    RegControlSpec::new(
      "creg1a",
      51,
      [0],
      2,
      0.006250000000000002,
      LdcCompensator::new(120.0, 100.0, 5.0, 2.7, 1.6, 122.0, 2.0, 0, -16, 16).unwrap(),
    )
    .unwrap()
    .with_delay_seconds(15.0, 2.0),
    RegControlSpec::new(
      "creg1b",
      51,
      [1],
      2,
      0.006250000000000002,
      LdcCompensator::new(120.0, 100.0, 5.0, 2.7, 1.6, 122.0, 2.0, 0, -16, 16).unwrap(),
    )
    .unwrap()
    .with_delay_seconds(15.0, 2.0),
    RegControlSpec::new(
      "creg1c",
      51,
      [2],
      2,
      0.006250000000000002,
      LdcCompensator::new(120.0, 100.0, 5.0, 2.7, 1.6, 122.0, 2.0, 0, -16, 16).unwrap(),
    )
    .unwrap()
    .with_delay_seconds(15.0, 2.0),
    RegControlSpec::new(
      "creg2a",
      52,
      [0],
      2,
      0.006250000000000002,
      LdcCompensator::new(120.0, 100.0, 5.0, 2.5, 1.5, 124.0, 2.0, 0, -16, 16).unwrap(),
    )
    .unwrap()
    .with_delay_seconds(30.0, 2.0),
    RegControlSpec::new(
      "creg2b",
      52,
      [1],
      2,
      0.006250000000000002,
      LdcCompensator::new(120.0, 100.0, 5.0, 2.5, 1.5, 124.0, 2.0, 0, -16, 16).unwrap(),
    )
    .unwrap()
    .with_delay_seconds(30.0, 2.0),
    RegControlSpec::new(
      "creg2c",
      52,
      [2],
      2,
      0.006250000000000002,
      LdcCompensator::new(120.0, 100.0, 5.0, 2.5, 1.5, 124.0, 2.0, 0, -16, 16).unwrap(),
    )
    .unwrap()
    .with_delay_seconds(30.0, 2.0),
  ]
}

///|
/// IEEE 34 加 RegControl 闭环（稳态抽头步进）：返回最终网络、最终潮流解、
/// 每个控制器最终档位与入带/终止状态。
pub fn case_ieee34_regulated(
  max_control_steps : Int32,
) -> Result[RegControlRun, RegControlErr] {
  let base = case_ieee34()
  let topo = match build_topology(base) {
    Ok(t) => t
    Err(e) => return Err(RegControlErr::Control(e.describe()))
  }
  let zone = match ZoneBase::new(24.9, 5000.0) {
    Ok(z) => z
    Err(e) => return Err(RegControlErr::Control(e))
  }
  run_regcontrol_opendss_static(
    base,
    topo,
    ieee34_regcontrol_specs(),
    zone,
    1.0e-10,
    300,
    max_control_steps,
  )
}
