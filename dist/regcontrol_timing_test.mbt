///|
/// M2 白盒测试：秒级 Delay / TapDelay 离散事件时序与分接头动作次数上限。
/// 用 2 节点辐射网（根 1 → 变压器边 0 → 负荷节点 2），补偿 R/X = 0，
/// 使 PT 电压直接对应目标 Vreg/Band，便于手算与断言事件时刻。
fn rt_simple_net() -> (@dist.DistNet, @dist.Topology, @dist.ZoneBase) raise {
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
fn rt_spec(
  name : String,
  phases : Array[Int32],
  vreg : Double,
  delay_sec : Double,
  tap_delay_sec : Double,
) -> @dist.RegControlSpec raise {
  let comp = match
    @dist.LdcCompensator::new(20.0, 700.0, 5.0, 0.0, 0.0, vreg, 2.0, 0, -16, 16) {
    Ok(c) => c
    Err(e) => fail(e)
  }
  let spec = match
    @dist.RegControlSpec::new(name, 0, phases, 2, 0.00625, comp) {
    Ok(s) => s
    Err(e) => fail(e)
  }
  spec.with_delay_seconds(delay_sec, tap_delay_sec)
}

///|
fn rt_near(a : Double, b : Double, tol : Double) -> Bool {
  (a - b).abs() <= tol
}

///|
/// 延时只推迟动作时刻，不改变最终停位与动作序列。
test "timed regcontrol delay shifts events but keeps final taps" {
  let (net, topo, zone) = rt_simple_net()
  let fast = match
    @dist.run_regcontrol_timed(
      net,
      topo,
      [rt_spec("test", [0, 1, 2], 122.0, 0.0, 2.0)],
      zone,
      1.0e-12,
      100,
      1.0,
      80.0,
      100,
    ) {
    Ok(r) => r
    Err(e) => fail(e.describe())
  }
  let delayed = match
    @dist.run_regcontrol_timed(
      net,
      topo,
      [rt_spec("test", [0, 1, 2], 122.0, 5.0, 2.0)],
      zone,
      1.0e-12,
      100,
      1.0,
      80.0,
      100,
    ) {
    Ok(r) => r
    Err(e) => fail(e.describe())
  }
  assert_true(fast.finished())
  assert_true(delayed.finished())
  assert_eq(fast.taps(), delayed.taps())
  assert_true(fast.events().length() >= 1)
  assert_eq(fast.events().length(), delayed.events().length())
  assert_eq(fast.events()[0].tick(), 0)
  assert_eq(delayed.events()[0].tick(), 5)
  assert_eq(fast.events()[0].from_tap(), 0)
  assert_eq(fast.events()[0].to_tap(), 1)
  for i, ev in fast.events() {
    let dev = delayed.events()[i]
    assert_eq(dev.to_tap(), ev.to_tap())
    assert_true(rt_near(dev.time_sec() - ev.time_sec(), 5.0, 1.0e-9))
  }
}

///|
/// TapDelay 决定连续动作之间的最小间隔与事件顺序。
test "timed regcontrol TapDelay orders tap events" {
  let (net, topo, zone) = rt_simple_net()
  let run = match
    @dist.run_regcontrol_timed(
      net,
      topo,
      [rt_spec("test", [0, 1, 2], 125.0, 3.0, 4.0)],
      zone,
      1.0e-12,
      100,
      1.0,
      120.0,
      100,
    ) {
    Ok(r) => r
    Err(e) => fail(e.describe())
  }
  assert_true(run.events().length() >= 2)
  let mut expected_tick = 3
  let mut expected_tap = 1
  let mut previous_time = -1.0
  for ev in run.events() {
    assert_eq(ev.tick(), expected_tick)
    assert_eq(ev.from_tap(), expected_tap - 1)
    assert_eq(ev.to_tap(), expected_tap)
    assert_eq(ev.direction(), 1)
    assert_eq(ev.controller_name(), "test")
    assert_true(rt_near(ev.time_sec(), expected_tick.to_double(), 1.0e-12))
    assert_true(ev.time_sec() > previous_time)
    previous_time = ev.time_sec()
    expected_tick += 4
    expected_tap += 1
  }
  assert_eq(run.operations()[0].to_string(), run.events().length().to_string())
}

///|
/// 达到分接头动作次数上限后不再动作，并返回 OperationLimitReached。
test "timed regcontrol stops at tap operation limit" {
  let (net, topo, zone) = rt_simple_net()
  let run = match
    @dist.run_regcontrol_timed(
      net,
      topo,
      [rt_spec("test", [0, 1, 2], 130.0, 0.0, 1.0)],
      zone,
      1.0e-12,
      100,
      1.0,
      20.0,
      2,
    ) {
    Ok(r) => r
    Err(e) => fail(e.describe())
  }
  assert_eq(run.operations()[0], 2)
  assert_eq(run.events().length(), 2)
  assert_eq(run.taps()[0], 2)
  assert_true(run.stop_status()[0] is OperationLimitReached)
  assert_true(run.finished())
  assert_eq(run.events()[0].tick(), 0)
  assert_eq(run.events()[1].tick(), 1)
  let final_net = run.solved_network()
  assert_true(
    rt_near(final_net.edge_at(0).tx().ratio_of(0), 1.0 + 2.0 * 0.00625, 1.0e-12),
  )
  // 上限后即使 horizon 继续推进也不再产生事件：动作次数严格等于上限。
  assert_eq(run.operations()[0], 2)
}

///|
/// 非法时序参数被结构化拒绝，不 panic。
test "timed regcontrol rejects invalid timing parameters" {
  let (net, topo, zone) = rt_simple_net()
  let spec = rt_spec("test", [0, 1, 2], 122.0, 1.0, 1.0)
  let bad_dt = match
    @dist.run_regcontrol_timed(
      net,
      topo,
      [spec],
      zone,
      1.0e-12,
      100,
      0.0,
      10.0,
      10,
    ) {
    Ok(_) => fail("dt_sec = 0 must be rejected")
    Err(e) => e
  }
  assert_true(bad_dt.describe().contains("dt_sec"))
  let bad_horizon = match
    @dist.run_regcontrol_timed(
      net,
      topo,
      [spec],
      zone,
      1.0e-12,
      100,
      1.0,
      -1.0,
      10,
    ) {
    Ok(_) => fail("negative horizon must be rejected")
    Err(e) => e
  }
  assert_true(bad_horizon.describe().contains("horizon_sec"))
  let bad_ops = match
    @dist.run_regcontrol_timed(
      net,
      topo,
      [spec],
      zone,
      1.0e-12,
      100,
      1.0,
      10.0,
      -1,
    ) {
    Ok(_) => fail("negative operation limit must be rejected")
    Err(e) => e
  }
  assert_true(bad_ops.describe().contains("max_tap_operations"))
}

///|
/// 同拍重采样回归：OpenDSS `SolveSnap` 在同一时间步内动作后会重解并再次采样；
/// 因另一控制器动作而刚刚出带的控制器，其 Delay 从本拍起算。IEEE 34 Mod 2
/// 时间轴因此得到 60 个事件，且两个边界事件 `creg1c 4->5` 在 t=49 s、
/// `creg1b 4->5` 在 t=67 s（旧版每拍仅动作前采样一次时会晚 1 s 到 50/68 s）。
test "timed regcontrol resamples same tick like OpenDSS SolveSnap" {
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
  assert_true(run.finished())
  assert_eq(run.events().length(), 60)
  assert_eq(run.taps()[0], 13)
  assert_eq(run.taps()[1], 5)
  assert_eq(run.taps()[2], 5)
  assert_eq(run.taps()[3], 12)
  assert_eq(run.taps()[4], 13)
  assert_eq(run.taps()[5], 12)
  assert_eq(run.elapsed_ticks(), 67)
  assert_eq(run.sweep_count(), 29)
  let mut seen_c = false
  let mut seen_b = false
  for ev in run.events() {
    if ev.controller_name() == "creg1c" &&
      ev.from_tap() == 4 &&
      ev.to_tap() == 5 {
      seen_c = true
      assert_eq(ev.time_sec(), 49.0)
    }
    if ev.controller_name() == "creg1b" &&
      ev.from_tap() == 4 &&
      ev.to_tap() == 5 {
      seen_b = true
      assert_eq(ev.time_sec(), 67.0)
    }
  }
  assert_true(seen_c)
  assert_true(seen_b)
}
