///|
/// M2 分接头机械寿命模型演示：先跑 IEEE 34 常量负荷定时闭环（`max_tap_operations=100`
/// 是单次仿真动作次数上限），再把 `creg1a` 的每个动作事件依次送入
/// `TapLifeModel` / `TapLifeState`（跨调用累计的寿命预算）。输出可复算的计数与
/// 剩余寿命读数，展示它独立于 `max_tap_operations`，且不是 OpenDSS / IEC 标准语义。
fn main raise {
  let net = @dist.case_ieee34()
  let topo = match @dist.build_topology(net) {
    Ok(t) => t
    Err(e) => fail(e.describe())
  }
  let zone = match @dist.ZoneBase::new(24.9, 5000.0) {
    Ok(z) => z
    Err(e) => fail(e)
  }
  let run = match
    @dist.run_regcontrol_timed(
      net,
      topo,
      @dist.ieee34_regcontrol_specs(),
      zone,
      1.0e-10,
      300,
      1.0,
      120.0,
      100,
    ) {
    Ok(r) => r
    Err(e) => fail(e.describe())
  }
  let mut creg1a_events = 0
  for ev in run.events() {
    if ev.controller_name() == "creg1a" {
      creg1a_events += 1
    }
  }
  println(
    "timed_run max_tap_operations=100 events_total=" +
    run.events().length().to_string() +
    " creg1a_events=" +
    creg1a_events.to_string(),
  )
  // 模型 A：磨损预算先耗尽（life_operations=20, wear_budget=7.0, 每次 1.0）。
  let model_a = match @dist.TapLifeModel::new(20, 7.0, 1.0) {
    Ok(m) => m
    Err(e) => fail(e)
  }
  let mut state_a = @dist.TapLifeState::initial(model_a)
  let mut applied_a = 0
  let mut rejected_a = 0
  for ev in run.events() {
    if ev.controller_name() == "creg1a" {
      match state_a.apply_operation() {
        Ok(next) => {
          state_a = next
          applied_a += 1
        }
        Err(_) => rejected_a += 1
      }
    }
  }
  println(
    "life_a applied=" +
    applied_a.to_string() +
    " rejected=" +
    rejected_a.to_string() +
    " operations=" +
    state_a.operations().to_string() +
    " wear=" +
    state_a.wear().to_string() +
    " remaining_ops=" +
    state_a.remaining_operations().to_string() +
    " remaining_wear=" +
    state_a.remaining_wear().to_string() +
    " remaining_fraction=" +
    state_a.remaining_life_fraction().to_string() +
    " exhausted=" +
    state_a.exhausted().to_string(),
  )
  // 模型 B：动作次数预算先耗尽（life_operations=10, wear_budget=100.0, 每次 0.5）。
  let model_b = match @dist.TapLifeModel::new(10, 100.0, 0.5) {
    Ok(m) => m
    Err(e) => fail(e)
  }
  let mut state_b = @dist.TapLifeState::initial(model_b)
  let mut applied_b = 0
  let mut rejected_b = 0
  for ev in run.events() {
    if ev.controller_name() == "creg1a" {
      match state_b.apply_operation() {
        Ok(next) => {
          state_b = next
          applied_b += 1
        }
        Err(_) => rejected_b += 1
      }
    }
  }
  println(
    "life_b applied=" +
    applied_b.to_string() +
    " rejected=" +
    rejected_b.to_string() +
    " operations=" +
    state_b.operations().to_string() +
    " wear=" +
    state_b.wear().to_string() +
    " remaining_ops=" +
    state_b.remaining_operations().to_string() +
    " remaining_wear=" +
    state_b.remaining_wear().to_string() +
    " remaining_fraction=" +
    state_b.remaining_life_fraction().to_string() +
    " exhausted=" +
    state_b.exhausted().to_string(),
  )
}
