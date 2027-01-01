///|
/// IEEE 34 Mod 2 秒级定时控制 + 时变负荷剖面示例（`run_regcontrol_timed_with_profile`）。
///
/// 剖面：线性插值，`t=0 s` 倍率 1.0，`t=60 s` 倍率 0.85，之后保持 0.85 到
/// `t=120 s`。输出格式与 `examples/ieee34_timed_demo` 相同，供
/// `scripts/check_ieee34_timing_profile_opendss.py` 解析并与 OpenDSS 对照。
/// 参数：`dt_sec=1`、`horizon_sec=120`、`max_tap_operations=100`、
/// `tol=1e-10`、`max_iter=300`、`ieee34_regcontrol_specs()`。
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
  let points = [
    @dist.TimedLoadPoint::new(0.0, 1.0).unwrap(),
    @dist.TimedLoadPoint::new(60.0, 0.85).unwrap(),
    @dist.TimedLoadPoint::new(120.0, 0.85).unwrap(),
  ]
  let profile = match
    @dist.TimedLoadProfile::new(@dist.TimedLoadInterp::Linear, points) {
    Ok(p) => p
    Err(e) => fail(e)
  }
  let specs = @dist.ieee34_regcontrol_specs()
  let run = match
    @dist.run_regcontrol_timed_with_profile(
      net, topo, specs, zone, 1.0e-10, 300, 1.0, 120.0, 100, profile,
    ) {
    Ok(r) => r
    Err(e) => fail(e.describe())
  }
  let taps = run.taps()
  let ops = run.operations()
  for i, name in ["creg1a", "creg1b", "creg1c", "creg2a", "creg2b", "creg2c"] {
    println(
      "tap " + name + " " + taps[i].to_string() + " ops=" + ops[i].to_string(),
    )
  }
  println(
    "meta finished=" +
    run.finished().to_string() +
    " elapsed_ticks=" +
    run.elapsed_ticks().to_string() +
    " elapsed_seconds=" +
    run.elapsed_seconds().to_string() +
    " sweeps=" +
    run.sweep_count().to_string() +
    " events=" +
    run.events().length().to_string(),
  )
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
}
