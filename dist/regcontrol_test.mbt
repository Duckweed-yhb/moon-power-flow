///|
/// RegControl 闭环白盒测试：抽头步进收敛、抽头上限、控制步数上限时结果与
/// 最后一次潮流解保持同一档位，以及档位变比最终落到网络支路上。
///
/// 用 2 节点辐射网（根 1 → 变压器边 0 → 负荷节点 2）构造，补偿 R/X 设 0，
/// 这样 PT 电压直接对应目标 Vreg/Band，期望值手算可核。

///|
fn rc_near(a : Double, b : Double, tol : Double) -> Bool {
  (a - b).abs() <= tol
}

///|
fn rc_simple_net() -> (@dist.DistNet, @dist.Topology, @dist.ZoneBase) raise {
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
fn rc_spec(
  vreg : Double,
  tap_min : Int32,
  tap_max : Int32,
) -> @dist.RegControlSpec raise {
  let comp = match
    @dist.LdcCompensator::new(
      20.0, 700.0, 5.0, 0.0, 0.0, vreg, 2.0, 0, tap_min, tap_max,
    ) {
    Ok(c) => c
    Err(e) => fail(e)
  }
  match @dist.RegControlSpec::new("test", 0, [0, 1, 2], 2, 0.00625, comp) {
    Ok(s) => s
    Err(e) => fail(e)
  }
}

///|
/// 抽头步进收敛：负荷使副边低于目标时升档，最终副边 PT 电压进入
/// [Vreg - Band/2, Vreg + Band/2]，最终网络支路变比等于 1 + tap·step。
test "regcontrol steps taps until compensated voltage enters band" {
  let (net, topo, zone) = rc_simple_net()
  let spec = rc_spec(120.0, -16, 16)
  let run = match
    @dist.run_regcontrol(net, topo, [spec], zone, 1.0e-12, 100, 30) {
    Ok(r) => r
    Err(e) => fail(e.describe())
  }
  assert_true(run.converged())
  assert_true(!run.max_steps_reached())
  let taps = run.taps()
  assert_true(taps[0] > 0)
  assert_true(run.in_band()[0])
  let v = run.result().voltages()[1]
  let pt = @model.cx_abs(v.a()) * (4.16 / 3.0.sqrt() * 1000.0) / 20.0
  assert_true(pt >= 119.0 && pt <= 121.0)
  let final_net = run.solved_network()
  let expected_ratio = 1.0 + taps[0].to_double() * 0.00625
  assert_true(
    rc_near(final_net.edge_at(0).tx().ratio_of(0), expected_ratio, 1.0e-12),
  )
  assert_true(
    rc_near(final_net.edge_at(0).tx().ratio_of(2), expected_ratio, 1.0e-12),
  )
  assert_true(run.moves()[0] >= 1)
}

///|
/// 抽头到上限：目标电压远超可达范围时停在上限档（+16），状态为
/// AtUpperLimit，不再无限动作。
test "regcontrol stops at upper tap limit when target is unreachable" {
  let (net, topo, zone) = rc_simple_net()
  let spec = rc_spec(140.0, -16, 16)
  let run = match
    @dist.run_regcontrol(net, topo, [spec], zone, 1.0e-12, 100, 40) {
    Ok(r) => r
    Err(e) => fail(e.describe())
  }
  assert_true(run.converged())
  let taps = run.taps()
  assert_eq(taps[0], 16)
  assert_true(run.stopped()[0] is AtUpperLimit)
  assert_true(!run.in_band()[0])
  let final_net = run.solved_network()
  assert_true(
    rc_near(
      final_net.edge_at(0).tx().ratio_of(0),
      1.0 + 16.0 * 0.00625,
      1.0e-12,
    ),
  )
}

///|
/// 控制步数上限：只允许 1 轮时不得改档，结果档位与最后一次潮流解一致，
/// 并如实标记 converged=false / max_steps_reached=true。
test "regcontrol respects max control steps and keeps final state consistent" {
  let (net, topo, zone) = rc_simple_net()
  let spec = rc_spec(120.0, -16, 16)
  let run = match
    @dist.run_regcontrol(net, topo, [spec], zone, 1.0e-12, 100, 1) {
    Ok(r) => r
    Err(e) => fail(e.describe())
  }
  assert_true(!run.converged())
  assert_true(run.max_steps_reached())
  assert_eq(run.control_iters(), 1)
  assert_eq(run.taps()[0], 0)
  assert_true(run.stopped()[0] is RaiseTap)
  let final_net = run.solved_network()
  assert_true(rc_near(final_net.edge_at(0).tx().ratio_of(0), 1.0, 1.0e-12))
}

///|
/// 非法输入：控制器支路越界、非变压器支路、重复相、非法绕组号都按
/// 结构化错误返回，不 panic。
test "regcontrol rejects invalid spec and edge inputs" {
  let (net, topo, zone) = rc_simple_net()
  let spec = rc_spec(120.0, -16, 16)
  let bad_winding = match
    @dist.RegControlSpec::new("bad", 0, [0], 3, 0.00625, spec.compensator()) {
    Ok(_) => fail("winding must be 1 or 2")
    Err(e) => e
  }
  assert_true(bad_winding.contains("winding"))
  let bad_phase = match
    @dist.RegControlSpec::new("bad2", 0, [0, 0], 2, 0.00625, spec.compensator()) {
    Ok(_) => fail("duplicate phase must be rejected")
    Err(e) => e
  }
  assert_true(bad_phase.contains("duplicate"))
  let bad_edge = match
    @dist.RegControlSpec::new("bad3", 1, [0], 2, 0.00625, spec.compensator()) {
    Ok(s) => s
    Err(e) => fail(e)
  }
  let out_of_range = match
    @dist.run_regcontrol(net, topo, [bad_edge], zone, 1.0e-12, 100, 10) {
    Ok(_) => fail("out-of-range edge must be rejected")
    Err(e) => e
  }
  assert_true(out_of_range.describe().contains("out of range"))
}
