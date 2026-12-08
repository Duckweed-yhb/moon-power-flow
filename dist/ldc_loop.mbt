// dist/ldc_loop.mbt — LDC 闭环调档驱动：把 `ldc.mbt` 的补偿折算与判据接进
// 真实求解迭代。
//
// 循环骨架（与 `oltc.mbt` 的 OLTC 驱动同构，但判据换成 LDC 补偿判据）：
//
//   1. 按当前档位算出调节器支路变比 k = 1 + tap·step，重建网络；
//   2. 前推回代求解一次潮流（必须收敛，不收敛直接透传 SweepErr）；
//   3. 读调节器二次侧（受控母线）a 相电压相量与该调节器支路的 a 相电流相量，
//      交给 `LdcCompensator::evaluate` 折算到 PT/CT 二次基准，得到补偿点电压模长
//      与动作状态；
//   4. 状态为升 / 降档则改一档并回到第 1 步重新求解；入带或顶到限位则停。
//
// 三个防呆：
// - 防抖：每一次动作都必须先有一次新鲜求解；同一档解出来不会重复动作，循环
//   里没有「改完档直接再判」的支路；
// - 重收敛再判：改档后下一轮必须重新解潮流且收敛成功，才允许下一次判动作；
//   潮流失败立即返回，不沿用旧解判方向；
// - 限位即停：升 / 降档钳到 ±16（或补偿器给定上下限）后，`AtUpperLimit` /
//   `AtLowerLimit` 直接终止，限位状态不再计入动作次数。
//
// 本轮边界（仍是缺口，见 `docs/ROADMAP.md`）：
// - 判据只取 a 相；官方 reg1/2/3 是三台分相独立调节器，合并成一条三相同档位
//   支路是固定档位层的近似，分相独立停位不在本轮；
// - 档位步进 `step`（每档变比增量）由调用方传入，台账 RegControl 行未给步进；
// - 时间延时（Delay）、分相 CT/PT 二次侧标定不在稳态回代里建模。

///|
/// 闭环驱动失败：控制输入问题用可读描述，潮流失败原样包进 `Sweep`。
pub enum LdcLoopErr {
  Control(String)
  Sweep(SweepErr)
}

///|
pub fn LdcLoopErr::describe(self : LdcLoopErr) -> String {
  match self {
    Control(msg) => msg
    Sweep(e) => "sweep: " + e.describe()
  }
}

///|
/// 一次 LDC 闭环运行的终态：最终补偿器（含停位档位）、最后一次潮流解、是否进带、
/// 每一步 `(档位, 补偿点电压模长[二次侧 V])` 轨迹、终止状态、求解次数与动作次数。
pub struct LdcRun {
  network : DistNet
  compensator : LdcCompensator
  result : SweepOk
  reached_band : Bool
  moves : Array[(Int32, Double)]
  stopped : LdcStatus
  sweep_count : Int32
  moves_count : Int32
}

///|
pub fn LdcRun::compensator(self : LdcRun) -> LdcCompensator {
  self.compensator
}

///|
pub fn LdcRun::result(self : LdcRun) -> SweepOk {
  self.result
}

///|
/// 最后一次潮流使用的网络，包含实际停位的变比。
pub fn LdcRun::solved_network(self : LdcRun) -> DistNet {
  self.network
}

///|
pub fn LdcRun::reached_band(self : LdcRun) -> Bool {
  self.reached_band
}

///|
/// 每一步轨迹：`(档位, 补偿点电压模长, 二次侧伏特)`。
pub fn LdcRun::moves(self : LdcRun) -> Array[(Int32, Double)] {
  self.moves
}

///|
pub fn LdcRun::stopped(self : LdcRun) -> LdcStatus {
  self.stopped
}

///|
/// 闭环过程中实际求解潮流的次数（首解 + 每次改档后各一次）。
pub fn LdcRun::sweep_count(self : LdcRun) -> Int32 {
  self.sweep_count
}

///|
/// 闭环过程中实际动作（升 / 降档）的次数；限位不算动作。
pub fn LdcRun::moves_count(self : LdcRun) -> Int32 {
  self.moves_count
}

///|
/// 定位受控母线与其上游调节器支路。节点不存在、没有父边、父边不是变压器支路，
/// 都按控制输入错误返回，不 panic。
fn ldc_controlled_indices(
  net : DistNet,
  topo : Topology,
  node_id : Int32,
) -> Result[(Int32, Int32), LdcLoopErr] {
  let node = match net.find_index(node_id) {
    Some(k) => k
    None =>
      return Err(
        Control("controlled node " + node_id.to_string() + " not found"),
      )
  }
  if topo.parent_edge().length() != net.node_count() {
    return Err(Sweep(TopologyMismatch))
  }
  let pe = topo.parent_edge()[node]
  if pe < 0 || pe >= net.edge_count() {
    return Err(Control("controlled node has no parent edge"))
  }
  let edge = net.edge_at(pe)
  if !edge.tx().enabled() {
    return Err(Control("controlled edge is not a regulator transformer branch"))
  }
  Ok((node, pe))
}

///|
/// LDC 闭环调档驱动（恒功率负荷）。
///
/// - `compensator`：已带 PT/CT 变比、R+jX、目标电压、死区与档位上下限的补偿器，
///   初始档位即闭环起点；
/// - `sense_node_id`：调节器二次侧测量母线编号；
/// - `step`：每档变比增量，k = 1 + tap·step；
/// - `v_nom_ln`：一次侧额定相电压（伏特，LN），用于 PT 二次侧折算；
/// - `s_phase_base_kva`：每相容量基准（kVA），用于 CT 二次侧折算；
/// - `max_moves`：允许的动作次数上限；闭环最多求解 `max_moves + 1` 次。
///
/// 控制输入不合法返回 `Control`；潮流失败透传 `Sweep`。
pub fn run_ldc(
  net : DistNet,
  topo : Topology,
  compensator : LdcCompensator,
  sense_node_id : Int32,
  step : Double,
  v_nom_ln : Double,
  s_phase_base_kva : Double,
  tol : Double,
  max_iter : Int32,
  max_moves : Int32,
) -> Result[LdcRun, LdcLoopErr] {
  if max_moves < 0 {
    return Err(Control("max_moves must be non-negative"))
  }
  if step != step || step <= 0.0 || step > 1.0e308 {
    return Err(Control("tap step must be a positive finite number"))
  }
  if v_nom_ln != v_nom_ln || v_nom_ln <= 0.0 {
    return Err(
      Control("phase nominal voltage must be a positive finite number"),
    )
  }
  if s_phase_base_kva != s_phase_base_kva || s_phase_base_kva <= 0.0 {
    return Err(Control("phase base kVA must be a positive finite number"))
  }
  let (node, pe) = match ldc_controlled_indices(net, topo, sense_node_id) {
    Ok(x) => x
    Err(e) => return Err(e)
  }
  let edges : Array[DistEdge] = []
  for e in 0..<net.edge_count() {
    edges.push(net.edge_at(e))
  }
  let mut cur = compensator
  let moves : Array[(Int32, Double)] = []
  let mut latest : (DistNet, SweepOk)? = None
  let mut reached = false
  let mut status : LdcStatus = LdcStatus::InBand
  let mut changes = 0
  let mut sweeps = 0
  let mut done = false
  while !done {
    // 防呆 2：改档后必须重建网络并重新求解，收敛成功才进下一步判据。
    let ratio = 1.0 + cur.tap().to_double() * step
    let base = net.edge_at(pe)
    edges[pe] = base.with_ratio(ratio)
    let net2 = DistNet::make(net.nodes(), edges, net.root_id(), net.v_root())
    let r = match sweep(net2, topo, tol, max_iter) {
      Ok(x) => x
      Err(e) => return Err(Sweep(e))
    }
    sweeps += 1
    let solved = r
    let v = solved.voltages()[node]
    let i = solved.branch_currents()[pe]
    // 本轮只判 a 相；b/c 分相独立调节器仍是缺口。
    let (_, mag, next_status) = cur.evaluate(
      v.a(),
      i.a(),
      v_nom_ln,
      s_phase_base_kva,
    )
    moves.push((cur.tap(), mag))
    latest = Some((net2, solved))
    status = next_status
    match status {
      InBand => {
        reached = true
        done = true
      }
      AtUpperLimit => done = true
      AtLowerLimit => done = true
      RaiseTap =>
        if changes >= max_moves {
          // 动作额度用完：保留最后一次判据方向，表示还想调但没额度。
          done = true
        } else {
          cur = cur.raise_tap()
          changes += 1
        }
      LowerTap =>
        if changes >= max_moves {
          done = true
        } else {
          cur = cur.lower_tap()
          changes += 1
        }
    }
  }
  let (network, result) = match latest {
    Some(r) => r
    None => return Err(Control("no sweep produced a result"))
  }
  Ok({
    network,
    compensator: cur,
    result,
    reached_band: reached,
    moves,
    stopped: status,
    sweep_count: sweeps,
    moves_count: changes,
  })
}
