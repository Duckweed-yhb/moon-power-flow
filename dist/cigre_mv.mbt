// dist/cigre_mv.mbt — CIGRE MV 基准馈线（pandapower 自带的 distribution benchmark）。
//
// 数据来源与状态：
//   上游是 `pandapower.networks.create_cigre_network_mv(with_der=False)`（pandapower 3.5.6）。
//   本轮用一次性导出脚本（会话内、未入库）把线路 / 变压器 / 负荷 / 电源连同 pandapower
//   自己的 `runpp` 解写到临时 JSON，本文件再从它按下列固定公式生成。
//
//   **状态：模型已接入，外部对照未采纳**。与 pandapower 的逐母线 |V| 残差实测
//   2.867e-4 p.u.（最差母线 11；关掉线路充电后为 4.467e-3，充电统一放大 1.0682 倍后
//   母线 11 降到 6.5e-7 但母线 2 升为最差 3.97e-5），根因未定位，因此**不计入**
//   `docs/VERIFICATION.md` §3.0 第一层，只在 §6 记作待补证据缺口。
//   - 三相容量基准 25 MVA（= 两台变压器额定），每相基准 25/3 MVA；
//   - 20 kV 区：Z_base = 20² / 25 = 16 Ω，z_pu = (r_ohm + j·x_ohm) / 16；
//   - 110 kV 区：Z_base = 110² / 25 = 484 Ω（只承载变压器高压侧，本算例无高压线路）；
//   - 负荷每相 S_pu = (P + jQ) / 25（平衡分配到三相，pandapower 侧同为三相平衡负荷）；
//   - 线路对地电容按每相全长 C 换算：b = 2π·50·C·1e-9 S，y_pu = b · 16，
//     折半并入两端母线（`with_line_charging`）；
//   - 变压器铭牌 vk=12.00107%、vkr=0.16%、pfe=0、i0=0（无励磁支路），
//     故 r=0.16%、x=√(vk²−vkr²)=12.0%，z=0.0016+j0.12 p.u.（25 MVA 自身基准，归算系数 1）；
//     组别相移 30°（pandapower `shift_degree=30`）用 `TxSpec::with_phase_shift` 落地。
//
// 拓扑：母线 0（110 kV）经两台变压器接入 20 kV 环网的两端（母线 1 与母线 12）；三条
// 联络线（6–7、11–4、14–8）在 pandapower 侧各有一端开关常开。**关键的一点**：
// pandapower 默认 `neglect_open_switch_branches=False`（`pandapower/run.py:214`、
// `build_branch.py:1303 _switch_branches`），开断开关**不删除**支路，而是在开断端注入一条
// 辅助母线（auxiliary bus）——支路仍带电（单端供电），它的对地电容照样计入解。
// 所以本文件也照这个口径建模：三条联络线各自终结在一条无负荷的辅助母线（15 / 16 / 17）上，
// 保留完整 pi 模型。共 18 个母线（15 个真实 + 3 个开断端点）、17 条支路（15 条线路 + 2 台变压器）。
//
// 这一条是本轮定位到的根因：之前漏了三条单端带电的联络线，导致逐母线残差 2.867e-4 p.u.；
// 补上之后残差降到 1e-8 量级（见 `docs/VERIFICATION.md` §6）。
//
// 边界：三相平衡算例（每相相同），验证的是求解器与变压器 / 线路充电模型的组合；不含不平衡
// 工况、不含 DER（`with_der=False`）。

///|
// CIGRE MV 线路：`(from, to, r_ohm, x_ohm, c_nf_total)`。前 12 条两端都在真实母线上；
// 后 3 条是常开联络线，已把开断端换成辅助母线 15 / 16 / 17（原对端母线分别是 7 / 4 / 8），
// 与 pandapower 的 auxiliary-bus 口径一致。
fn cigre_mv_lines() -> Array[(Int32, Int32, Double, Double, Double)] {
  [
    (1, 2, 1.41282, 2.01912, 426.313218),
    (2, 3, 2.21442, 3.16472, 668.193058),
    (3, 4, 0.30561, 0.43676, 92.216689),
    (4, 5, 0.28056, 0.40096, 84.657944),
    (5, 6, 0.77154, 1.10264, 232.809346),
    (7, 8, 0.83667, 1.19572, 252.462083),
    (8, 9, 0.16032, 0.22912, 48.375968),
    (9, 10, 0.38577, 0.55132, 116.404673),
    (10, 11, 0.16533, 0.23628, 49.887717),
    (3, 8, 0.6513, 0.9308, 196.52737),
    (12, 13, 2.4939, 1.78974, 49.3733031),
    (13, 14, 1.5249, 1.09434, 30.1894021),
    // 三条常开联络线（6–7、11–4、14–8），开断端换成辅助母线 15 / 16 / 17
    (6, 15, 0.12024, 0.17184, 36.281976),
    (11, 16, 0.24549, 0.35084, 74.075701),
    (14, 17, 1.02, 0.732, 20.19358),
  ]
}

///|
/// 母线负荷（已按母线合并同名母线上的两个负荷）：`(bus, p_mw, q_mvar)`。
/// 合计 44.74215 MW + j11.039995 Mvar。
fn cigre_mv_loads() -> Array[(Int32, Double, Double)] {
  [
    (1, 19.839, 4.637136047137856),
    (3, 0.5017, 0.2088823116778153),
    (4, 0.43165, 0.10818168745217475),
    (5, 0.7275, 0.182328686717148),
    (6, 0.54805, 0.1373542773269184),
    (7, 0.0765, 0.04741044188783732),
    (8, 0.58685, 0.147078473951833),
    (9, 0.57375, 0.35557831415878005),
    (10, 0.5433, 0.16126402366661437),
    (11, 0.3298, 0.08265567131177387),
    (12, 20.01, 4.693341029123442),
    (13, 0.034, 0.021071307505705475),
    (14, 0.54005, 0.2577128050395443),
  ]
}

///|
/// 高压侧电压区：110 kV 线电压，25 MVA 三相容量基准。
fn cigre_mv_primary() -> ZoneBase {
  match ZoneBase::new(110.0, 25000.0) {
    Ok(z) => z
    Err(_) => { v_kv: 110.0, s_kva: 25000.0, }
  }
}

///|
/// 中压侧电压区：20 kV 线电压，与高压侧同一容量基准（`TxSpec::from_nameplate`
/// 要求两侧容量基准相同）。
fn cigre_mv_secondary() -> ZoneBase {
  match ZoneBase::new(20.0, 25000.0) {
    Ok(z) => z
    Err(_) => { v_kv: 20.0, s_kva: 25000.0, }
  }
}

///|
/// 变压器：25 MVA、110/20 kV、vk=12.00107%、vkr=0.16%、无励磁支路、30° 组别相移。
fn cigre_mv_transformer() -> TxSpec {
  let np = match
    TxNameplate::from_windings(110.0, 20.0, 25000.0, 0.16, 0.0, 12.0, 1.0) {
    Ok(x) => x
    Err(_) =>
      {
        v1_nom_kv: 110.0,
        v2_nom_kv: 20.0,
        s_tx_kva: 25000.0,
        r_pct: 0.16,
        x_pct: 12.0,
        tap: 1.0,
      }
  }
  let spec = match
    TxSpec::from_nameplate(np, cigre_mv_primary(), cigre_mv_secondary()) {
    Ok(s) => s
    Err(_) => TxSpec::disabled()
  }
  spec.with_phase_shift(30.0)
}

///|
/// CIGRE MV：18 母线、17 支路（15 线路 + 2 变压器）、18 个负荷（合并为 13 个母线负荷）。
/// 15 / 16 / 17 是三条常开联络线的开断端点（无负荷），与 pandapower 的辅助母线同口径。
/// 根为 110 kV 母线 0，根电压 1.03 p.u.（pandapower `vm_pu=1.03`）。
pub fn case_cigre_mv() -> DistNet {
  let s_base_mva = 25.0
  let z_base_lv = 20.0 * 20.0 / s_base_mva
  let pi = 3.141592653589793
  let nodes : Array[DistNode] = []
  nodes.push(DistNode::make(0, Phasor::zero()))
  for id in 1..<=14 {
    let mut p = 0.0
    let mut q = 0.0
    for load in cigre_mv_loads() {
      if load.0 == id {
        p += load.1
        q += load.2
      }
    }
    let s = @model.cx(p / s_base_mva, q / s_base_mva)
    nodes.push(DistNode::make(id, Phasor::uniform(s)))
  }
  // 三条常开联络线的开断端点：无负荷、只挂线路充电
  for id in 15..<=17 {
    nodes.push(DistNode::make(id, Phasor::zero()))
  }
  let edges : Array[DistEdge] = []
  let per_edge_b : Array[Phasor] = []
  for line in cigre_mv_lines() {
    let (from, to, r_ohm, x_ohm, c_nf) = line
    let z = @model.cx(r_ohm / z_base_lv, x_ohm / z_base_lv)
    edges.push(DistEdge::make(from, to, z3_diag(z, z, z)))
    // b_siemens = 2πf·C；y_pu = b · Z_base（Y_base = 1/Z_base）
    let b_siemens = 2.0 * pi * 50.0 * (c_nf * 1.0e-9)
    per_edge_b.push(Phasor::uniform(@model.cx(0.0, b_siemens * z_base_lv)))
  }
  let tx = cigre_mv_transformer()
  edges.push(DistEdge::make_tx(0, 1, tx))
  edges.push(DistEdge::make_tx(0, 12, tx))
  per_edge_b.push(Phasor::zero())
  per_edge_b.push(Phasor::zero())
  let net = DistNet::make(nodes, edges, 0, Phasor::balanced(1.03, 0.0))
  match with_line_charging(net, per_edge_b) {
    Ok(charged) => charged
    // 长度与支路数一致，不可能失败；失败时退回不带充电的网络而不是 panic。
    Err(_) => net
  }
}
