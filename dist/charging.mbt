// dist/charging.mbt — 线路对地电容（pi 模型半充电）并入母线并联导纳。
//
// 口径与 OpenDSS 一致：一条线路用 pi 模型描述——两端各有 C/2 的对地电容，中间
// 是串联阻抗。因此「线路对地电容」在节点方程里就是**两端母线上的并联导纳**，
// 不需要改动前推回代：`dist/sweep.mbt` 已经逐轮把 `I_shunt = Y_shunt · V` 计入
// 回代电流，半充电导纳并进去之后自动参与迭代。
//
// 单位换算（全部按 p.u. 基准，与全库一致）：
//   b[S] = 2π · f · C[nF/mi] · 1e-9 · length[mi]
//   b[pu] = b[S] / Y_base，  Y_base = S_B[MVA] / V_LL[kV]²  （S 西门子）
//
// 为什么不做「半段压降」修正：pi 模型的半充电就在母线上，串联系数 z 只作用在
// 两端母线之间。把它写成母线并联导纳不是近似，是该模型本身。

///|
/// 英尺转英里（DSS 台账的 `units=ft` 与 LineCode 的 `units=mi` 互换用）。
pub fn feet_to_mile(feet : Double) -> Double {
  feet / 5280.0
}

///|
/// 由每相对地电容（nF/mi）与线路长度（mi）换算 p.u. 电纳（B > 0 为容性）。
///
/// 例：mtx606 的 CMatrix 每相 383.948 nF/mi、692→675 长 500 ft，在 60 Hz、
/// 4.16 kV / 5000 kVA 基准上得 b ≈ 7.635e-5 p.u.（单相全长）。
pub fn charging_susceptance_pu(
  c_nf_per_mi : Double,
  length_mi : Double,
  freq_hz : Double,
  base : ZoneBase,
) -> Result[Double, String] {
  if c_nf_per_mi != c_nf_per_mi || c_nf_per_mi < 0.0 || c_nf_per_mi > 1.0e308 {
    return Err(
      "line charging: capacitance per mile must be a non-negative finite number",
    )
  }
  if length_mi != length_mi || length_mi < 0.0 || length_mi > 1.0e308 {
    return Err("line charging: length must be a non-negative finite number")
  }
  if freq_hz != freq_hz || freq_hz <= 0.0 || freq_hz > 1.0e308 {
    return Err("line charging: frequency must be a positive finite number")
  }
  let pi = 3.141592653589793
  let b_siemens = 2.0 * pi * freq_hz * (c_nf_per_mi * 1.0e-9) * length_mi
  // Y_base = (S_kVA / 1000) / V_LL²  —— kVA 先换成 MVA，kV² 除 MVA 得 S。
  let y_base = base.capacity_kva() /
    1000.0 /
    (base.voltage_kv() * base.voltage_kv())
  if y_base <= 0.0 {
    return Err("line charging: base admittance must be positive")
  }
  Ok(b_siemens / y_base)
}

///|
/// 把逐支路每相充电电纳（p.u.，与 `net.edges()` 同序）折半后并入两端母线。
///
/// 逐相规则：支路某相开关断开则该相不计（断开的导体不构成对地电容回路）；
/// 这解决了单相 / 两相支路（mtx605/606/607 之类）只在一两相上挂电容的问题。
///
/// 返回新网络：母线并联导纳是原值 + 半充电，支路、根与根电压不变。
pub fn with_line_charging(
  net : DistNet,
  per_edge_b : Array[Phasor],
) -> Result[DistNet, String] {
  if per_edge_b.length() != net.edge_count() {
    return Err(
      "line charging: expected one susceptance vector per branch (" +
      net.edge_count().to_string() +
      "), got " +
      per_edge_b.length().to_string(),
    )
  }
  let n = net.node_count()
  let added : Array[Phasor] = []
  for _ in 0..<n {
    added.push(Phasor::zero())
  }
  for k in 0..<net.edge_count() {
    let edge = net.edge_at(k)
    let half = per_edge_b[k].scale(0.5).apply_switch(edge.sw())
    let from = match net.find_index(edge.from_id()) {
      Some(i) => i
      None =>
        return Err(
          "line charging: branch endpoint " +
          edge.from_id().to_string() +
          " is not in the node table",
        )
    }
    let to = match net.find_index(edge.to_id()) {
      Some(i) => i
      None =>
        return Err(
          "line charging: branch endpoint " +
          edge.to_id().to_string() +
          " is not in the node table",
        )
    }
    added[from] = added[from].add(half)
    added[to] = added[to].add(half)
  }
  let nodes : Array[DistNode] = []
  for i in 0..<n {
    let node = net.node_at(i)
    nodes.push(
      DistNode::make_with_shunt_delta(
        node.id(),
        node.s(),
        node.shunt_admittance().add(added[i]),
        node.delta_branch_power(),
      ),
    )
  }
  Ok(DistNet::make(nodes, net.edges, net.root_id(), net.v_root()))
}

///|
/// 某支路充电电纳的对称三相写法（三相相同的单相电容矩阵）。
pub fn uniform_susceptance(b : Double) -> Phasor {
  Phasor::uniform(@model.cx(0.0, b))
}
