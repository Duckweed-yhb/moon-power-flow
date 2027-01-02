///|
/// IEEE 34 Mod 2 秒级定时闭环 + 显式分接头机械寿命约束示例
/// （`run_regcontrol_timed_with_life`）。
///
/// 寿命预算（本项目公开定义的工程近似模型，非 OpenDSS / IEC 语义）：
/// - creg1a：4 次动作 / 磨损预算 2.0 / 每次 1.0 → 2 次动作后磨损用完，
///   第 3 次到期动作被拒（LifeWearBudgetExhausted）；
/// - creg1b：2 次动作 / 磨损预算 100.0 / 每次 1.0 → 2 次动作后次数用完，
///   第 3 次到期动作被拒（LifeOperationBudgetExhausted）；
/// - creg1c / creg2a / creg2b / creg2c：100 次 / 1000.0，预算充足，正常调压。
///
/// 第二次运行把第一次返回的档位 specs 与寿命状态 `life_states()` 传入，
/// 演示跨调用保存：已耗尽控制器在首次到期动作再次被拒且状态不变。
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
  let specs = @dist.ieee34_regcontrol_specs()
  let names = ["creg1a", "creg1b", "creg1c", "creg2a", "creg2b", "creg2c"]
  let life = [
    @dist.TapLifeState::initial(@dist.TapLifeModel::new(4, 2.0, 1.0).unwrap()),
    @dist.TapLifeState::initial(@dist.TapLifeModel::new(2, 100.0, 1.0).unwrap()),
    @dist.TapLifeState::initial(
      @dist.TapLifeModel::new(100, 1000.0, 1.0).unwrap(),
    ),
    @dist.TapLifeState::initial(
      @dist.TapLifeModel::new(100, 1000.0, 1.0).unwrap(),
    ),
    @dist.TapLifeState::initial(
      @dist.TapLifeModel::new(100, 1000.0, 1.0).unwrap(),
    ),
    @dist.TapLifeState::initial(
      @dist.TapLifeModel::new(100, 1000.0, 1.0).unwrap(),
    ),
  ]
  let run = match
    @dist.run_regcontrol_timed_with_life(
      net, topo, specs, zone, 1.0e-10, 300, 1.0, 120.0, 100, life,
    ) {
    Ok(r) => r
    Err(e) => fail(e.describe())
  }
  let taps = run.taps()
  let ops = run.operations()
  let stops = run.stop_status()
  let states = run.life_states()
  for i, name in names {
    println(
      "tap " +
      name +
      " " +
      taps[i].to_string() +
      " ops=" +
      ops[i].to_string() +
      " stop=" +
      stops[i].describe() +
      " life_ops=" +
      states[i].operations().to_string() +
      " life_wear=" +
      states[i].wear().to_string() +
      " exhausted=" +
      states[i].exhausted().to_string(),
    )
  }
  println(
    "meta life_enabled=" +
    run.life_enabled().to_string() +
    " finished=" +
    run.finished().to_string() +
    " elapsed_ticks=" +
    run.elapsed_ticks().to_string() +
    " elapsed_seconds=" +
    run.elapsed_seconds().to_string() +
    " sweeps=" +
    run.sweep_count().to_string() +
    " events=" +
    run.events().length().to_string() +
    " rejections=" +
    run.life_rejections().length().to_string(),
  )
  for rej in run.life_rejections() {
    println(
      "reject t=" +
      rej.time_sec().to_string() +
      " controller=" +
      rej.controller_name() +
      " from=" +
      rej.from_tap().to_string() +
      " to=" +
      rej.to_tap().to_string() +
      " reason=" +
      rej.reason().describe(),
    )
  }
  for ev in run.events() {
    println(
      "event t=" +
      ev.time_sec().to_string() +
      " controller=" +
      ev.controller_name() +
      " from=" +
      ev.from_tap().to_string() +
      " to=" +
      ev.to_tap().to_string(),
    )
  }
  // 第二次运行：保存第一次返回的档位与寿命状态并继续传入（跨调用累计）。
  let run2 = match
    @dist.run_regcontrol_timed_with_life(
      net,
      topo,
      run.specs(),
      zone,
      1.0e-10,
      300,
      1.0,
      25.0,
      100,
      run.life_states(),
    ) {
    Ok(r) => r
    Err(e) => fail(e.describe())
  }
  let states2 = run2.life_states()
  println(
    "second_run events=" +
    run2.events().length().to_string() +
    " rejections=" +
    run2.life_rejections().length().to_string() +
    " finished=" +
    run2.finished().to_string() +
    " elapsed_ticks=" +
    run2.elapsed_ticks().to_string(),
  )
  for rej in run2.life_rejections() {
    println(
      "second_reject t=" +
      rej.time_sec().to_string() +
      " controller=" +
      rej.controller_name() +
      " from=" +
      rej.from_tap().to_string() +
      " to=" +
      rej.to_tap().to_string() +
      " reason=" +
      rej.reason().describe(),
    )
  }
  for i, name in names {
    println(
      "second_state " +
      name +
      " ops=" +
      states2[i].operations().to_string() +
      " wear=" +
      states2[i].wear().to_string() +
      " unchanged=" +
      (states2[i].operations() == states[i].operations() &&
      states2[i].wear() == states[i].wear()).to_string(),
    )
  }
}
