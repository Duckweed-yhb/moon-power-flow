// dist/regcontrol.mbt — 多调压器闭环（RegControl）驱动。
//
// 在潮流迭代外做抽头步进：每轮按各控制器的当前档位重建网络、求解一次前推
// 回代，再按 OpenDSS RegControl 的量测口径（受控绕组侧电压 / 电流、PT/CT 折算、
// 线路压降补偿 R+jX、Vreg/Band 死区）逐控制器判升/降/保持，改档后重新求解，
// 直到全部控制器入带或顶限位，或达到控制步数上限。
//
// 与 `ldc_loop.mbt` 的关系：判据层共用 `LdcCompensator`（`dist/ldc.mbt`），
// 闭环骨架则从「单个调节器支路三相」扩为「多个调节器支路、每个控制器可指定
// 受控相与首/次侧」。IEEE 123 的 7 个 RegControl 分属 4 条调节器支路，其中
// reg1a 为三相联动一把抽头（由首所列相测量），reg2a/reg3a/reg3c/reg4a/4b/4c
// 各自只控一相。
//
// 口径限制（与 `docs/ROADMAP.md` M2 一致）：OpenDSS 的 Delay / TapDelay 是
// 秒级时间参数，稳态闭环没有时间轴；这里把延时按「控制拍」交给调用方
// （`delay_ticks` / `min_interval_ticks`，缺省 0 对应控制收敛后的稳态，与
// OpenDSS `controlmode=static` 的最终档位同口径）。OpenDSS 原始 Delay /
// TapDelay 值随加载清单记录，不在求解器内猜秒与拍的换算。

///|
/// 闭环控制失败：参数/网络输入错误用 Control，潮流不收敛/非法原样包进 Sweep。
pub enum RegControlErr {
  Control(String)
  Sweep(SweepErr)
}

///|
pub fn RegControlErr::describe(self : RegControlErr) -> String {
  match self {
    Control(msg) => msg
    Sweep(e) => "sweep: " + e.describe()
  }
}

///|
/// 一个 RegControl 的完整控制参数。
///
/// - `name`：OpenDSS RegControl 名（如 `creg1a`）；
/// - `edge_index`：该控制器所在调节器支路在 `DistNet` 里的支路下标；
/// - `phases`：受该控制器抽头影响的相（0=a、1=b、2=c）；三相联动为 [0,1,2]，
///   单相为长度为 1 的数组。多相控制器的量测取 `phases[0]`（OpenDSS 3 相
///   变压器一把抽头按首所列相控制）；
/// - `winding`：受控绕组编号（1=原边，2=副边）；决定量测取哪一侧的电压与
///   电流（首/次侧）；
/// - `step`：每档变比增量（OpenDSS 默认 32 档 ±10% → 0.00625）；
/// - `compensator`：PT/CT、R/X、Vreg/Band、当前档位与上下限；
/// - `delay_sec` / `tap_delay_sec`：OpenDSS 报告的时间参数（秒），随配置记录，
///   控制拍延时由 `run_regcontrol` 的 `delay_ticks` 显式给出。
pub struct RegControlSpec {
  name : String
  edge_index : Int32
  phases : Array[Int32]
  winding : Int32
  step : Double
  compensator : LdcCompensator
  delay_sec : Double
  tap_delay_sec : Double
}

///|
/// 构造控制器参数并做基本校验：支路下标非负、受控相 0..2 且不重复、绕组为
/// 1 或 2、档距为正有限数、延时参数非负有限数。
pub fn RegControlSpec::new(
  name : String,
  edge_index : Int32,
  phases : Array[Int32],
  winding : Int32,
  step : Double,
  compensator : LdcCompensator,
) -> Result[RegControlSpec, String] {
  if edge_index < 0 {
    return Err("regcontrol " + name + ": edge_index must be non-negative")
  }
  if phases.length() == 0 {
    return Err("regcontrol " + name + ": phases must not be empty")
  }
  if phases.length() > 3 {
    return Err("regcontrol " + name + ": at most 3 phases")
  }
  for i, p in phases {
    if p < 0 || p > 2 {
      return Err("regcontrol " + name + ": phase out of range")
    }
    for j, q in phases {
      if i < j && p == q {
        return Err("regcontrol " + name + ": duplicate phase")
      }
    }
  }
  if winding != 1 && winding != 2 {
    return Err("regcontrol " + name + ": winding must be 1 or 2")
  }
  if step != step || step <= 0.0 || step > 1.0e308 {
    return Err("regcontrol " + name + ": tap step must be positive finite")
  }
  Ok({
    name,
    edge_index,
    phases,
    winding,
    step,
    compensator,
    delay_sec: 0.0,
    tap_delay_sec: 0.0,
  })
}

///|
/// 记录 OpenDSS 报告的 Delay / TapDelay（秒），仅作配置留档。
pub fn RegControlSpec::with_delay_seconds(
  self : RegControlSpec,
  delay_sec : Double,
  tap_delay_sec : Double,
) -> RegControlSpec {
  { ..self, delay_sec, tap_delay_sec, }
}

///|
/// 替换控制器当前的补偿器（改档后产生新 spec 时用）。
pub fn RegControlSpec::with_compensator(
  self : RegControlSpec,
  compensator : LdcCompensator,
) -> RegControlSpec {
  { ..self, compensator, }
}

///|
pub fn RegControlSpec::name(self : RegControlSpec) -> String {
  self.name
}

///|
pub fn RegControlSpec::edge_index(self : RegControlSpec) -> Int32 {
  self.edge_index
}

///|
pub fn RegControlSpec::phases(self : RegControlSpec) -> Array[Int32] {
  self.phases
}

///|
pub fn RegControlSpec::winding(self : RegControlSpec) -> Int32 {
  self.winding
}

///|
pub fn RegControlSpec::step(self : RegControlSpec) -> Double {
  self.step
}

///|
pub fn RegControlSpec::compensator(self : RegControlSpec) -> LdcCompensator {
  self.compensator
}

///|
pub fn RegControlSpec::tap(self : RegControlSpec) -> Int32 {
  self.compensator.tap()
}

///|
pub fn RegControlSpec::delay_sec(self : RegControlSpec) -> Double {
  self.delay_sec
}

///|
pub fn RegControlSpec::tap_delay_sec(self : RegControlSpec) -> Double {
  self.tap_delay_sec
}

///|
/// 多调压器闭环结果：最终网络、最后一次潮流解、控制器终态配置（含最终档位）、
/// 逐控制器入带/终止状态、求解次数、控制轮数与逐控制器动作次数。
pub struct RegControlRun {
  network : DistNet
  result : SweepOk
  specs : Array[RegControlSpec]
  in_band : Array[Bool]
  stopped : Array[LdcStatus]
  v_comp : Array[Double]
  sweeps : Int32
  control_iters : Int32
  moves : Array[Int32]
  converged : Bool
  max_steps_reached : Bool
}

///|
pub fn RegControlRun::solved_network(self : RegControlRun) -> DistNet {
  self.network
}

///|
pub fn RegControlRun::result(self : RegControlRun) -> SweepOk {
  self.result
}

///|
pub fn RegControlRun::specs(self : RegControlRun) -> Array[RegControlSpec] {
  self.specs
}

///|
/// 逐控制器最终档位（数组顺序与输入 specs 一致）。
pub fn RegControlRun::taps(self : RegControlRun) -> Array[Int32] {
  let out : Array[Int32] = []
  for s in self.specs {
    out.push(s.tap())
  }
  out
}

///|
/// 逐控制器是否入带。
pub fn RegControlRun::in_band(self : RegControlRun) -> Array[Bool] {
  self.in_band
}

///|
/// 逐控制器最后判据状态（InBand / AtUpperLimit / AtLowerLimit / RaiseTap / LowerTap）。
pub fn RegControlRun::stopped(self : RegControlRun) -> Array[LdcStatus] {
  self.stopped
}

///|
/// 逐控制器最后判据的补偿点电压模长（PT/CT 二次侧伏特）。
pub fn RegControlRun::v_comp(self : RegControlRun) -> Array[Double] {
  self.v_comp
}

///|
/// 潮流求解次数（每轮控制判据前各解一次）。
pub fn RegControlRun::sweep_count(self : RegControlRun) -> Int32 {
  self.sweeps
}

///|
/// 控制轮数（与求解次数同口径：每轮先求解再判）。
pub fn RegControlRun::control_iters(self : RegControlRun) -> Int32 {
  self.control_iters
}

///|
/// 逐控制器成功动作（升/降档）的次数。
pub fn RegControlRun::moves(self : RegControlRun) -> Array[Int32] {
  self.moves
}

///|
/// 是否收敛：全部控制器入带或顶到上下限（不是在 RaiseTap/LowerTap 上耗尽步数）。
pub fn RegControlRun::converged(self : RegControlRun) -> Bool {
  self.converged
}

///|
/// 是否因达到 `max_control_steps` 而停止（此时 `converged` 为 false）。
pub fn RegControlRun::max_steps_reached(self : RegControlRun) -> Bool {
  self.max_steps_reached
}

///|
fn regcontrol_phase(v : Phasor, phase : Int32) -> @model.Cx {
  match phase {
    0 => v.a()
    1 => v.b()
    _ => v.c()
  }
}

///|
/// 按各控制器当前档位重建网络：每个受控相的实际变比 = 原支路该相变比 ×
/// (1 + tap·step)。未受控支路原样保留；源阻抗等字段一并保留。
fn regcontrol_apply_taps(
  net : DistNet,
  specs : Array[RegControlSpec],
) -> DistNet {
  let edges : Array[DistEdge] = []
  for k in 0..<net.edge_count() {
    let edge = net.edge_at(k)
    let mut touched = false
    let tx = edge.tx()
    let ra = tx.ratio_of(0)
    let rb = tx.ratio_of(1)
    let rc = tx.ratio_of(2)
    let ratios : Array[Double] = [ra, rb, rc]
    for s in specs {
      if s.edge_index() == k {
        touched = true
        let factor = 1.0 + s.tap().to_double() * s.step()
        for p in s.phases() {
          ratios[p] = (match p {
              0 => ra
              1 => rb
              _ => rc
            }) *
            factor
        }
      }
    }
    if touched {
      edges.push(
        edge.with_phase_ratios(
          phasor(
            @model.cx(ratios[0], 0.0),
            @model.cx(ratios[1], 0.0),
            @model.cx(ratios[2], 0.0),
          ),
        ),
      )
    } else {
      edges.push(edge)
    }
  }
  DistNet::make(net.nodes(), edges, net.root_id(), net.v_root()).with_source_impedance(
    net.source_impedance(),
  )
}

///|
/// 单控制器一次量测：返回 (状态, 补偿点模长)。`v_pu` / `i_pu` 取受控绕组侧
/// （winding=2 取副边母线电压与副边支路电流；winding=1 取原边母线电压与经
/// `tx_primary_current` 折算的原边电流），再按 `zone` 折算到 PT/CT 二次侧。
fn regcontrol_evaluate(
  net : DistNet,
  solved : SweepOk,
  spec : RegControlSpec,
  zone : ZoneBase,
) -> Result[(LdcStatus, Double), RegControlErr] {
  let edge = net.edge_at(spec.edge_index())
  let from_idx = match net.find_index(edge.from_id()) {
    Some(k) => k
    None => return Err(Control("regcontrol: from node not found"))
  }
  let to_idx = match net.find_index(edge.to_id()) {
    Some(k) => k
    None => return Err(Control("regcontrol: to node not found"))
  }
  let i_sec = solved.branch_currents()[spec.edge_index()]
  let (node_idx, current) = if spec.winding() == 2 {
    (to_idx, i_sec)
  } else if edge.tx().enabled() {
    (from_idx, tx_primary_current(edge.tx(), i_sec))
  } else {
    return Err(Control("regcontrol: winding=1 on non-transformer branch"))
  }
  let phase = spec.phases()[0]
  let v_phase = regcontrol_phase(solved.voltages()[node_idx], phase)
  let i_phase = regcontrol_phase(current, phase)
  let (_, mag, status) = spec
    .compensator()
    .evaluate_zone_dir(v_phase, i_phase, zone, false)
  Ok((status, mag))
}

///|
/// 四舍五入到最近整数（Double → Int32），用于按电压误差估算一次抽头步数。
fn regcontrol_round_near(x : Double) -> Int32 {
  if x >= 0.0 {
    (x + 0.5).to_int()
  } else {
    -(-x + 0.5).to_int()
  }
}

///|
/// 多调压器闭环（稳态抽头步进）。
///
/// - `specs`：全部控制器，初始档位在各自的 `LdcCompensator` 中；
/// - `zone`：所有调节器所在电压区的基准（线电压 + 三相容量），PT/CT 折算由它派生；
/// - `tol/max_iter`：每次潮流求解的收敛配置，透传 `sweep`；
/// - `max_control_steps`：控制轮数上限（至少 1）；达到上限仍有控制器想动则
///   返回 `Ok` 但 `converged=false`、`max_steps_reached=true`；
/// - `delay_ticks` / `min_interval_ticks`：控制拍延时与同控制器两次动作的最小
///   间隔（缺省 0，对应稳态静态收敛；与 `run_ldc_phases` 同口径）。
pub fn run_regcontrol(
  net : DistNet,
  topo : Topology,
  specs : Array[RegControlSpec],
  zone : ZoneBase,
  tol : Double,
  max_iter : Int32,
  max_control_steps : Int32,
  delay_ticks? : Int32,
  min_interval_ticks? : Int32,
) -> Result[RegControlRun, RegControlErr] {
  let delay = delay_ticks.unwrap_or(0)
  let min_iv = min_interval_ticks.unwrap_or(0)
  if max_control_steps <= 0 {
    return Err(Control("max_control_steps must be positive"))
  }
  if delay < 0 || min_iv < 0 {
    return Err(
      Control("delay_ticks and min_interval_ticks must be non-negative"),
    )
  }
  if specs.length() == 0 {
    return Err(Control("regcontrol: at least one control spec is required"))
  }
  for s in specs {
    if s.edge_index() >= net.edge_count() {
      return Err(
        Control("regcontrol " + s.name() + ": edge_index out of range"),
      )
    }
    if !net.edge_at(s.edge_index()).tx().enabled() {
      return Err(
        Control("regcontrol " + s.name() + ": edge is not a transformer branch"),
      )
    }
  }
  let active : Array[RegControlSpec] = []
  for s in specs {
    active.push(s)
  }
  let n = active.length()
  let in_band : Array[Bool] = []
  let stopped : Array[LdcStatus] = []
  let v_comp : Array[Double] = []
  let moves : Array[Int32] = []
  for _ in 0..<n {
    in_band.push(false)
    stopped.push(LdcStatus::InBand)
    v_comp.push(0.0)
    moves.push(0)
  }
  let pending_dir : Array[Int32] = []
  let pending_ticks : Array[Int32] = []
  let last_change : Array[Int32] = []
  for _ in 0..<n {
    pending_dir.push(0)
    pending_ticks.push(0)
    last_change.push(-min_iv - 1)
  }
  let mut sweeps = 0
  let mut tick = 0
  let mut latest_net = net
  let mut latest_solved : SweepOk? = None
  let mut converged = false
  let mut max_steps_reached = false
  // 防死循环：控制拍总数上限（同时受 max_control_steps 与延时预算约束）。
  let max_ticks = if delay == 0 && min_iv == 0 {
    max_control_steps
  } else {
    (max_control_steps + 2) * (delay + min_iv + 2)
  }
  while sweeps < max_control_steps {
    tick += 1
    if tick > max_ticks {
      max_steps_reached = true
      break
    }
    let net_now = regcontrol_apply_taps(net, active)
    let solved = match sweep(net_now, topo, tol, max_iter) {
      Ok(x) => x
      Err(e) => return Err(Sweep(e))
    }
    sweeps += 1
    latest_net = net_now
    latest_solved = Some(solved)
    let mut wanted = false
    // 最后一轮求解后不再改档（否则结果档位与最后一次潮流解不对应）。
    let can_move = sweeps < max_control_steps
    for p in 0..<n {
      let (status, mag) = match
        regcontrol_evaluate(net_now, solved, active[p], zone) {
        Ok(x) => x
        Err(e) => return Err(e)
      }
      v_comp[p] = mag
      stopped[p] = status
      in_band[p] = status is InBand
      let dir = match status {
        RaiseTap => 1
        LowerTap => -1
        _ => 0
      }
      if dir == 0 {
        pending_dir[p] = 0
        pending_ticks[p] = 0
      } else {
        wanted = true
        if pending_dir[p] == dir {
          pending_ticks[p] += 1
        } else {
          pending_dir[p] = dir
          pending_ticks[p] = 1
        }
        let dwell_ok = pending_ticks[p] > delay
        let gap_ok = tick - last_change[p] >= min_iv
        if can_move && dwell_ok && gap_ok {
          let target = active[p].compensator().v_reg()
          // OpenDSS RegControl 的抽头动作估计按约 1% 目标电压/档估算初始步数
          // （实测 OpenDSS static 轨迹 0→10→14→15 / 0→4→6 与该 1% 比例一致），
          // 之后每轮重新量测，误差变小时自然回到 1 档步进。
          let raw = (target - mag) / (target * 0.01)
          let mut delta = regcontrol_round_near(raw)
          if delta == 0 {
            delta = dir
          }
          let max_change = 16
          if delta > max_change {
            delta = max_change
          }
          if delta < -max_change {
            delta = -max_change
          }
          let mut applied = 0
          if delta > 0 {
            for _ in 0..<delta {
              let before = active[p].tap()
              active[p] = active[p].with_compensator(
                active[p].compensator().raise_tap(),
              )
              if active[p].tap() == before {
                break
              }
              applied += 1
            }
          } else if delta < 0 {
            for _ in 0..<-delta {
              let before = active[p].tap()
              active[p] = active[p].with_compensator(
                active[p].compensator().lower_tap(),
              )
              if active[p].tap() == before {
                break
              }
              applied += 1
            }
          }
          if applied > 0 {
            moves[p] += applied
            last_change[p] = tick
            pending_ticks[p] = 0
          }
        }
      }
    }
    if !wanted {
      converged = true
      break
    }
  }
  if !converged && sweeps >= max_control_steps {
    max_steps_reached = true
  }
  let final_solved = match latest_solved {
    Some(x) => x
    None => return Err(Control("regcontrol: no sweep produced a result"))
  }
  Ok({
    network: latest_net,
    result: final_solved,
    specs: active,
    in_band,
    stopped,
    v_comp,
    sweeps,
    control_iters: sweeps,
    moves,
    converged,
    max_steps_reached,
  })
}

///|
/// OpenDSS `controlmode=static` 控制队列口径的多控制器闭环。
///
/// 与 `run_regcontrol` 的区别：
/// - 抽头步数按 OpenDSS `RegControl.Sample` 的静态口径推导：
///   `BoostNeeded = (Vreg − Vcomp)·PTRatio / BaseVoltage`（p.u.），
///   `Pending = Round(BoostNeeded / step)` 档；`AtLeastOneTap` 实际每拍动作
///   `trunc(0.7·|Pending|)` 档（至少 1 档，至多 16 档）；
/// - 每个控制器按 OpenDSS 记录的 `Delay` 秒（`delay_sec`）排队，每轮只执行队列中
///   “最近”的一组控制器（`ControlQueue.DoNearestActions`，静态模式不推进时间）。
///   延时相同的控制器同拍动作；延时 15 s / 30 s 两组按先后顺序动作。
///
/// 这复现了 IEEE 34 Mod 2（reg1 Delay=15 / reg2 Delay=30）的 OpenDSS 静态终态；
/// `run_regcontrol` 保持控制拍口径不变（同延时 123 与合成场景继续使用）。
pub fn run_regcontrol_opendss_static(
  net : DistNet,
  topo : Topology,
  specs : Array[RegControlSpec],
  zone : ZoneBase,
  tol : Double,
  max_iter : Int32,
  max_control_steps : Int32,
) -> Result[RegControlRun, RegControlErr] {
  if max_control_steps <= 0 {
    return Err(Control("max_control_steps must be positive"))
  }
  if specs.length() == 0 {
    return Err(Control("regcontrol: at least one control spec is required"))
  }
  for s in specs {
    if s.edge_index() >= net.edge_count() {
      return Err(
        Control("regcontrol " + s.name() + ": edge_index out of range"),
      )
    }
    if !net.edge_at(s.edge_index()).tx().enabled() {
      return Err(
        Control("regcontrol " + s.name() + ": edge is not a transformer branch"),
      )
    }
  }
  let active : Array[RegControlSpec] = []
  for s in specs {
    active.push(s)
  }
  let n = active.length()
  let in_band : Array[Bool] = []
  let stopped : Array[LdcStatus] = []
  let v_comp : Array[Double] = []
  let moves : Array[Int32] = []
  let armed : Array[Bool] = []
  let queued_at : Array[Double] = []
  let pending : Array[Int32] = []
  for _ in 0..<n {
    in_band.push(false)
    stopped.push(LdcStatus::InBand)
    v_comp.push(0.0)
    moves.push(0)
    armed.push(false)
    queued_at.push(0.0)
    pending.push(0)
  }
  let mut sweeps = 0
  let mut latest_net = net
  let mut latest_solved : SweepOk? = None
  let mut converged = false
  let mut max_steps_reached = false
  while sweeps < max_control_steps {
    let net_now = regcontrol_apply_taps(net, active)
    let solved = match sweep(net_now, topo, tol, max_iter) {
      Ok(x) => x
      Err(e) => return Err(Sweep(e))
    }
    sweeps += 1
    latest_net = net_now
    latest_solved = Some(solved)
    // Sample all controls: update compensated voltage and pending tap action.
    for p in 0..<n {
      let (status, mag) = match
        regcontrol_evaluate(net_now, solved, active[p], zone) {
        Ok(x) => x
        Err(e) => return Err(e)
      }
      v_comp[p] = mag
      stopped[p] = status
      in_band[p] = status is InBand
      let dir = match status {
        RaiseTap => 1
        LowerTap => -1
        _ => 0
      }
      if dir == 0 {
        armed[p] = false
        pending[p] = 0
      } else {
        let comp = active[p].compensator()
        let target = comp.v_reg()
        let base_pt = zone.phase_voltage_kv() * 1000.0 / comp.pt_ratio()
        let boost = (target - mag) / base_pt
        let mut inc = regcontrol_round_near(boost / active[p].step())
        if inc == 0 {
          inc = dir
        }
        let mag_inc = if inc >= 0 { inc } else { -inc }
        let mut count = (0.7 * mag_inc.to_double()).to_int()
        if count == 0 {
          count = 1
        }
        let max_change = 16
        if count > max_change {
          count = max_change
        }
        pending[p] = if inc > 0 { count } else { -count }
        if !armed[p] {
          armed[p] = true
          queued_at[p] = active[p].delay_sec()
        }
      }
    }
    // DoNearestActions: execute the armed group with the nearest queued time.
    let mut min_t = 0.0
    let mut any = false
    for p in 0..<n {
      if armed[p] && (!any || queued_at[p] < min_t) {
        min_t = queued_at[p]
        any = true
      }
    }
    if !any {
      converged = true
      break
    }
    if sweeps >= max_control_steps {
      max_steps_reached = true
      break
    }
    for p in 0..<n {
      if armed[p] && (queued_at[p] - min_t).abs() <= 1.0e-12 {
        let d = pending[p]
        let mut applied = 0
        if d > 0 {
          for _ in 0..<d {
            let before = active[p].tap()
            active[p] = active[p].with_compensator(
              active[p].compensator().raise_tap(),
            )
            if active[p].tap() == before {
              break
            }
            applied += 1
          }
        } else if d < 0 {
          for _ in 0..<-d {
            let before = active[p].tap()
            active[p] = active[p].with_compensator(
              active[p].compensator().lower_tap(),
            )
            if active[p].tap() == before {
              break
            }
            applied += 1
          }
        }
        if applied > 0 {
          moves[p] += applied
        }
        armed[p] = false
        pending[p] = 0
      }
    }
  }
  if !converged && sweeps >= max_control_steps {
    max_steps_reached = true
  }
  let final_solved = match latest_solved {
    Some(x) => x
    None => return Err(Control("regcontrol: no sweep produced a result"))
  }
  Ok({
    network: latest_net,
    result: final_solved,
    specs: active,
    in_band,
    stopped,
    v_comp,
    sweeps,
    control_iters: sweeps,
    moves,
    converged,
    max_steps_reached,
  })
}
