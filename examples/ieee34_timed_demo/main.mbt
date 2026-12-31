///|
/// IEEE 34 Mod 2 秒级定时控制示例（`run_regcontrol_timed`），输出可被
/// `scripts/check_ieee34_timing_opendss.py` 解析的确定性事件序列。
///
/// 参数与 OpenDSS 时间轴对照同口径：`dt_sec=1`、`horizon_sec=120`、
/// `max_tap_operations=100`、`tol=1e-10`、`max_iter=300`；
/// 控制器参数取自 `ieee34_regcontrol_specs()`（Delay 15/30 s、TapDelay 2 s）。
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
  let run = match
    @dist.run_regcontrol_timed(
      net, topo, specs, zone, 1.0e-10, 300, 1.0, 120.0, 100,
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
