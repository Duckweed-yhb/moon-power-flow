// dist/ldc_loop.mbt — LDC 闭环调档驱动：分相独立档位，量测基准来自 ZoneBase。
//
// 循环骨架（与 `oltc.mbt` 的 OLTC 驱动同构，但判据换成 LDC 补偿判据）：
//
//   1. 每相按自己的档位算调节器支路变比 k_p = 1 + tap_p·step，重建网络；
//   2. 前推回代求解一次潮流（必须收敛，不收敛直接透传 SweepErr）；
//   3. 逐相读调节器二次侧（受控母线）电压相量与调节器支路电流相量，交给
//      `LdcCompensator::evaluate_zone` 折算到 PT/CT 二次基准，得到补偿点电压模长
//      与该相的动作状态；
//   4. 需要升 / 降档的相各自改一档，回到第 1 步重新求解；三相都入带或都顶限位则停。
//
// 三个防呆（与单档位版本一致）：
// - 防抖：每一次动作都必须先有一次新鲜求解；同一组档位解出来不会重复动作；
// - 重收敛再判：改档后下一轮必须重新求解且收敛成功，才允许下一次判动作；
// - 限位即停：某相钳到上限 / 下限后该相不再动作，但不影响其它相继续调。
//
// 分相独立（2026-12-12）：官方 reg1/reg2/reg3 是三台单相调节器，各挂一相，停位
// 本来就可以不同（OpenDSS 实测台账参数下停在 a=+9、b=+6、c=+9，见
// `docs/VERIFICATION.md` §3.6）。因此这里把「三相共用一档」换成「每相一档」，
// 三相的档位互不覆盖；单档位入口 `run_ldc` 保留为「三相给同一初始档位」的特例。
//
// 仍未建模（`docs/ROADMAP.md` 调压器条目）：
// - 时间延时（`Delay` / `TapDelay`）与最小动作间隔：稳态回代没有时间轴；
// - 双向（逆调压）判据、机械开关的动作约束。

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
/// 分相 LDC 闭环的终态：三相各自的补偿器（含停位档位）、最后一次潮流解、
/// 逐相是否入带、逐相终止状态、逐相补偿点模长、求解次数与总动作次数。
pub struct LdcRunPhases {
  network : DistNet
  compensators : Array[LdcCompensator]
  result : SweepOk
  in_band : Array[Bool]
  stopped : Array[LdcStatus]
  v_comp : Array[Double]
  reverse : Array[Bool]
  sweeps : Int32
  moves : Int32
  moves_per_phase : Array[Int32]
  trace_taps : Array[Array[Int32]]
  trace_v : Array[Array[Double]]
}

///|
pub fn LdcRunPhases::solved_network(self : LdcRunPhases) -> DistNet {
  self.network
}

///|
pub fn LdcRunPhases::result(self : LdcRunPhases) -> SweepOk {
  self.result
}

///|
/// 第 `phase`（0=a、1=b、2=c）的补偿器；越界返回 `None`。
pub fn LdcRunPhases::compensator(
  self : LdcRunPhases,
  phase : Int32,
) -> LdcCompensator? {
  self.compensators.get(phase)
}

///|
/// 三相停位档位 `(a, b, c)`。
pub fn LdcRunPhases::taps(self : LdcRunPhases) -> (Int32, Int32, Int32) {
  let a = self.compensators[0].tap()
  let b = self.compensators[1].tap()
  let c = self.compensators[2].tap()
  (a, b, c)
}

///|
/// 三相补偿点电压模长（PT/CT 二次侧伏特）。
pub fn LdcRunPhases::v_comp(self : LdcRunPhases) -> (Double, Double, Double) {
  (self.v_comp[0], self.v_comp[1], self.v_comp[2])
}

///|
/// 逐相功率方向：`true` 表示该相调节器支路复功率为负（功率倒送），此时用
/// 反向目标电压 / 死区判据。
pub fn LdcRunPhases::reverse(self : LdcRunPhases) -> Array[Bool] {
  self.reverse
}

///|
/// 逐相入带标记。
pub fn LdcRunPhases::in_band(self : LdcRunPhases) -> Array[Bool] {
  self.in_band
}

///|
/// 三相是否**都**入带。
pub fn LdcRunPhases::reached_band(self : LdcRunPhases) -> Bool {
  self.in_band[0] && self.in_band[1] && self.in_band[2]
}

///|
/// 逐相终止状态。
pub fn LdcRunPhases::stopped(self : LdcRunPhases) -> Array[LdcStatus] {
  self.stopped
}

///|
/// 闭环过程中实际求解潮流的次数（首解 + 每次改档后各一次）。
pub fn LdcRunPhases::sweep_count(self : LdcRunPhases) -> Int32 {
  self.sweeps
}

///|
/// 闭环过程中实际动作（升 / 降档）的次数总和；限位不算动作。
pub fn LdcRunPhases::moves_count(self : LdcRunPhases) -> Int32 {
  self.moves
}

///|
/// 逐相动作次数 `[a, b, c]`。分相独立后，某相入带就停在原地，其余相继续调，
/// 所以逐相次数才是「每相调了几挡」的真实口径。
pub fn LdcRunPhases::moves_per_phase(self : LdcRunPhases) -> Array[Int32] {
  self.moves_per_phase
}

///|
/// 每轮判据时的三相档位快照（动作**前**的档位，与单档位版的取值时机一致）。
pub fn LdcRunPhases::trace_taps(self : LdcRunPhases) -> Array[Array[Int32]] {
  self.trace_taps
}

///|
/// 每轮判据时的三相补偿点模长（PT/CT 二次侧伏特）。
pub fn LdcRunPhases::trace_v_comp(self : LdcRunPhases) -> Array[Array[Double]] {
  self.trace_v
}

///|
/// 单档位闭环结果（三相共用同一初始档位时的特例，保留给既有调用方）。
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
pub fn LdcRun::solved_network(self : LdcRun) -> DistNet {
  self.network
}

///|
pub fn LdcRun::reached_band(self : LdcRun) -> Bool {
  self.reached_band
}

///|
pub fn LdcRun::moves(self : LdcRun) -> Array[(Int32, Double)] {
  self.moves
}

///|
pub fn LdcRun::stopped(self : LdcRun) -> LdcStatus {
  self.stopped
}

///|
pub fn LdcRun::sweep_count(self : LdcRun) -> Int32 {
  self.sweep_count
}

///|
pub fn LdcRun::moves_count(self : LdcRun) -> Int32 {
  self.moves_count
}

///|
/// 一次「按当前档位重建 + 求解」的结果，避免在签名里写元组类型。
priv struct LdcSweep {
  net : DistNet
  solved : SweepOk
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
fn ldc_check_inputs(
  step : Double,
  zone : ZoneBase,
  max_moves : Int32,
) -> Result[Unit, LdcLoopErr] {
  if max_moves < 0 {
    return Err(Control("max_moves must be non-negative"))
  }
  if step != step || step <= 0.0 || step > 1.0e308 {
    return Err(Control("tap step must be a positive finite number"))
  }
  if !(zone.voltage_kv() > 0.0) || !(zone.capacity_kva() > 0.0) {
    return Err(Control("voltage zone base must be positive"))
  }
  Ok(())
}

///|
/// 三相等长检查：分相闭环必须正好三个补偿器。
fn ldc_triple(comps : Array[LdcCompensator]) -> Result[Unit, LdcLoopErr] {
  if comps.length() != 3 {
    return Err(
      Control(
        "per-phase LDC needs exactly 3 compensators (a/b/c), got " +
        comps.length().to_string(),
      ),
    )
  }
  Ok(())
}

///|
/// 按三相档位重建网络并求解一次；`pe` 为调节器支路下标。
fn ldc_solve_with_taps(
  net : DistNet,
  topo : Topology,
  comps : Array[LdcCompensator],
  pe : Int32,
  step : Double,
  tol : Double,
  max_iter : Int32,
) -> Result[LdcSweep, LdcLoopErr] {
  let ratios = phasor(
    @model.cx(1.0 + comps[0].tap().to_double() * step, 0.0),
    @model.cx(1.0 + comps[1].tap().to_double() * step, 0.0),
    @model.cx(1.0 + comps[2].tap().to_double() * step, 0.0),
  )
  let edges : Array[DistEdge] = []
  for e in 0..<net.edge_count() {
    if e == pe {
      edges.push(net.edge_at(e).with_phase_ratios(ratios))
    } else {
      edges.push(net.edge_at(e))
    }
  }
  let net2 = DistNet::make(net.nodes(), edges, net.root_id(), net.v_root())
  let solved = match sweep(net2, topo, tol, max_iter) {
    Ok(x) => x
    Err(e) => return Err(Sweep(e))
  }
  Ok({ net: net2, solved, })
}

///|
/// 分相 LDC 闭环调档驱动（恒功率负荷）。
///
/// - `compensators`：正好三个补偿器（a/b/c），初始档位即各相闭环起点；
/// - `sense_node_id`：调节器二次侧测量母线编号（三相共用同一个受控母线）；
/// - `step`：每档变比增量，k_p = 1 + tap_p·step；
/// - `zone`：该调节器所在电压区的基准（线电压 + 三相容量），PT/CT 折算全部由它派生；
/// - `max_moves`：**每相**允许的动作次数上限；闭环最多求解 `max_moves + 1` 次；
/// - `delay_ticks?`：动作延时，按「控制拍」计——同方向越界连续 `delay_ticks + 1` 拍
///   才允许动作（0 即立即动作，旧行为）；
/// - `min_interval_ticks?`：同一相两次动作之间至少间隔的控制拍数（0 即不限制）。
///
/// 延时按拍计而不是秒：稳态回代没有时间轴。与 OpenDSS `Delay` / `TapDelay`（秒）的
/// 换算需要采样周期 Δt：`ticks = ceil(seconds / Δt)`，写进结果文档，不在这里猜。
///
/// 三相档位互不覆盖：某相入带或顶限位后停在原地，其它相继续调。方向按调节器支路
/// 复功率符号逐相判定，倒送时用 `v_reg_rev` / `band_rev`。
pub fn run_ldc_phases(
  net : DistNet,
  topo : Topology,
  compensators : Array[LdcCompensator],
  sense_node_id : Int32,
  step : Double,
  zone : ZoneBase,
  tol : Double,
  max_iter : Int32,
  max_moves : Int32,
  delay_ticks? : Int32,
  min_interval_ticks? : Int32,
) -> Result[LdcRunPhases, LdcLoopErr] {
  let delay = delay_ticks.unwrap_or(0)
  let min_iv = min_interval_ticks.unwrap_or(0)
  if delay < 0 {
    return Err(Control("delay_ticks must be non-negative"))
  }
  if min_iv < 0 {
    return Err(Control("min_interval_ticks must be non-negative"))
  }
  match ldc_triple(compensators) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  match ldc_check_inputs(step, zone, max_moves) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let (node, pe) = match ldc_controlled_indices(net, topo, sense_node_id) {
    Ok(x) => x
    Err(e) => return Err(e)
  }
  let comps : Array[LdcCompensator] = []
  for c in compensators {
    comps.push(c)
  }
  let per_phase_moves : Array[Int32] = [0, 0, 0]
  let in_band : Array[Bool] = [false, false, false]
  let stopped : Array[LdcStatus] = [
    LdcStatus::InBand,
    LdcStatus::InBand,
    LdcStatus::InBand,
  ]
  let v_comp : Array[Double] = [0.0, 0.0, 0.0]
  let reverse : Array[Bool] = [false, false, false]
  // 延时 / 最小间隔的逐相状态：方向（+1 升、-1 降、0 无）、连续同向拍数、上次动作拍。
  let pending_dir : Array[Int32] = [0, 0, 0]
  let pending_ticks : Array[Int32] = [0, 0, 0]
  let last_change : Array[Int32] = [-min_iv - 1, -min_iv - 1, -min_iv - 1]
  let trace_taps : Array[Array[Int32]] = []
  let trace_v : Array[Array[Double]] = []
  let mut latest : LdcSweep? = None
  let mut sweeps = 0
  let mut total_moves = 0
  let mut tick = 0
  // 拍数上限：留足延时与间隔的余量，超出即报错而不是死循环。
  let max_ticks = (max_moves + 2) * (delay + min_iv + 2)
  let mut done = false
  while !done {
    if tick >= max_ticks {
      return Err(Control("control tick budget exhausted before settling"))
    }
    // 防呆 2：改档后必须重建网络并重新求解，收敛成功才进下一步判据。
    let step_result = match
      ldc_solve_with_taps(net, topo, comps, pe, step, tol, max_iter) {
      Ok(x) => x
      Err(e) => return Err(e)
    }
    sweeps += 1
    latest = Some(step_result)
    let solved = step_result.solved
    let v = solved.voltages()[node]
    let i = solved.branch_currents()[pe]
    let volt : Array[@model.Cx] = [v.a(), v.b(), v.c()]
    let cur : Array[@model.Cx] = [i.a(), i.b(), i.c()]
    // 逐相判据：每相用自己的电压 / 电流折算，互不干扰；方向按支路复功率符号判。
    let next : Array[LdcStatus] = [
      LdcStatus::InBand,
      LdcStatus::InBand,
      LdcStatus::InBand,
    ]
    for p in 0..<3 {
      reverse[p] = power_flows_reverse(volt[p], cur[p])
      let (_, mag, status) = comps[p].evaluate_zone_dir(
        volt[p],
        cur[p],
        zone,
        reverse[p],
      )
      v_comp[p] = mag
      next[p] = status
      in_band[p] = status is InBand
      stopped[p] = status
    }
    // 轨迹记在动作**前**：与单档位版的 `moves.push((cur.tap(), mag))` 同口径。
    trace_taps.push([comps[0].tap(), comps[1].tap(), comps[2].tap()])
    trace_v.push([v_comp[0], v_comp[1], v_comp[2]])
    // 动作判据：方向 + 连续拍数（延时）+ 与上次动作的间距（最小间隔）。
    let mut wanted = false
    for p in 0..<3 {
      let dir = match next[p] {
        RaiseTap => 1
        LowerTap => -1
        _ => 0
      }
      if dir == 0 {
        pending_dir[p] = 0
        pending_ticks[p] = 0
      } else if per_phase_moves[p] < max_moves {
        // 还有额度才算「还想动」：额度用完的相不阻止循环收敛。
        wanted = true
        if pending_dir[p] == dir {
          pending_ticks[p] += 1
        } else {
          pending_dir[p] = dir
          pending_ticks[p] = 1
        }
        let dwell_ok = pending_ticks[p] > delay
        let gap_ok = tick - last_change[p] >= min_iv
        if dwell_ok && gap_ok {
          comps[p] = if dir > 0 {
            comps[p].raise_tap()
          } else {
            comps[p].lower_tap()
          }
          per_phase_moves[p] += 1
          total_moves += 1
          last_change[p] = tick
          pending_ticks[p] = 0
        }
      }
    }
    if !wanted {
      done = true
    }
    tick += 1
  }
  let last = match latest {
    Some(r) => r
    None => return Err(Control("no sweep produced a result"))
  }
  Ok({
    network: last.net,
    compensators: comps,
    result: last.solved,
    in_band,
    stopped,
    v_comp,
    reverse,
    sweeps,
    moves: total_moves,
    moves_per_phase: per_phase_moves,
    trace_taps,
    trace_v,
  })
}

///|
/// 单档位入口（三相共用同一初始档位）：分相引擎的特例，返回值退化为一份轨迹。
/// 受控母线、量测基准与判据与 `run_ldc_phases` 完全一致。
pub fn run_ldc(
  net : DistNet,
  topo : Topology,
  compensator : LdcCompensator,
  sense_node_id : Int32,
  step : Double,
  zone : ZoneBase,
  tol : Double,
  max_iter : Int32,
  max_moves : Int32,
  delay_ticks? : Int32,
  min_interval_ticks? : Int32,
) -> Result[LdcRun, LdcLoopErr] {
  let comps : Array[LdcCompensator] = [compensator, compensator, compensator]
  let run = match
    run_ldc_phases(
      net,
      topo,
      comps,
      sense_node_id,
      step,
      zone,
      tol,
      max_iter,
      max_moves,
      delay_ticks=delay_ticks.unwrap_or(0),
      min_interval_ticks=min_interval_ticks.unwrap_or(0),
    ) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  let first = match run.compensator(0) {
    Some(c) => c
    None => compensator
  }
  // 单档位轨迹：取 a 相那一列，与旧版 `moves` 逐项同口径。
  let trace_t = run.trace_taps()
  let trace_v = run.trace_v_comp()
  let moves : Array[(Int32, Double)] = []
  for i in 0..<trace_t.length() {
    moves.push((trace_t[i][0], trace_v[i][0]))
  }
  Ok({
    network: run.solved_network(),
    compensator: first,
    result: run.result(),
    reached_band: run.reached_band(),
    moves,
    stopped: run.stopped()[0],
    sweep_count: run.sweep_count(),
    // 单档位入口：三相同步动作，单相次数就是「调了几挡」。
    moves_count: run.moves_per_phase()[0],
  })
}
