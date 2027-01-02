///|
/// 诊断记录（非通过性门禁）：IEEE 34 Mod 2 分段常数「升台阶」探索性剖面
/// （默认 `t=0 s` 倍率 1.0，`t=30 s` 阶跃到 1.06，`t=75 s` 阶跃到 0.94，
/// 保持到 120 s）的库内完整事件序列与选定采样拍评估快照。
///
/// 可通过命令行参数覆盖两个阶跃点：`<t1> <m1> <t2> <m2>`（缺省为探索性
/// 剖面 A）。该剖面只用于诊断复现；不作为验收门限，也不改变已通过的两步
/// 降负荷验收曲线 `examples/ieee34_timed_step_demo`。
fn parse_double(s : String, fallback : Double) -> Double {
  let v : Double = @string.from_str(s) catch { _ => return fallback }
  v
}

///|
fn probe_points(args : Array[String]) -> Array[(Double, Double)] {
  if args.length() >= 5 {
    return [
      (0.0, 1.0),
      (parse_double(args[1], 30.0), parse_double(args[2], 1.06)),
      (parse_double(args[3], 75.0), parse_double(args[4], 0.94)),
    ]
  }
  [(0.0, 1.0), (30.0, 1.06), (75.0, 0.94)]
}

///|
fn probe_profile(args : Array[String]) -> @dist.TimedLoadProfile raise {
  let points : Array[@dist.TimedLoadPoint] = []
  for p in probe_points(args) {
    let point = match @dist.TimedLoadPoint::new(p.0, p.1) {
      Ok(x) => x
      Err(e) => fail(e)
    }
    points.push(point)
  }
  match
    @dist.TimedLoadProfile::new(
      @dist.TimedLoadInterp::PiecewiseConstant,
      points,
    ) {
    Ok(p) => p
    Err(e) => fail(e)
  }
}

///|
fn probe_run(
  args : Array[String],
  horizon : Double,
) -> @dist.TimedRegControlRun raise {
  let net = @dist.case_ieee34()
  let topo = match @dist.build_topology(net) {
    Ok(t) => t
    Err(e) => fail(e.describe())
  }
  let zone = match @dist.ZoneBase::new(24.9, 5000.0) {
    Ok(z) => z
    Err(e) => fail(e)
  }
  let profile = probe_profile(args)
  match
    @dist.run_regcontrol_timed_with_profile(
      net,
      topo,
      @dist.ieee34_regcontrol_specs(),
      zone,
      1.0e-10,
      300,
      1.0,
      horizon,
      100,
      profile,
    ) {
    Ok(r) => r
    Err(e) => fail(e.describe())
  }
}

///|
fn probe_eval(args : Array[String], horizon : Double) -> Unit raise {
  let run = probe_run(args, horizon)
  let taps = run.taps()
  let v = run.v_comp()
  let inb = run.in_band()
  let stops = run.stop_status()
  let out = StringBuilder()
  out.write_string("snapshot t=" + horizon.to_string())
  for i, name in ["creg1a", "creg1b", "creg1c", "creg2a", "creg2b", "creg2c"] {
    out.write_string(
      " | " +
      name +
      " tap=" +
      taps[i].to_string() +
      " v_comp=" +
      v[i].to_string() +
      " in_band=" +
      inb[i].to_string() +
      " stop=" +
      stops[i].describe(),
    )
  }
  println(out.to_string())
}

///|
fn main raise {
  let args = @env.args()
  let pts = probe_points(args)
  println(
    "params piecewise-constant t=0 mult=1.0, t=" +
    pts[1].0.to_string() +
    " mult=" +
    pts[1].1.to_string() +
    ", t=" +
    pts[2].0.to_string() +
    " mult=" +
    pts[2].1.to_string() +
    ", horizon=120",
  )
  let run = probe_run(args, 120.0)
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
  probe_eval(args, 41.0)
  probe_eval(args, 42.0)
  probe_eval(args, 43.0)
  probe_eval(args, 57.0)
}
