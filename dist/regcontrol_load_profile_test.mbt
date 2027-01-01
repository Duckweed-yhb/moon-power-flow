///|
/// M2 白盒测试：时变负荷剖面（点表校验、分段常数 / 线性边界、与定时闭环
/// 的耦合、确定性复算）。
fn tp_simple_net() -> (@dist.DistNet, @dist.Topology, @dist.ZoneBase) raise {
  let z = @model.cx(0.02, 0.04)
  let s = @model.cx(0.45, 0.15)
  let nodes = [
    @dist.DistNode::make(1, @dist.Phasor::zero()),
    @dist.DistNode::make(2, @dist.phasor(s, s, s)),
  ]
  let tx = match @dist.TxSpec::new(1.0, @dist.z3_diag(z, z, z)) {
    Ok(t) => t
    Err(e) => fail(e)
  }
  let edges = [@dist.DistEdge::make_tx(1, 2, tx)]
  let net = @dist.DistNet::make(
    nodes,
    edges,
    1,
    @dist.Phasor::balanced(1.0, 0.0),
  )
  let topo = match @dist.build_topology(net) {
    Ok(t) => t
    Err(e) => fail(e.describe())
  }
  let zone = match @dist.ZoneBase::new(4.16, 5000.0) {
    Ok(z) => z
    Err(e) => fail(e)
  }
  (net, topo, zone)
}

///|
fn tp_spec() -> @dist.RegControlSpec raise {
  let comp = match
    @dist.LdcCompensator::new(
      20.0, 700.0, 5.0, 0.0, 0.0, 122.0, 2.0, 0, -16, 16,
    ) {
    Ok(c) => c
    Err(e) => fail(e)
  }
  let spec = match
    @dist.RegControlSpec::new("test", 0, [0, 1, 2], 2, 0.00625, comp) {
    Ok(s) => s
    Err(e) => fail(e)
  }
  spec.with_delay_seconds(0.0, 1.0)
}

///|
fn tp_profile(
  interp : @dist.TimedLoadInterp,
  pts : Array[(Double, Double)],
) -> @dist.TimedLoadProfile raise {
  let points : Array[@dist.TimedLoadPoint] = []
  for p in pts {
    let point = match @dist.TimedLoadPoint::new(p.0, p.1) {
      Ok(x) => x
      Err(e) => fail(e)
    }
    points.push(point)
  }
  match @dist.TimedLoadProfile::new(interp, points) {
    Ok(profile) => profile
    Err(e) => fail(e)
  }
}

///|
test "timed load profile validates point and table ranges" {
  let bad_time = @dist.TimedLoadPoint::new(-1.0, 1.0)
  assert_true(
    match bad_time {
      Err(e) => e.contains("time_sec")
      Ok(_) => false
    },
  )
  let nan_time = @dist.TimedLoadPoint::new(0.0 / 0.0, 1.0)
  assert_true(
    match nan_time {
      Err(e) => e.contains("time_sec")
      Ok(_) => false
    },
  )
  let bad_mult = @dist.TimedLoadPoint::new(1.0, -0.1)
  assert_true(
    match bad_mult {
      Err(e) => e.contains("multiplier")
      Ok(_) => false
    },
  )
  let nan_mult = @dist.TimedLoadPoint::new(1.0, 0.0 / 0.0)
  assert_true(
    match nan_mult {
      Err(e) => e.contains("multiplier")
      Ok(_) => false
    },
  )
  let p0 = @dist.TimedLoadPoint::new(0.0, 1.0).unwrap()
  let empty = @dist.TimedLoadProfile::new(@dist.TimedLoadInterp::Linear, [])
  assert_true(
    match empty {
      Err(e) => e.contains("at least one point")
      Ok(_) => false
    },
  )
  let p1 = @dist.TimedLoadPoint::new(0.0, 1.0).unwrap()
  let dup = @dist.TimedLoadProfile::new(@dist.TimedLoadInterp::Linear, [p0, p1])
  assert_true(
    match dup {
      Err(e) => e.contains("strictly increasing")
      Ok(_) => false
    },
  )
  let q0 = @dist.TimedLoadPoint::new(5.0, 1.0).unwrap()
  let l0 = @dist.TimedLoadPoint::new(0.0, 1.0).unwrap()
  let dec = @dist.TimedLoadProfile::new(@dist.TimedLoadInterp::Linear, [q0, l0])
  assert_true(
    match dec {
      Err(e) => e.contains("strictly increasing")
      Ok(_) => false
    },
  )
}

///|
test "timed load profile piecewise and linear boundary semantics" {
  let step = tp_profile(@dist.TimedLoadInterp::PiecewiseConstant, [
    (0.0, 0.8),
    (10.0, 1.2),
    (20.0, 0.9),
  ])
  assert_true(rt_near(step.multiplier_at(0.0), 0.8, 1.0e-12))
  assert_true(rt_near(step.multiplier_at(9.999), 0.8, 1.0e-12))
  assert_true(rt_near(step.multiplier_at(10.0), 1.2, 1.0e-12))
  assert_true(rt_near(step.multiplier_at(19.999), 1.2, 1.0e-12))
  assert_true(rt_near(step.multiplier_at(20.0), 0.9, 1.0e-12))
  assert_true(rt_near(step.multiplier_at(100.0), 0.9, 1.0e-12))
  let ramp = tp_profile(@dist.TimedLoadInterp::Linear, [
    (0.0, 1.0),
    (10.0, 1.5),
    (20.0, 1.0),
  ])
  assert_true(rt_near(ramp.multiplier_at(0.0), 1.0, 1.0e-12))
  assert_true(rt_near(ramp.multiplier_at(5.0), 1.25, 1.0e-12))
  assert_true(rt_near(ramp.multiplier_at(10.0), 1.5, 1.0e-12))
  assert_true(rt_near(ramp.multiplier_at(15.0), 1.25, 1.0e-12))
  assert_true(rt_near(ramp.multiplier_at(20.0), 1.0, 1.0e-12))
  assert_true(rt_near(ramp.multiplier_at(30.0), 1.0, 1.0e-12))
}

///|
test "timed load profile changes events and is deterministic" {
  let (net, topo, zone) = tp_simple_net()
  let const_run = match
    @dist.run_regcontrol_timed(
      net,
      topo,
      [tp_spec()],
      zone,
      1.0e-12,
      100,
      1.0,
      30.0,
      100,
    ) {
    Ok(r) => r
    Err(e) => fail(e.describe())
  }
  assert_eq(const_run.taps(), [4])
  assert_eq(const_run.events().length(), 4)
  assert_eq(const_run.elapsed_ticks(), 3)
  // 恒定 1.0 剖面与旧入口事件 / 终档一致（旧入口提前结束后不再推进）。
  let unity = tp_profile(@dist.TimedLoadInterp::Linear, [(0.0, 1.0)])
  let unity_run = match
    @dist.run_regcontrol_timed_with_profile(
      net,
      topo,
      [tp_spec()],
      zone,
      1.0e-12,
      100,
      1.0,
      30.0,
      100,
      unity,
    ) {
    Ok(r) => r
    Err(e) => fail(e.describe())
  }
  assert_true(unity_run.finished())
  assert_eq(unity_run.taps(), const_run.taps())
  assert_eq(unity_run.events().length(), const_run.events().length())
  for i, ev in const_run.events() {
    let ue = unity_run.events()[i]
    assert_eq(ue.tick(), ev.tick())
    assert_eq(ue.from_tap(), ev.from_tap())
    assert_eq(ue.to_tap(), ev.to_tap())
  }
  // 分段常数：t=10 s 台阶（2.0 -> 0.6），t=10 起按新倍率求解并动作。
  let step = tp_profile(@dist.TimedLoadInterp::PiecewiseConstant, [
    (0.0, 2.0),
    (10.0, 0.6),
  ])
  let step_run = match
    @dist.run_regcontrol_timed_with_profile(
      net,
      topo,
      [tp_spec()],
      zone,
      1.0e-12,
      100,
      1.0,
      30.0,
      100,
      step,
    ) {
    Ok(r) => r
    Err(e) => fail(e.describe())
  }
  assert_true(step_run.finished())
  assert_eq(step_run.taps(), [5])
  assert_eq(step_run.events().length(), 9)
  assert_eq(step_run.elapsed_ticks(), 30)
  let expected_t : Array[Double] = [
    0.0, 1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 10.0, 11.0,
  ]
  let expected_from : Array[Int32] = [0, 1, 2, 3, 4, 5, 6, 7, 6]
  let expected_to : Array[Int32] = [1, 2, 3, 4, 5, 6, 7, 6, 5]
  for i, ev in step_run.events() {
    assert_true(rt_near(ev.time_sec(), expected_t[i], 1.0e-12))
    assert_eq(ev.from_tap(), expected_from[i])
    assert_eq(ev.to_tap(), expected_to[i])
  }
  // 同一时间轴、同一参数再次运行：结果逐项确定可复算。
  let step_run2 = match
    @dist.run_regcontrol_timed_with_profile(
      net,
      topo,
      [tp_spec()],
      zone,
      1.0e-12,
      100,
      1.0,
      30.0,
      100,
      step,
    ) {
    Ok(r) => r
    Err(e) => fail(e.describe())
  }
  assert_eq(step_run2.taps(), step_run.taps())
  assert_eq(step_run2.events().length(), step_run.events().length())
  assert_eq(step_run2.sweep_count(), step_run.sweep_count())
  assert_eq(step_run2.elapsed_ticks(), step_run.elapsed_ticks())
  for i, ev in step_run.events() {
    let ev2 = step_run2.events()[i]
    assert_eq(ev2.tick(), ev.tick())
    assert_eq(ev2.from_tap(), ev.from_tap())
    assert_eq(ev2.to_tap(), ev.to_tap())
  }
  // 线性斜坡：0 s 的 2.0 线性降到 30 s 的 0.5。
  let ramp = tp_profile(@dist.TimedLoadInterp::Linear, [(0.0, 2.0), (30.0, 0.5)])
  let ramp_run = match
    @dist.run_regcontrol_timed_with_profile(
      net,
      topo,
      [tp_spec()],
      zone,
      1.0e-12,
      100,
      1.0,
      30.0,
      100,
      ramp,
    ) {
    Ok(r) => r
    Err(e) => fail(e.describe())
  }
  assert_true(ramp_run.finished())
  assert_eq(ramp_run.taps(), [5])
  assert_eq(ramp_run.events().length(), 7)
  assert_true(rt_near(ramp_run.events()[6].time_sec(), 23.0, 1.0e-12))
  assert_eq(ramp_run.events()[6].from_tap(), 6)
  assert_eq(ramp_run.events()[6].to_tap(), 5)
  // 非平凡负荷变化确实改变动作序列（事件数与终档均不同于恒定快照）。
  assert_true(step_run.events().length() != const_run.events().length())
  assert_true(ramp_run.events().length() != const_run.events().length())
  assert_true(step_run.taps() != const_run.taps())
  assert_true(ramp_run.taps() != const_run.taps())
}

///|
/// IEEE 34 Mod 2 线性时变负荷回归：剖面 0 s=1.0 → 60 s=0.85 后保持到 120 s。
/// 锁定 46 个事件、终态 10/4/3/10/9/10、最后事件 48 s（creg2c 9->10），
/// 与 `scripts/check_ieee34_timing_profile_opendss.py` 的 OpenDSS 严格对照同口径。
test "timed load profile IEEE 34 linear ramp regression" {
  let net = @dist.case_ieee34()
  let topo = match @dist.build_topology(net) {
    Ok(t) => t
    Err(e) => fail(e.describe())
  }
  let zone = match @dist.ZoneBase::new(24.9, 5000.0) {
    Ok(z) => z
    Err(e) => fail(e)
  }
  let profile = tp_profile(@dist.TimedLoadInterp::Linear, [
    (0.0, 1.0),
    (60.0, 0.85),
    (120.0, 0.85),
  ])
  let run = match
    @dist.run_regcontrol_timed_with_profile(
      net,
      topo,
      @dist.ieee34_regcontrol_specs(),
      zone,
      1.0e-10,
      300,
      1.0,
      120.0,
      100,
      profile,
    ) {
    Ok(r) => r
    Err(e) => fail(e.describe())
  }
  assert_true(run.finished())
  assert_eq(run.events().length(), 46)
  assert_eq(run.elapsed_ticks(), 120)
  assert_eq(run.sweep_count(), 141)
  assert_eq(run.taps(), [10, 4, 3, 10, 9, 10])
  let evs = run.events()
  assert_true(rt_near(evs[0].time_sec(), 15.0, 1.0e-12))
  assert_eq(evs[0].controller_name(), "creg1a")
  let last = evs[evs.length() - 1]
  assert_true(rt_near(last.time_sec(), 48.0, 1.0e-12))
  assert_eq(last.controller_name(), "creg2c")
  assert_eq(last.from_tap(), 9)
  assert_eq(last.to_tap(), 10)
  // 同一时间轴、同一参数再次运行：事件序列逐项相同。
  let run2 = match
    @dist.run_regcontrol_timed_with_profile(
      net,
      topo,
      @dist.ieee34_regcontrol_specs(),
      zone,
      1.0e-10,
      300,
      1.0,
      120.0,
      100,
      profile,
    ) {
    Ok(r) => r
    Err(e) => fail(e.describe())
  }
  assert_eq(run2.events().length(), 46)
  assert_eq(run2.taps(), run.taps())
  for i, ev in evs {
    let e2 = run2.events()[i]
    assert_eq(e2.tick(), ev.tick())
    assert_eq(e2.controller_name(), ev.controller_name())
    assert_eq(e2.from_tap(), ev.from_tap())
    assert_eq(e2.to_tap(), ev.to_tap())
  }
}
