// dist/regcontrol_timing.mbt — 按秒与采样步长 Δt 的调压器离散事件时序，
// 以及分接头动作次数 / 机械寿命上限。
//
// 与 `run_regcontrol` 的控制拍（`delay_ticks` / `min_interval_ticks`）不同：
// 这里把 `RegControlSpec` 上记录的 OpenDSS `Delay` / `TapDelay`（秒）换算到
// 采样网格 `tick = k · Δt` 的事件时刻；每个控制器一次动作只改一档，动作之间
// 受 TapDelay 间隔约束，每次档位变化计入该控制器的动作次数。稳态潮流仍复用
// `sweep`，不建立 EMT / 时域微分方程。
//
// 口径边界：
// - 负荷为静态快照；时间推进只驱动控制事件，不模拟负荷曲线；
// - `Delay` 是同一方向连续越界后首次动作前的等待；`TapDelay` 是每次档位
//   变化后下一次动作的最小间隔；两者都按 `ceil(seconds / Δt)` 落到采样拍；
// - 达到 `max_tap_operations` 后不再动作，并给出显式状态
//   `OperationLimitReached`；
// - 未到达动作条件但已到 `horizon_sec` 的控制器状态为 `Pending`。

///|
/// 定时闭环的逐控制器终止状态。
pub enum TimedControlStop {
  InBand
  AtUpperLimit
  AtLowerLimit
  OperationLimitReached
  Pending
  LifeOperationBudgetExhausted
  LifeWearBudgetExhausted
}

///|
pub fn TimedControlStop::describe(self : TimedControlStop) -> String {
  match self {
    InBand => "in compensation band"
    AtUpperLimit => "at upper tap limit"
    AtLowerLimit => "at lower tap limit"
    OperationLimitReached => "tap operation limit reached"
    Pending => "pending at horizon"
    LifeOperationBudgetExhausted => "tap life: operation budget exhausted"
    LifeWearBudgetExhausted => "tap life: wear budget exhausted"
  }
}

///|
/// 因机械寿命预算被拒绝的一次动作尝试（不产生 `TimedTapEvent`，档位与寿命
/// 状态均不改变）。`from_tap` 是当前档位，`to_tap` 是本来要尝试的下一档。
pub struct TimedLifeRejection {
  tick : Int32
  time_sec : Double
  controller_index : Int32
  controller_name : String
  from_tap : Int32
  to_tap : Int32
  reason : TapLifeExhausted
}

///|
pub fn TimedLifeRejection::tick(self : TimedLifeRejection) -> Int32 {
  self.tick
}

///|
pub fn TimedLifeRejection::time_sec(self : TimedLifeRejection) -> Double {
  self.time_sec
}

///|
pub fn TimedLifeRejection::controller_index(self : TimedLifeRejection) -> Int32 {
  self.controller_index
}

///|
pub fn TimedLifeRejection::controller_name(self : TimedLifeRejection) -> String {
  self.controller_name
}

///|
pub fn TimedLifeRejection::from_tap(self : TimedLifeRejection) -> Int32 {
  self.from_tap
}

///|
pub fn TimedLifeRejection::to_tap(self : TimedLifeRejection) -> Int32 {
  self.to_tap
}

///|
pub fn TimedLifeRejection::reason(
  self : TimedLifeRejection,
) -> TapLifeExhausted {
  self.reason
}

///|
/// 一次分接头动作事件。
pub struct TimedTapEvent {
  tick : Int32
  time_sec : Double
  controller_index : Int32
  controller_name : String
  from_tap : Int32
  to_tap : Int32
  direction : Int32
}

///|
pub fn TimedTapEvent::tick(self : TimedTapEvent) -> Int32 {
  self.tick
}

///|
pub fn TimedTapEvent::time_sec(self : TimedTapEvent) -> Double {
  self.time_sec
}

///|
pub fn TimedTapEvent::controller_index(self : TimedTapEvent) -> Int32 {
  self.controller_index
}

///|
pub fn TimedTapEvent::controller_name(self : TimedTapEvent) -> String {
  self.controller_name
}

///|
pub fn TimedTapEvent::from_tap(self : TimedTapEvent) -> Int32 {
  self.from_tap
}

///|
pub fn TimedTapEvent::to_tap(self : TimedTapEvent) -> Int32 {
  self.to_tap
}

///|
/// 动作方向：+1 升档，-1 降档。
pub fn TimedTapEvent::direction(self : TimedTapEvent) -> Int32 {
  self.direction
}

///|
/// 定时闭环结果：最终网络 / 潮流解 / 控制器终态 / 动作次数 / 事件序列。
///
/// 新增寿命字段（0.6.22，纯加性）：`life_enabled` / `life_states` /
/// `life_rejections`。旧入口不启用寿命约束时分别为 `false` / `[]` / `[]`；
/// 显式寿命入口返回更新后的逐控制器纯值状态与拒绝记录，供调用方保存并
/// 跨多次仿真继续使用。
pub struct TimedRegControlRun {
  network : DistNet
  result : SweepOk
  specs : Array[RegControlSpec]
  in_band : Array[Bool]
  stop : Array[TimedControlStop]
  v_comp : Array[Double]
  operations : Array[Int32]
  events : Array[TimedTapEvent]
  sweeps : Int32
  elapsed_ticks : Int32
  elapsed_sec : Double
  finished : Bool
  life_enabled : Bool
  life_states : Array[TapLifeState]
  life_rejections : Array[TimedLifeRejection]
}

///|
pub fn TimedRegControlRun::solved_network(self : TimedRegControlRun) -> DistNet {
  self.network
}

///|
pub fn TimedRegControlRun::result(self : TimedRegControlRun) -> SweepOk {
  self.result
}

///|
pub fn TimedRegControlRun::specs(
  self : TimedRegControlRun,
) -> Array[RegControlSpec] {
  self.specs
}

///|
/// 逐控制器最终档位（顺序与输入 specs 一致）。
pub fn TimedRegControlRun::taps(self : TimedRegControlRun) -> Array[Int32] {
  let out : Array[Int32] = []
  for s in self.specs {
    out.push(s.tap())
  }
  out
}

///|
pub fn TimedRegControlRun::in_band(self : TimedRegControlRun) -> Array[Bool] {
  self.in_band
}

///|
/// 逐控制器终止状态：InBand / AtUpperLimit / AtLowerLimit /
/// OperationLimitReached / Pending（到 horizon 仍未动作完）/
/// LifeOperationBudgetExhausted / LifeWearBudgetExhausted（仅显式寿命入口）。
pub fn TimedRegControlRun::stop_status(
  self : TimedRegControlRun,
) -> Array[TimedControlStop] {
  self.stop
}

///|
/// 本次运行是否启用了显式机械寿命约束入口（旧入口为 `false`）。
pub fn TimedRegControlRun::life_enabled(self : TimedRegControlRun) -> Bool {
  self.life_enabled
}

///|
/// 运行结束后的逐控制器机械寿命状态（顺序与输入 specs / life_states 一致）；
/// 旧入口未启用寿命时为空数组。调用方可保存并跨多次仿真继续传入。
pub fn TimedRegControlRun::life_states(
  self : TimedRegControlRun,
) -> Array[TapLifeState] {
  self.life_states
}

///|
/// 本次运行中因机械寿命预算被拒绝的动作尝试记录（每个控制器最多 1 条，
/// 首次拒绝后该控制器即终止，档位与寿命状态不变）。
pub fn TimedRegControlRun::life_rejections(
  self : TimedRegControlRun,
) -> Array[TimedLifeRejection] {
  self.life_rejections
}

///|
pub fn TimedRegControlRun::v_comp(self : TimedRegControlRun) -> Array[Double] {
  self.v_comp
}

///|
/// 逐控制器累计分接头动作次数（每次档位变化 +1，含升 / 降档）。
pub fn TimedRegControlRun::operations(
  self : TimedRegControlRun,
) -> Array[Int32] {
  self.operations
}

///|
pub fn TimedRegControlRun::events(
  self : TimedRegControlRun,
) -> Array[TimedTapEvent] {
  self.events
}

///|
/// 潮流求解次数（初始解 + 每次有动作后的重解）。
pub fn TimedRegControlRun::sweep_count(self : TimedRegControlRun) -> Int32 {
  self.sweeps
}

///|
/// 最后一次评估所在的采样拍（`0` 为初始时刻）。
pub fn TimedRegControlRun::elapsed_ticks(self : TimedRegControlRun) -> Int32 {
  self.elapsed_ticks
}

///|
pub fn TimedRegControlRun::elapsed_seconds(self : TimedRegControlRun) -> Double {
  self.elapsed_sec
}

///|
/// 是否在 horizon 内进入终止状态（InBand / 上下限 / OperationLimitReached /
/// 显式寿命入口的 LifeOperationBudgetExhausted / LifeWearBudgetExhausted）。
pub fn TimedRegControlRun::finished(self : TimedRegControlRun) -> Bool {
  self.finished
}

///|
/// 是否到 horizon 时仍未全部终止（存在 Pending 控制器）。
pub fn TimedRegControlRun::horizon_reached(self : TimedRegControlRun) -> Bool {
  !self.finished
}

///|
fn timed_life_reason_stop(reason : TapLifeExhausted) -> TimedControlStop {
  match reason {
    OperationBudgetExhausted => TimedControlStop::LifeOperationBudgetExhausted
    WearBudgetExhausted => TimedControlStop::LifeWearBudgetExhausted
  }
}

///|
fn timing_ceil_ticks(seconds : Double, dt : Double) -> Int32 {
  if seconds <= 0.0 {
    return 0
  }
  let raw = seconds / dt
  let eps = 1.0e-12
  let mut n = (raw - eps).to_int()
  if n.to_double() < raw - eps {
    n += 1
  }
  n
}

///|
/// 定时控制闭环（秒级 Delay / TapDelay 离散事件 + 分接头动作次数上限）。
///
/// - `dt_sec`：采样步长 Δt（秒，正有限数）；
/// - `horizon_sec`：仿真时长（秒，非负有限数）；事件落在离散拍
///   `tick · Δt` 上，最后一个采样拍只评估不动作；
/// - `max_tap_operations`：每个控制器允许的分接头变化次数上限（非负）；
///   达到上限后不再动作，状态为 `OperationLimitReached`；
/// - `specs` 上 `delay_sec` / `tap_delay_sec` 为 OpenDSS 的 `Delay` /
///   `TapDelay`（秒）。
///
/// 事件发生在 `t` 后，立即按新档位重解一次潮流；事件顺序按采样拍升序，
/// 同一拍内按控制器输入顺序排列。与 OpenDSS `SolveSnap` 一致：同一采样拍内
/// 动作后会重解并**重新采样所有控制器**；因其他控制器动作而刚出带的控制器
/// 从本拍起算 Delay（不会推迟到下一拍）。OpenDSS `RegControl.Sample` /
/// `DoPendingAction` 的 TIMEDRIVEN 队列语义也按源码实现：回带时清 Pending 并取消
/// 已挂 Delay 句柄，但动作后按 TapDelay 推入的后续队列项不保存句柄、回带时不会被
/// 删除（若在 TapDelay 到期前再次越界，该后续项会动作；到期时若已回带则无动作）。
///
/// 本入口使用恒定负荷快照（倍率 1.0），行为与 0.6.19 完全一致；需要时变
/// 负荷时改用 `run_regcontrol_timed_with_profile`。
pub fn run_regcontrol_timed(
  net : DistNet,
  topo : Topology,
  specs : Array[RegControlSpec],
  zone : ZoneBase,
  tol : Double,
  max_iter : Int32,
  dt_sec : Double,
  horizon_sec : Double,
  max_tap_operations : Int32,
) -> Result[TimedRegControlRun, RegControlErr] {
  run_regcontrol_timed_impl(
    net,
    topo,
    specs,
    zone,
    tol,
    max_iter,
    dt_sec,
    horizon_sec,
    max_tap_operations,
    None,
    None,
  )
}

///|
/// 带显式机械寿命约束的定时控制闭环（恒定负荷快照）。
///
/// 与 `run_regcontrol_timed` 相同的参数与定时语义，额外为每个控制器传入
/// 跨多次仿真保存的机械寿命状态 `life_states`（长度必须与 `specs` 相同，
/// 顺序一致，否则返回 `Err(Control(...))` 并说明原因）。每次真正要改变档位
/// （`after != before`）时先调用 `TapLifeState::apply_operation`：
///
/// - 成功：消耗一次动作 / 磨损，更新该控制器的寿命状态，然后照常改档并
///   产生 `TimedTapEvent`；
/// - 被拒绝（`OperationBudgetExhausted` 或 `WearBudgetExhausted`）：不改档、
///   不产生 `TimedTapEvent`、`operations` 不增加、寿命状态保持不变；记录一条
///   `TimedLifeRejection`（`tick` / `time_sec` / 控制器 / 原档位 / 试图到达
///   的档位 / 原因），该控制器立即终止，`stop_status` 为
///   `LifeOperationBudgetExhausted` / `LifeWearBudgetExhausted`（**不会**复用
///   `OperationLimitReached`），后续采样拍不再尝试该控制器；
/// - 各控制器寿命状态相互独立；零预算从第一次到期动作即被拒绝（不产生事件）。
///
/// 返回的 `life_states()` 是本次消耗后的逐控制器状态，调用方可保存并传入下一次
/// 仿真继续累计；`life_enabled()` 为 `true`，`life_rejections()` 按发生顺序
/// 记录拒绝（每个控制器最多 1 条）。`finished()` 语义与 `run_regcontrol_timed`
/// 相同（horizon 内所有控制器进入终止状态，含寿命终止）。这是本项目公开定义的
/// 工程近似模型，不是 OpenDSS / IEC 标准语义。
pub fn run_regcontrol_timed_with_life(
  net : DistNet,
  topo : Topology,
  specs : Array[RegControlSpec],
  zone : ZoneBase,
  tol : Double,
  max_iter : Int32,
  dt_sec : Double,
  horizon_sec : Double,
  max_tap_operations : Int32,
  life_states : Array[TapLifeState],
) -> Result[TimedRegControlRun, RegControlErr] {
  run_regcontrol_timed_impl(
    net,
    topo,
    specs,
    zone,
    tol,
    max_iter,
    dt_sec,
    horizon_sec,
    max_tap_operations,
    None,
    Some(life_states),
  )
}

///|
/// 带显式时变负荷剖面的定时控制闭环。
///
/// 与 `run_regcontrol_timed` 相同的参数、同拍控制迭代 / 重采样与 Delay 起算
/// 语义；额外在每个采样拍 `tick` 先按剖面求 `factor = profile.multiplier_at(tick · Δt)`，
/// 用 `factor` 缩放全部母线的星形负荷 `s` 与三角支路负荷 `s_delta`（`LoadZip`
/// 系数、并联导纳、线路、变压器、开关、根电压与源阻抗不变），重解潮流后再
/// 评估控制器；同一拍内动作后仍以本拍负荷重解并重新采样。
///
/// 带剖面运行时不会因某一拍全部入带而提前结束，而是走完整个 `horizon_sec`
/// （负荷在后续拍可能再次把控制器推出带）；`finished` 表示最后一个采样拍
/// 全部控制器处于终止状态（入带 / 限位 / 动作次数上限），`elapsed_ticks`
/// 为最后的采样拍号，`network` / `result` 为最后一拍的负荷与最终档位下的解。
/// 最后一个采样拍仍按既有语义只评估不动作。
pub fn run_regcontrol_timed_with_profile(
  net : DistNet,
  topo : Topology,
  specs : Array[RegControlSpec],
  zone : ZoneBase,
  tol : Double,
  max_iter : Int32,
  dt_sec : Double,
  horizon_sec : Double,
  max_tap_operations : Int32,
  profile : TimedLoadProfile,
) -> Result[TimedRegControlRun, RegControlErr] {
  run_regcontrol_timed_impl(
    net,
    topo,
    specs,
    zone,
    tol,
    max_iter,
    dt_sec,
    horizon_sec,
    max_tap_operations,
    Some(profile),
    None,
  )
}

///|
/// 带显式时变负荷剖面与显式机械寿命约束的定时控制闭环。
///
/// 参数与语义为 `run_regcontrol_timed_with_life` 与
/// `run_regcontrol_timed_with_profile` 的组合：每个采样拍先按剖面倍率缩放
/// 星形负荷 `s` 与三角支路负荷 `s_delta`（`LoadZip` 系数、并联导纳、线路、
/// 变压器、开关、根电压与源阻抗不变），重解潮流后再评估控制器；到期动作时
/// 先经 `TapLifeState::apply_operation` 申请寿命预算，拒绝则不改档、不产生
/// 事件、寿命状态不变并令该控制器终止（`LifeOperationBudgetExhausted` /
/// `LifeWearBudgetExhausted`），记录 `TimedLifeRejection`。带剖面运行仍走完
/// 整个 `horizon_sec`，`finished()` 表示最后一个采样拍全部控制器处于终止状态
/// （含寿命终止）；`life_states()` 返回本次消耗后的状态供跨调用保存复用。
pub fn run_regcontrol_timed_with_profile_and_life(
  net : DistNet,
  topo : Topology,
  specs : Array[RegControlSpec],
  zone : ZoneBase,
  tol : Double,
  max_iter : Int32,
  dt_sec : Double,
  horizon_sec : Double,
  max_tap_operations : Int32,
  life_states : Array[TapLifeState],
  profile : TimedLoadProfile,
) -> Result[TimedRegControlRun, RegControlErr] {
  run_regcontrol_timed_impl(
    net,
    topo,
    specs,
    zone,
    tol,
    max_iter,
    dt_sec,
    horizon_sec,
    max_tap_operations,
    Some(profile),
    Some(life_states),
  )
}

///|
fn run_regcontrol_timed_impl(
  net : DistNet,
  topo : Topology,
  specs : Array[RegControlSpec],
  zone : ZoneBase,
  tol : Double,
  max_iter : Int32,
  dt_sec : Double,
  horizon_sec : Double,
  max_tap_operations : Int32,
  profile : TimedLoadProfile?,
  life_states : Array[TapLifeState]?,
) -> Result[TimedRegControlRun, RegControlErr] {
  if dt_sec != dt_sec || dt_sec <= 0.0 || dt_sec > 1.0e308 {
    return Err(Control("dt_sec must be a positive finite number"))
  }
  if horizon_sec != horizon_sec || horizon_sec < 0.0 || horizon_sec > 1.0e308 {
    return Err(Control("horizon_sec must be a non-negative finite number"))
  }
  if max_tap_operations < 0 {
    return Err(Control("max_tap_operations must be non-negative"))
  }
  let raw_ticks = horizon_sec / dt_sec
  if raw_ticks != raw_ticks || raw_ticks > 1000000.0 {
    return Err(Control("horizon_sec / dt_sec is too large (max 1000000 ticks)"))
  }
  let max_ticks = (raw_ticks + 1.0e-9).to_int()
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
    let delay = s.delay_sec()
    let tap_delay = s.tap_delay_sec()
    if delay != delay || delay < 0.0 || delay > 1.0e308 {
      return Err(
        Control(
          "regcontrol " + s.name() + ": delay_sec must be non-negative finite",
        ),
      )
    }
    if tap_delay != tap_delay || tap_delay < 0.0 || tap_delay > 1.0e308 {
      return Err(
        Control(
          "regcontrol " +
          s.name() +
          ": tap_delay_sec must be non-negative finite",
        ),
      )
    }
    if delay / dt_sec > 1000000.0 || tap_delay / dt_sec > 1000000.0 {
      return Err(
        Control(
          "regcontrol " + s.name() + ": delay or tap delay exceeds tick limit",
        ),
      )
    }
  }
  let life_enabled = match life_states {
    Some(_) => true
    None => false
  }
  let life_cur : Array[TapLifeState] = []
  match life_states {
    Some(ls) => {
      if ls.length() != specs.length() {
        return Err(
          Control(
            "life_states: length must match specs length (got " +
            ls.length().to_string() +
            ", expected " +
            specs.length().to_string() +
            ")",
          ),
        )
      }
      for st in ls {
        life_cur.push(st)
      }
    }
    None => ()
  }
  let active : Array[RegControlSpec] = []
  for s in specs {
    active.push(s)
  }
  let n = active.length()
  let in_band : Array[Bool] = []
  let stop : Array[TimedControlStop] = []
  let v_comp : Array[Double] = []
  let operations : Array[Int32] = []
  let limit_hit : Array[Bool] = []
  let pending_dir : Array[Int32] = []
  let dirs : Array[Int32] = []
  let delay_ticks : Array[Int32] = []
  let tap_delay_ticks : Array[Int32] = []
  // OpenDSS RegControl/ControlQueue TIMEDRIVEN state:
  // - `armed` corresponds to RegControl.Armed (a delay action is armed);
  // - `handle_live` / `handle_due` track the action registered with the queue
  //   handle (`ControlActionHandle`), cancelable by an in-band sample;
  // - `orphan_dues` tracks TapDelay follow-up actions pushed by
  //   `DoPendingAction`: OpenDSS does not save their handle, so an in-band
  //   reset cannot delete them (they expire when they fire with pending=0).
  let armed : Array[Bool] = []
  let handle_live : Array[Bool] = []
  let handle_due : Array[Int32] = []
  let orphan_dues : Array[Array[Int32]] = []
  let life_reps : Array[TimedLifeRejection] = []
  let life_terminated : Array[Bool] = []
  let life_stop_status : Array[TimedControlStop] = []
  for p in 0..<n {
    in_band.push(false)
    stop.push(TimedControlStop::Pending)
    v_comp.push(0.0)
    operations.push(0)
    limit_hit.push(false)
    pending_dir.push(0)
    dirs.push(0)
    delay_ticks.push(timing_ceil_ticks(active[p].delay_sec(), dt_sec))
    tap_delay_ticks.push(timing_ceil_ticks(active[p].tap_delay_sec(), dt_sec))
    armed.push(false)
    handle_live.push(false)
    handle_due.push(0)
    orphan_dues.push([])
    life_terminated.push(false)
    life_stop_status.push(TimedControlStop::Pending)
  }
  let has_profile = match profile {
    Some(_) => true
    None => false
  }
  let initial_factor = match profile {
    Some(p) => p.multiplier_at(0.0)
    None => 1.0
  }
  let mut current_base = if has_profile {
    timed_scale_loads(net, initial_factor)
  } else {
    net
  }
  let events : Array[TimedTapEvent] = []
  let mut current_net = regcontrol_apply_taps(current_base, active)
  let mut current_solved = match sweep(current_net, topo, tol, max_iter) {
    Ok(x) => x
    Err(e) => return Err(RegControlErr::Sweep(e))
  }
  let mut sweeps = 1
  let mut tick = 0
  let mut elapsed_ticks = 0
  let mut elapsed_sec = 0.0
  let mut finished = false
  let mut outer_stop = false
  while tick <= max_ticks && !outer_stop {
    elapsed_ticks = tick
    elapsed_sec = tick.to_double() * dt_sec
    if tick > 0 {
      match profile {
        Some(p) => {
          let factor = p.multiplier_at(elapsed_sec)
          current_base = timed_scale_loads(net, factor)
          current_net = regcontrol_apply_taps(current_base, active)
          current_solved = match sweep(current_net, topo, tol, max_iter) {
            Ok(x) => x
            Err(e) => return Err(RegControlErr::Sweep(e))
          }
          sweeps += 1
        }
        None => ()
      }
    }
    // OpenDSS `SolveSnap` repeats control iterations at the *same* time step:
    // after a tap action it re-solves and re-samples all controls at the same
    // time. A controller that becomes out-of-band because of another
    // controller's action therefore starts its Delay at this tick, not the
    // next one. Repeat evaluation + due actions at this tick until no action
    // changes the network, then advance the clock.
    let mut same_tick_iters = 0
    let mut tick_done = false
    while !tick_done {
      let mut all_terminal = true
      for p in 0..<n {
        let (status, mag) = match
          regcontrol_evaluate(current_net, current_solved, active[p], zone) {
          Ok(x) => x
          Err(e) => return Err(e)
        }
        v_comp[p] = mag
        let inb = status is InBand
        in_band[p] = inb
        if limit_hit[p] {
          stop[p] = TimedControlStop::OperationLimitReached
          dirs[p] = 0
        } else if life_terminated[p] {
          stop[p] = life_stop_status[p]
          dirs[p] = 0
          pending_dir[p] = 0
          armed[p] = false
          handle_live[p] = false
          orphan_dues[p] = []
        } else {
          let dir = if status is RaiseTap {
            1
          } else if status is LowerTap {
            -1
          } else {
            0
          }
          dirs[p] = dir
          if dir == 0 {
            pending_dir[p] = 0
            // OpenDSS RegControl.Sample in-band branch: PendingTapChange := 0
            // and, when Armed, Delete(ControlActionHandle) + Armed := FALSE.
            if armed[p] {
              handle_live[p] = false
              armed[p] = false
            }
            if status is AtUpperLimit {
              stop[p] = TimedControlStop::AtUpperLimit
            } else if status is AtLowerLimit {
              stop[p] = TimedControlStop::AtLowerLimit
            } else {
              stop[p] = TimedControlStop::InBand
            }
          } else {
            pending_dir[p] = dir
            if !armed[p] {
              handle_due[p] = tick + delay_ticks[p]
              handle_live[p] = true
              armed[p] = true
            }
            if operations[p] >= max_tap_operations {
              limit_hit[p] = true
              stop[p] = TimedControlStop::OperationLimitReached
              dirs[p] = 0
              pending_dir[p] = 0
              armed[p] = false
              handle_live[p] = false
              orphan_dues[p] = []
            } else {
              stop[p] = TimedControlStop::Pending
            }
          }
        }
        if !(inb ||
          status is AtUpperLimit ||
          status is AtLowerLimit ||
          limit_hit[p] ||
          life_terminated[p]) {
          all_terminal = false
        }
      }
      if has_profile {
        finished = all_terminal
      }
      if all_terminal && !has_profile {
        finished = true
        outer_stop = true
        break
      }
      if tick == max_ticks {
        tick_done = true
        break
      }
      // Even when every controller is now in band, OpenDSS still runs
      // Sample_DoControlActions: expired TapDelay follow-up entries are popped
      // with PendingTapChange = 0 (no tap change, Armed reset).
      let mut changed = false
      let mut rejected_now = false
      for p in 0..<n {
        if limit_hit[p] {
          handle_live[p] = false
          orphan_dues[p] = []
        } else if life_terminated[p] {
          handle_live[p] = false
          orphan_dues[p] = []
        } else {
          // Pick the earliest queued action whose due tick <= now (if any).
          let mut best_orphan_idx = -1
          let mut best_orphan_due = 0
          for i, d in orphan_dues[p] {
            if d <= tick && (best_orphan_idx < 0 || d < best_orphan_due) {
              best_orphan_idx = i
              best_orphan_due = d
            }
          }
          let mut due = false
          let mut from_handle = false
          if handle_live[p] && handle_due[p] <= tick {
            if best_orphan_idx < 0 || handle_due[p] <= best_orphan_due {
              due = true
              from_handle = true
            } else {
              due = true
            }
          } else if best_orphan_idx >= 0 {
            due = true
          }
          if due {
            if from_handle {
              handle_live[p] = false
            } else {
              let next_orphans : Array[Int32] = []
              for i, d in orphan_dues[p] {
                if i != best_orphan_idx {
                  next_orphans.push(d)
                }
              }
              orphan_dues[p] = next_orphans
            }
            let dir_now = pending_dir[p]
            if dir_now == 0 {
              // DoPendingAction with PendingTapChange = 0: Armed := FALSE,
              // no tap change.
              armed[p] = false
            } else {
              let before = active[p].tap()
              let comp = active[p].compensator()
              let next_comp = if dir_now > 0 {
                comp.raise_tap()
              } else {
                comp.lower_tap()
              }
              let candidate = active[p].with_compensator(next_comp)
              let after = candidate.tap()
              if after != before {
                // Life budget is requested only for a real tap change
                // (after != before). A rejection leaves tap, operations and
                // life state untouched, records one rejection, and terminates
                // this controller for the rest of the run.
                let mut allowed = true
                if life_enabled {
                  match life_cur[p].apply_operation() {
                    Ok(next) => life_cur[p] = next
                    Err(reason) => {
                      allowed = false
                      rejected_now = true
                      life_terminated[p] = true
                      let stop_st = timed_life_reason_stop(reason)
                      life_stop_status[p] = stop_st
                      stop[p] = stop_st
                      dirs[p] = 0
                      pending_dir[p] = 0
                      armed[p] = false
                      handle_live[p] = false
                      orphan_dues[p] = []
                      life_reps.push({
                        tick,
                        time_sec: tick.to_double() * dt_sec,
                        controller_index: p,
                        controller_name: active[p].name(),
                        from_tap: before,
                        to_tap: after,
                        reason,
                      })
                    }
                  }
                }
                if allowed {
                  active[p] = candidate
                  operations[p] += 1
                  events.push({
                    tick,
                    time_sec: tick.to_double() * dt_sec,
                    controller_index: p,
                    controller_name: active[p].name(),
                    from_tap: before,
                    to_tap: after,
                    direction: dir_now,
                  })
                  changed = true
                  // DoPendingAction TIMEDRIVEN: PendingTapChange <> 0 pushes a
                  // TapDelay follow-up action (without saving its queue handle).
                  if pending_dir[p] != 0 {
                    orphan_dues[p].push(tick + tap_delay_ticks[p])
                  } else {
                    armed[p] = false
                  }
                }
              } else if pending_dir[p] != 0 {
                orphan_dues[p].push(tick + tap_delay_ticks[p])
              } else {
                armed[p] = false
              }
            }
          }
        }
      }
      if changed {
        same_tick_iters += 1
        if same_tick_iters > 10000 {
          return Err(
            Control("timed control exceeded same-tick control iteration budget"),
          )
        }
        current_net = regcontrol_apply_taps(current_base, active)
        current_solved = match sweep(current_net, topo, tol, max_iter) {
          Ok(x) => x
          Err(e) => return Err(RegControlErr::Sweep(e))
        }
        sweeps += 1
        // Re-sample at the same tick; loop again.
      } else if rejected_now {
        // A rejected life action did not change the network, but re-sample the
        // same tick so the terminated controller's stop status is committed
        // and `all_terminal` is observed at the rejection tick.
        ()
      } else {
        tick_done = true
      }
    }
    if outer_stop {
      break
    }
    tick += 1
  }
  let life_out : Array[TapLifeState] = if life_enabled { life_cur } else { [] }
  Ok({
    network: current_net,
    result: current_solved,
    specs: active,
    in_band,
    stop,
    v_comp,
    operations,
    events,
    sweeps,
    elapsed_ticks,
    elapsed_sec,
    finished,
    life_enabled,
    life_states: life_out,
    life_rejections: life_reps,
  })
}
