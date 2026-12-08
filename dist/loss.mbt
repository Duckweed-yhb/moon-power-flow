// dist/loss.mbt — 支路损耗与功率平衡。
//
// 配电潮流的用户最终要的是两样东西：电压分布和不平衡度，以及**损耗**。
// 原先前推回代只吐电压与支路电流，损耗得让调用方自己按 Z·I 复算，而且
// 相间互阻抗很容易被漏掉。这里把损耗算成库的一部分，并用功率平衡做验证。
//
// 逐相损耗：S_p = (Z3 · I)_p · conj(I_p)。由于 Z3 保留了相间互阻抗，
// (Z3 · I)_p 已经含其它两相电流的耦合压降；三项实部之和即该支路的有功损耗，
// 恒为非负（R 对称半正定）。
//
// **单项（逐相）实部没有物理意义，可以是负数**：相间互阻抗把耦合功率记到了
// 某一相上，总功率对、分相不对。分相线损考核、分相损耗报表这类用途要用三相
// 之和（`total_loss_active`），或者自己按 `|I_p|²·R_pp` 另算对角项，别直接拿
// 这里的三个数当成「每相各损耗多少」。

///|
/// 每条支路的三相复功率损耗，顺序与 `DistNet::edge_at` 一致。
///
/// 返回的每个元素是该支路三个相的损耗相量（伏安，标幺）；实部为有功。
pub fn branch_losses(net : DistNet, r : SweepOk) -> Array[Phasor] {
  let cur = r.branch_currents()
  let out : Array[Phasor] = []
  for k in 0..<cur.length() {
    let i = cur[k]
    let e = net.edge_at(k)
    // 变压器支路的漏阻抗归算在副边，损耗按副边电流与漏阻抗算。
    let drop = (if e.tx().enabled() { e.tx().z() } else { e.z() }).mul(i)
    out.push(
      phasor(
        @model.cx_mul(drop.a(), @model.cx_conj(i.a())),
        @model.cx_mul(drop.b(), @model.cx_conj(i.b())),
        @model.cx_mul(drop.c(), @model.cx_conj(i.c())),
      ),
    )
  }
  out
}

///|
/// 全网有功损耗（标幺）：所有支路三个相的有功损耗之和。
pub fn total_loss_active(net : DistNet, r : SweepOk) -> Double {
  total_loss_power(net, r).re
}

///|
/// 所有支路吸收的复功率之和，实部和虚部分别为有功、无功（pu）。
pub fn total_loss_power(net : DistNet, r : SweepOk) -> @model.Cx {
  let mut sum = @model.cx(0.0, 0.0)
  for loss in branch_losses(net, r) {
    sum = @model.cx_add(sum, phase_sum(loss))
  }
  sum
}

///|
fn phase_sum(s : Phasor) -> @model.Cx {
  @model.cx_add(@model.cx_add(s.a(), s.b()), s.c())
}

///|
/// 负荷总有功需求（标幺）：非根母线的 P 之和，根母线视为电源不参与。
///
/// **根母线（Slack）上填的负荷不会被计入**：它的电流不经过任何馈线，求解器
/// 也不把它注入网络，所以「根注入 = 非根需求 + 损耗」这条恒等式仍然成立。
/// 如果你在根上填了站用电/接地变负荷，这里的数字会少掉那一块，而功率平衡
/// 自检看不出任何异常。
pub fn load_demand_active(net : DistNet) -> Double {
  let root_id = net.root_id()
  let mut sum = 0.0
  for i in 0..<net.node_count() {
    let node = net.node_at(i)
    if node.id() != root_id {
      let sd = node.delta_branch_power()
      sum = sum +
        node.s().a().re +
        node.s().b().re +
        node.s().c().re +
        sd.a().re +
        sd.b().re +
        sd.c().re
    }
  }
  sum
}

///|
/// 三角支路在供电相下的有功需求：支路两端相都合闸才计入。
fn delta_served_real(sd : Phasor, sw : Switch) -> Double {
  let pab = if sw.a() && sw.b() { sd.a().re } else { 0.0 }
  let pbc = if sw.b() && sw.c() { sd.b().re } else { 0.0 }
  let pca = if sw.c() && sw.a() { sd.c().re } else { 0.0 }
  pab + pbc + pca
}

///|
/// 根母线注入的有功功率（标幺）：根出发的所有支路，逐个相加 V_root·conj(I)。
///
/// **与支路的存储方向无关**：`i_branch[k]` 的语义是「从 BFS 父节点流向子节点」
/// （由 `sweep` 的回代累加决定），不是「从 from_id 流向 to_id」。所以只要支路
/// 有一端是根，贡献就是 `V_root·conj(i_branch[k])`，不需要按存储方向翻符号。
/// 早期版本只匹配 `from_id == root`，把支路写成子→父的网络会算出注入 0
/// ——电压和损耗都对，只有这条守恒关系静默失效。
///
/// 与 `load_demand_active + total_loss_active` 构成功率平衡恒等式。
pub fn root_injection_active(net : DistNet, r : SweepOk) -> Double {
  root_injection_power(net, r).re
}

///|
/// 根电源向馈线送出的复功率，采用与 root_injection_active 一致的方向和标幺基准。
pub fn root_injection_power(net : DistNet, r : SweepOk) -> @model.Cx {
  let root_id = net.root_id()
  let v_root = net.v_root()
  let cur = r.branch_currents()
  let mut sum = @model.cx(0.0, 0.0)
  for k in 0..<net.edge_count() {
    let e = net.edge_at(k)
    if e.from_id() == root_id || e.to_id() == root_id {
      // 变压器：副边电流 I_sec，原边电流 I_pri = k·T(-θ)·I_sec（k = V_sec/V_pri，
      // 电压转 +θ、电流转 −θ，逐序复功率守恒 S_pri = S_sec）。普通线路 k=1、T 恒等。
      let i = if e.tx().enabled() {
        tx_primary_current(e.tx(), cur[k])
      } else {
        cur[k]
      }
      let pa = @model.cx_mul(v_root.a(), @model.cx_conj(i.a()))
      let pb = @model.cx_mul(v_root.b(), @model.cx_conj(i.b()))
      let pc = @model.cx_mul(v_root.c(), @model.cx_conj(i.c()))
      sum = @model.cx_add(sum, phase_sum(phasor(pa, pb, pc)))
    }
  }
  sum
}

///|
/// Actual served constant-power demand, excluding root and disconnected phases.
/// The result must come from the same network. Nominal demand remains available
/// through load_demand_active; ZIP demand uses load_demand_active_zip.
pub fn served_load_demand_active(net : DistNet, r : SweepOk) -> Double {
  let mut total = 0.0
  for i in 0..<net.node_count() {
    let node = net.node_at(i)
    if node.id() != net.root_id() {
      let s = node.s().apply_switch(r.supplied[i])
      total = total + s.a().re + s.b().re + s.c().re
      total = total +
        delta_served_real(node.delta_branch_power(), r.supplied[i])
    }
  }
  total
}
