// dist/ieee123_subset.mbt — IEEE 123 官方节点子集 {150, 150r, 149, 1}（三线）。
//
// **由 scripts/gen_ieee123_subset.py 生成，不要手改。**
// 数据源：docs/evidence/2026-12-16-ieee123-baseline/subset.json（OpenDSS 在官方
// cases/ieee123/IEEE123Master.dss 上只保留该子集元素后 dump 的阻抗/负荷/结果）。
// 口径：官方三线模型的两侧子集对照；不是全模型，也不是四线制算例。
// 线路充电（0.6.5）：OpenDSS CMatrix[nF/单位长度] × Length -> 总 nF，
// y_pu = j·2π·f·C_total·1e-9·Z_base（Z_base = 4.16²/5 = 3.46112 Ω，Y_base = 1/Z_base）；
// 与 RMatrix/XMatrix × Length / Z_base 同一基准，pi 模型两端各半。

///|
fn ieee123_subset_base_net() -> DistNet {
  let zero = @model.cx(0.0, 0.0)
  // sw1: 150r -> 149, length=0.001, 3x3 RMatrix/XMatrix x length -> pu
  let z_sw1 = z3_symmetric(
    @model.cx(2.88924e-7, 0.0),
    @model.cx(2.88924e-7, 0.0),
    @model.cx(2.88924e-7, 0.0),
    @model.cx(0.0, 0.0),
    @model.cx(0.0, 0.0),
    @model.cx(0.0, 0.0),
  )
  // l115: 3x3 matrix from OpenDSS Lines.RMatrix()/XMatrix() (ohms) -> pu
  let z_l115 = z3_symmetric(
    @model.cx(0.01001602568, 0.023595445058),
    @model.cx(0.010213019138, 0.022943177584),
    @model.cx(0.010101389492, 0.023313087671),
    @model.cx(0.003414554248, 0.010981293801),
    @model.cx(0.003359833811, 0.008424755802),
    @model.cx(0.003458330483, 0.009271827963),
  )
  // reg1a: 3-phase wye-wye 5000 kVA 4.16/4.16 kV, XHL 0.001%, %LoadLoss 0.00001%
  let zone = match ZoneBase::new(4.16, 5000.0) {
    Ok(z) => z
    Err(_) => { v_kv: 4.16, s_kva: 5000.0, }
  }
  let np = match
    TxNameplate::from_windings(4.16, 4.16, 5000.0, 1.0e-5, 0.0, 0.001, 1.0) {
    Ok(x) => x
    Err(_) =>
      {
        v1_nom_kv: 4.16,
        v2_nom_kv: 4.16,
        s_tx_kva: 5000.0,
        r_pct: 1.0e-5,
        x_pct: 0.001,
        tap: 1.0,
      }
  }
  let tx = match TxSpec::from_nameplate(np, zone, zone) {
    Ok(t) => t
    Err(_) => TxSpec::disabled()
  }
  let nodes = [
    DistNode::make(0, Phasor::zero()), // 150 (root)
    DistNode::make(1, Phasor::zero()), // 150r
    DistNode::make(2, Phasor::zero()), // 149
    DistNode::make(3, phasor(@model.cx(0.024, 0.012), zero, zero)), // 1, load S1a on phase a
  ]
  let edges = [
    DistEdge::make_tx(0, 1, tx),
    DistEdge::make(1, 2, z_sw1),
    DistEdge::make(2, 3, z_l115),
  ]
  DistNet::make(nodes, edges, 0, Phasor::balanced(1.0, 0.0))
}

///|
/// 逐支路充电导纳（与 edges 同序）：只有 l115 的 CMatrix 非零（sw1 全 0）。
fn ieee123_subset_edge_charging() -> Array[Y3] {
  // l115 raw CMatrix (nF/unit length): diag=[2.85171, 3.00463, 2.71135], off=[-0.920294, -0.350756, -0.585011]
  let y_l115 = y3_symmetric(
    @model.cx(0.0, 1.488378e-6),
    @model.cx(0.0, 1.568191e-6),
    @model.cx(0.0, 1.415119e-6),
    @model.cx(0.0, -4.80324e-7),
    @model.cx(0.0, -1.83068e-7),
    @model.cx(0.0, -3.05332e-7),
  )
  [
    y3_zero(), // reg1a: transformer
    y3_zero(), // sw1: CMatrix all zero
    y_l115, // l115
  ]
}

///|
/// 不挂线路充电电容的同一网络（OpenDSS cmatrix off 对照用）。
pub fn case_ieee123_subset_no_charging() -> DistNet {
  ieee123_subset_base_net()
}

///|
/// 官方默认网络：线路 pi 模型的 3x3 相间充电导纳已并入两端母线。
pub fn case_ieee123_subset() -> DistNet {
  let net = ieee123_subset_base_net()
  with_line_charging_matrix(net, ieee123_subset_edge_charging()).unwrap()
}
