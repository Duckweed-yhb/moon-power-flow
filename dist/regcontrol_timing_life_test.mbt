///|
/// M2 白盒测试：定时调压闭环的显式机械寿命约束入口
/// （`run_regcontrol_timed_with_life` / `run_regcontrol_timed_with_profile_and_life`）。
/// 覆盖次数耗尽、磨损耗尽、零预算、拒绝不改状态且无事件、跨调用状态累计、
/// 控制器独立性、带剖面组合、参数校验、旧入口回归锁定与 IEEE 34 真实馈线。
fn tl_state(
  operations : Int32,
  wear_budget : Double,
  wear_per_operation : Double,
) -> @dist.TapLifeState raise {
  let model = match
    @dist.TapLifeModel::new(operations, wear_budget, wear_per_operation) {
    Ok(m) => m
    Err(e) => fail(e)
  }
  @dist.TapLifeState::initial(model)
}

///|
fn tl_two_branch_net() -> (@dist.DistNet, @dist.Topology, @dist.ZoneBase) raise {
  let z = @model.cx(0.02, 0.04)
  let s = @model.cx(0.45, 0.15)
  let nodes = [
    @dist.DistNode::make(1, @dist.Phasor::zero()),
    @dist.DistNode::make(2, @dist.phasor(s, s, s)),
    @dist.DistNode::make(3, @dist.phasor(s, s, s)),
  ]
  let tx1 = match @dist.TxSpec::new(1.0, @dist.z3_diag(z, z, z)) {
    Ok(t) => t
    Err(e) => fail(e)
  }
  let tx2 = match @dist.TxSpec::new(1.0, @dist.z3_diag(z, z, z)) {
    Ok(t) => t
    Err(e) => fail(e)
  }
  let edges = [
    @dist.DistEdge::make_tx(1, 2, tx1),
    @dist.DistEdge::make_tx(1, 3, tx2),
  ]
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
fn tl_branch_spec(
  name : String,
  edge_index : Int32,
  vreg : Double,
) -> @dist.RegControlSpec raise {
  let comp = match
    @dist.LdcCompensator::new(20.0, 700.0, 5.0, 0.0, 0.0, vreg, 2.0, 0, -16, 16) {
    Ok(c) => c
    Err(e) => fail(e)
  }
  let spec = match
    @dist.RegControlSpec::new(name, edge_index, [0, 1, 2], 2, 0.00625, comp) {
    Ok(s) => s
    Err(e) => fail(e)
  }
  spec.with_delay_seconds(0.0, 1.0)
}

///|
/// 次数预算：动作次数用完后下一次到期动作被拒绝，不产生第 3 个事件，
/// 档位 / 寿命状态不变，停止原因为 LifeOperationBudgetExhausted。
test "timed life stops at operation budget without extra events" {
  let (net, topo, zone) = rt_simple_net()
  let run = match
    @dist.run_regcontrol_timed_with_life(
      net,
      topo,
      [rt_spec("test", [0, 1, 2], 130.0, 0.0, 1.0)],
      zone,
      1.0e-12,
      100,
      1.0,
      20.0,
      100,
      [tl_state(2, 100.0, 1.0)],
    ) {
    Ok(r) => r
    Err(e) => fail(e.describe())
  }
  assert_true(run.life_enabled())
  assert_eq(run.events().length(), 2)
  assert_eq(run.events()[0].tick(), 0)
  assert_eq(run.events()[1].tick(), 1)
  assert_eq(run.taps()[0], 2)
  assert_eq(run.operations()[0], 2)
  assert_true(run.stop_status()[0] is LifeOperationBudgetExhausted)
  assert_eq(
    run.stop_status()[0].describe(),
    "tap life: operation budget exhausted",
  )
  assert_true(run.finished())
  assert_eq(run.elapsed_ticks(), 2)
  let reps = run.life_rejections()
  assert_eq(reps.length(), 1)
  assert_eq(reps[0].tick(), 2)
  assert_eq(reps[0].time_sec(), 2.0)
  assert_eq(reps[0].controller_index(), 0)
  assert_eq(reps[0].controller_name(), "test")
  assert_eq(reps[0].from_tap(), 2)
  assert_eq(reps[0].to_tap(), 3)
  assert_true(reps[0].reason() is OperationBudgetExhausted)
  assert_eq(reps[0].reason().describe(), "tap life: operation budget exhausted")
  assert_eq(reps[0].reason().describe(), run.stop_status()[0].describe())
  let ls = run.life_states()
  assert_eq(ls.length(), 1)
  assert_eq(ls[0].operations(), 2)
  assert_true(ls[0].exhausted())
  assert_true(rt_near(ls[0].wear(), 2.0, 1.0e-12))
}

///|
/// 磨损预算：第 1 次动作后磨损已超过预算允许的增量，第 2 次尝试被拒。
test "timed life stops at wear budget" {
  let (net, topo, zone) = rt_simple_net()
  let run = match
    @dist.run_regcontrol_timed_with_life(
      net,
      topo,
      [rt_spec("test", [0, 1, 2], 130.0, 0.0, 1.0)],
      zone,
      1.0e-12,
      100,
      1.0,
      20.0,
      100,
      [tl_state(10, 1.5, 1.0)],
    ) {
    Ok(r) => r
    Err(e) => fail(e.describe())
  }
  assert_true(run.life_enabled())
  assert_eq(run.events().length(), 1)
  assert_eq(run.events()[0].tick(), 0)
  assert_eq(run.taps()[0], 1)
  assert_eq(run.operations()[0], 1)
  assert_true(run.stop_status()[0] is LifeWearBudgetExhausted)
  assert_eq(run.stop_status()[0].describe(), "tap life: wear budget exhausted")
  assert_true(run.finished())
  assert_eq(run.elapsed_ticks(), 1)
  let reps = run.life_rejections()
  assert_eq(reps.length(), 1)
  assert_eq(reps[0].tick(), 1)
  assert_eq(reps[0].time_sec(), 1.0)
  assert_eq(reps[0].from_tap(), 1)
  assert_eq(reps[0].to_tap(), 2)
  assert_true(reps[0].reason() is WearBudgetExhausted)
  assert_eq(reps[0].reason().describe(), "tap life: wear budget exhausted")
  assert_eq(reps[0].reason().describe(), run.stop_status()[0].describe())
  let ls = run.life_states()
  assert_eq(ls.length(), 1)
  assert_eq(ls[0].operations(), 1)
  assert_true(rt_near(ls[0].wear(), 1.0, 1.0e-12))
  assert_true(!ls[0].exhausted())
}

///|
/// 零预算从第一次到期动作即拒绝：不改档、无事件、状态保持 0，停止原因为
/// 对应的 life 变体（次数零 → LifeOperationBudgetExhausted；
/// 磨损零 → LifeWearBudgetExhausted），不复用 OperationLimitReached。
test "timed life zero budgets reject before any tap change" {
  let (net, topo, zone) = rt_simple_net()
  let op_zero = match
    @dist.run_regcontrol_timed_with_life(
      net,
      topo,
      [rt_spec("opzero", [0, 1, 2], 130.0, 0.0, 1.0)],
      zone,
      1.0e-12,
      100,
      1.0,
      20.0,
      100,
      [tl_state(0, 100.0, 1.0)],
    ) {
    Ok(r) => r
    Err(e) => fail(e.describe())
  }
  assert_eq(op_zero.events().length(), 0)
  assert_eq(op_zero.taps()[0], 0)
  assert_eq(op_zero.operations()[0], 0)
  assert_true(op_zero.stop_status()[0] is LifeOperationBudgetExhausted)
  assert_true(op_zero.finished())
  assert_eq(op_zero.elapsed_ticks(), 0)
  let reps = op_zero.life_rejections()
  assert_eq(reps.length(), 1)
  assert_eq(reps[0].tick(), 0)
  assert_eq(reps[0].from_tap(), 0)
  assert_eq(reps[0].to_tap(), 1)
  assert_true(reps[0].reason() is OperationBudgetExhausted)
  let ls = op_zero.life_states()
  assert_eq(ls[0].operations(), 0)
  assert_true(rt_near(ls[0].wear(), 0.0, 0.0))
  let wear_zero = match
    @dist.run_regcontrol_timed_with_life(
      net,
      topo,
      [rt_spec("wearzero", [0, 1, 2], 130.0, 0.0, 1.0)],
      zone,
      1.0e-12,
      100,
      1.0,
      20.0,
      100,
      [tl_state(10, 0.0, 1.0)],
    ) {
    Ok(r) => r
    Err(e) => fail(e.describe())
  }
  assert_eq(wear_zero.events().length(), 0)
  assert_eq(wear_zero.taps()[0], 0)
  assert_eq(wear_zero.operations()[0], 0)
  assert_true(wear_zero.stop_status()[0] is LifeWearBudgetExhausted)
  assert_true(wear_zero.finished())
  let reps2 = wear_zero.life_rejections()
  assert_eq(reps2.length(), 1)
  assert_eq(reps2[0].tick(), 0)
  assert_eq(reps2[0].from_tap(), 0)
  assert_eq(reps2[0].to_tap(), 1)
  assert_true(reps2[0].reason() is WearBudgetExhausted)
  let ls2 = wear_zero.life_states()
  assert_eq(ls2[0].operations(), 0)
  assert_true(rt_near(ls2[0].wear(), 0.0, 0.0))
}

///|
/// 已耗尽的寿命状态传入时每次运行都在首次到期动作被拒且状态完全不变；
/// 用同一状态重复运行结果一致（拒绝不会偷偷消耗状态）。
test "timed life rejection leaves state unchanged and is repeatable" {
  let (net, topo, zone) = rt_simple_net()
  let s0 = tl_state(2, 100.0, 1.0)
  let s1 = match s0.apply_operation() {
    Ok(x) => x
    Err(_) => fail("first operation should be allowed")
  }
  let s2 = match s1.apply_operation() {
    Ok(x) => x
    Err(_) => fail("second operation should be allowed")
  }
  assert_true(s2.exhausted())
  let run_once = fn() -> @dist.TimedRegControlRun raise {
    match
      @dist.run_regcontrol_timed_with_life(
        net,
        topo,
        [rt_spec("test", [0, 1, 2], 122.0, 0.0, 1.0)],
        zone,
        1.0e-12,
        100,
        1.0,
        10.0,
        100,
        [s2],
      ) {
      Ok(r) => r
      Err(e) => fail(e.describe())
    }
  }
  let r1 = run_once()
  let r2 = run_once()
  for r in [r1, r2] {
    assert_eq(r.events().length(), 0)
    assert_eq(r.taps()[0], 0)
    assert_eq(r.operations()[0], 0)
    assert_true(r.stop_status()[0] is LifeOperationBudgetExhausted)
    assert_true(r.finished())
    assert_eq(r.elapsed_ticks(), 0)
    let reps = r.life_rejections()
    assert_eq(reps.length(), 1)
    assert_eq(reps[0].tick(), 0)
    assert_eq(reps[0].from_tap(), 0)
    assert_eq(reps[0].to_tap(), 1)
    let ls = r.life_states()
    assert_eq(ls.length(), 1)
    assert_eq(ls[0].operations(), 2)
    assert_true(rt_near(ls[0].wear(), 2.0, 1.0e-12))
    assert_true(ls[0].exhausted())
  }
}

///|
/// 返回的寿命状态保存后传入下一次仿真继续累计：两次运行合计恰好用完预算，
/// 第二次用尽后下一次尝试被拒绝。
test "timed life state accumulates across runs" {
  let (net, topo, zone) = rt_simple_net()
  let spec = rt_spec("test", [0, 1, 2], 130.0, 0.0, 1.0)
  let run1 = match
    @dist.run_regcontrol_timed_with_life(
      net,
      topo,
      [spec],
      zone,
      1.0e-12,
      100,
      1.0,
      1.0,
      100,
      [tl_state(2, 100.0, 1.0)],
    ) {
    Ok(r) => r
    Err(e) => fail(e.describe())
  }
  // horizon=1 s：只够在 tick 0 动作一次，第 1 拍只评估不动作。
  assert_eq(run1.events().length(), 1)
  assert_eq(run1.taps()[0], 1)
  assert_eq(run1.operations()[0], 1)
  assert_true(!run1.finished())
  assert_eq(run1.elapsed_ticks(), 1)
  let state1 = run1.life_states()
  assert_eq(state1[0].operations(), 1)
  assert_true(rt_near(state1[0].wear(), 1.0, 1.0e-12))
  // 第二次仿真传入第一次返回的档位 spec 与寿命状态，继续累计。
  let run2 = match
    @dist.run_regcontrol_timed_with_life(
      net,
      topo,
      run1.specs(),
      zone,
      1.0e-12,
      100,
      1.0,
      20.0,
      100,
      state1,
    ) {
    Ok(r) => r
    Err(e) => fail(e.describe())
  }
  assert_eq(run2.events().length(), 1)
  assert_eq(run2.events()[0].from_tap(), 1)
  assert_eq(run2.events()[0].to_tap(), 2)
  assert_eq(run2.taps()[0], 2)
  assert_eq(run2.operations()[0], 1)
  assert_true(run2.stop_status()[0] is LifeOperationBudgetExhausted)
  assert_true(run2.finished())
  assert_eq(run2.elapsed_ticks(), 1)
  let reps = run2.life_rejections()
  assert_eq(reps.length(), 1)
  assert_eq(reps[0].tick(), 1)
  assert_eq(reps[0].from_tap(), 2)
  assert_eq(reps[0].to_tap(), 3)
  let state2 = run2.life_states()
  assert_eq(state2[0].operations(), 2)
  assert_true(rt_near(state2[0].wear(), 2.0, 1.0e-12))
  assert_true(state2[0].exhausted())
}

///|
/// 各控制器寿命状态相互独立：控制器 A 用完预算后终止且不影响同网另一支路
/// 控制器 B 的动作序列（与无寿命约束的旧入口基线逐事件一致）。
test "timed life keeps controllers independent" {
  let (net, topo, zone) = tl_two_branch_net()
  let specs = [tl_branch_spec("A", 0, 130.0), tl_branch_spec("B", 1, 130.0)]
  let baseline = match
    @dist.run_regcontrol_timed(
      net, topo, specs, zone, 1.0e-12, 100, 1.0, 20.0, 100,
    ) {
    Ok(r) => r
    Err(e) => fail(e.describe())
  }
  assert_true(baseline.events().length() >= 3)
  let life = match
    @dist.run_regcontrol_timed_with_life(
      net,
      topo,
      specs,
      zone,
      1.0e-12,
      100,
      1.0,
      20.0,
      100,
      [tl_state(1, 100.0, 1.0), tl_state(100, 1000.0, 1.0)],
    ) {
    Ok(r) => r
    Err(e) => fail(e.describe())
  }
  assert_true(!baseline.life_enabled())
  assert_eq(baseline.life_states().length(), 0)
  assert_eq(baseline.life_rejections().length(), 0)
  assert_true(life.life_enabled())
  // A：只允许 1 次动作，第 2 次到期尝试被拒并终止。
  assert_eq(life.taps()[0], 1)
  assert_eq(life.operations()[0], 1)
  assert_true(life.stop_status()[0] is LifeOperationBudgetExhausted)
  let reps = life.life_rejections()
  assert_eq(reps.length(), 1)
  assert_eq(reps[0].tick(), 1)
  assert_eq(reps[0].time_sec(), 1.0)
  assert_eq(reps[0].controller_index(), 0)
  assert_eq(reps[0].controller_name(), "A")
  assert_eq(reps[0].from_tap(), 1)
  assert_eq(reps[0].to_tap(), 2)
  assert_true(reps[0].reason() is OperationBudgetExhausted)
  let base_b_events : Array[@dist.TimedTapEvent] = []
  for ev in baseline.events() {
    if ev.controller_name() == "B" {
      base_b_events.push(ev)
    }
  }
  let mut a_events = 0
  let mut b_events = 0
  for ev in life.events() {
    if ev.controller_name() == "A" {
      a_events += 1
    } else {
      assert_eq(ev.controller_name(), "B")
      let base_ev = base_b_events[b_events]
      assert_eq(ev.tick(), base_ev.tick())
      assert_eq(ev.from_tap(), base_ev.from_tap())
      assert_eq(ev.to_tap(), base_ev.to_tap())
      assert_eq(ev.direction(), base_ev.direction())
      b_events += 1
    }
  }
  assert_eq(a_events, 1)
  assert_true(b_events >= 3)
  assert_eq(b_events, base_b_events.length())
  // B 的动作次数、终档、停止状态与旧入口基线一致。
  assert_eq(life.taps()[1], baseline.taps()[1])
  assert_eq(life.operations()[1], baseline.operations()[1])
  assert_true(b_events == baseline.operations()[1])
  assert_eq(
    life.stop_status()[1].describe(),
    baseline.stop_status()[1].describe(),
  )
  assert_eq(life.stop_status()[1].describe(), "in compensation band")
  let ls = life.life_states()
  assert_eq(ls.length(), 2)
  assert_eq(ls[0].operations(), 1)
  assert_true(rt_near(ls[0].wear(), 1.0, 1.0e-12))
  assert_eq(ls[1].operations(), life.operations()[1])
  assert_true(rt_near(ls[1].wear(), life.operations()[1].to_double(), 1.0e-12))
}

///|
/// 带剖面 + 寿命入口：倍率为 1.0 的恒定剖面与恒定入口动作序列完全一致，
/// 但走满 horizon；倍率变化仍只缩放负荷，寿命终止后不再随剖面对带变化动作。
test "timed life with profile entry stops on rejection and runs to horizon" {
  let (net, topo, zone) = rt_simple_net()
  let spec = rt_spec("test", [0, 1, 2], 130.0, 0.0, 1.0)
  let flat = tp_profile(@dist.TimedLoadInterp::PiecewiseConstant, [(0.0, 1.0)])
  let const_run = match
    @dist.run_regcontrol_timed_with_life(
      net,
      topo,
      [spec],
      zone,
      1.0e-12,
      100,
      1.0,
      30.0,
      100,
      [tl_state(3, 100.0, 1.0)],
    ) {
    Ok(r) => r
    Err(e) => fail(e.describe())
  }
  let prof_run = match
    @dist.run_regcontrol_timed_with_profile_and_life(
      net,
      topo,
      [spec],
      zone,
      1.0e-12,
      100,
      1.0,
      30.0,
      100,
      [tl_state(3, 100.0, 1.0)],
      flat,
    ) {
    Ok(r) => r
    Err(e) => fail(e.describe())
  }
  assert_true(prof_run.life_enabled())
  assert_eq(prof_run.events().length(), 3)
  assert_eq(prof_run.taps()[0], 3)
  assert_eq(prof_run.operations()[0], 3)
  assert_true(prof_run.stop_status()[0] is LifeOperationBudgetExhausted)
  assert_true(prof_run.finished())
  assert_eq(prof_run.elapsed_ticks(), 30)
  assert_eq(prof_run.elapsed_seconds(), 30.0)
  assert_eq(prof_run.sweep_count(), 34)
  assert_eq(prof_run.life_rejections().length(), 1)
  assert_eq(prof_run.life_rejections()[0].tick(), 3)
  assert_eq(prof_run.life_rejections()[0].from_tap(), 3)
  assert_eq(prof_run.life_rejections()[0].to_tap(), 4)
  // 与恒定寿命入口逐事件一致，只是恒定入口在拒绝拍即结束。
  assert_eq(const_run.events().length(), 3)
  assert_eq(const_run.taps(), prof_run.taps())
  assert_eq(
    const_run.stop_status()[0].describe(),
    prof_run.stop_status()[0].describe(),
  )
  assert_eq(const_run.finished(), true)
  assert_eq(const_run.elapsed_ticks(), 3)
  assert_eq(const_run.sweep_count(), 4)
  for i, ev in prof_run.events() {
    let cev = const_run.events()[i]
    assert_eq(ev.tick(), cev.tick())
    assert_eq(ev.from_tap(), cev.from_tap())
    assert_eq(ev.to_tap(), cev.to_tap())
    assert_eq(ev.direction(), cev.direction())
  }
  let ls = prof_run.life_states()
  assert_eq(ls.length(), 1)
  assert_eq(ls[0].operations(), 3)

  // 非平凡分段常数剖面：0..10 s 倍率 1.15，10..20 s 倍率 0.85。
  // 寿命预算 2 次在 t=2 的到期动作被拒后终止；此后 t=10 的负荷变化不再动作。
  let before = net.node_at(1).s()
  let varied = tp_profile(@dist.TimedLoadInterp::PiecewiseConstant, [
    (0.0, 1.15),
    (10.0, 0.85),
  ])
  let varied_run = match
    @dist.run_regcontrol_timed_with_profile_and_life(
      net,
      topo,
      [rt_spec("test", [0, 1, 2], 122.0, 0.0, 1.0)],
      zone,
      1.0e-12,
      100,
      1.0,
      20.0,
      100,
      [tl_state(2, 100.0, 1.0)],
      varied,
    ) {
    Ok(r) => r
    Err(e) => fail(e.describe())
  }
  assert_eq(varied_run.events().length(), 2)
  assert_eq(varied_run.taps()[0], 2)
  assert_eq(varied_run.operations()[0], 2)
  assert_true(varied_run.stop_status()[0] is LifeOperationBudgetExhausted)
  assert_true(varied_run.finished())
  assert_eq(varied_run.elapsed_ticks(), 20)
  assert_eq(varied_run.sweep_count(), 23)
  let vreps = varied_run.life_rejections()
  assert_eq(vreps.length(), 1)
  assert_eq(vreps[0].tick(), 2)
  assert_eq(vreps[0].time_sec(), 2.0)
  assert_eq(vreps[0].from_tap(), 2)
  assert_eq(vreps[0].to_tap(), 3)
  assert_true(vreps[0].reason() is OperationBudgetExhausted)
  let vls = varied_run.life_states()
  assert_eq(vls[0].operations(), 2)
  assert_true(rt_near(vls[0].wear(), 2.0, 1.0e-12))
  // 输入网络未被剖面缩放 / 动作改写；末拍解网络负荷按末点倍率 0.85 缩放，
  // 变压器变比只由档位决定（倍率不作用于变压器 / 源阻抗等）。
  let after = net.node_at(1).s()
  assert_true(rt_near(after.a().re(), before.a().re(), 0.0))
  assert_true(rt_near(after.a().im(), before.a().im(), 0.0))
  assert_true(rt_near(after.b().re(), before.b().re(), 0.0))
  assert_true(rt_near(after.c().im(), before.c().im(), 0.0))
  let solved_net = varied_run.solved_network()
  let solved_s = solved_net.node_at(1).s()
  assert_true(rt_near(solved_s.a().re(), before.a().re() * 0.85, 1.0e-11))
  assert_true(rt_near(solved_s.a().im(), before.a().im() * 0.85, 1.0e-11))
  assert_true(
    rt_near(
      solved_net.edge_at(0).tx().ratio_of(0),
      1.0 + 2.0 * 0.00625,
      1.0e-12,
    ),
  )
}

///|
/// 显式寿命入口的参数校验：`life_states` 长度必须与 `specs` 一致，
/// 两个入口都返回含字段名与原因的结构化错误，不 panic。
test "timed life entries reject mismatched life state length" {
  let (net, topo, zone) = rt_simple_net()
  let spec = rt_spec("test", [0, 1, 2], 122.0, 0.0, 1.0)
  let flat = tp_profile(@dist.TimedLoadInterp::PiecewiseConstant, [(0.0, 1.0)])
  let empty = match
    @dist.run_regcontrol_timed_with_life(
      net,
      topo,
      [spec],
      zone,
      1.0e-12,
      100,
      1.0,
      10.0,
      100,
      [],
    ) {
    Ok(_) => fail("empty life_states must be rejected")
    Err(e) => e
  }
  assert_true(empty.describe().contains("life_states"))
  assert_true(empty.describe().contains("specs length"))
  let two = match
    @dist.run_regcontrol_timed_with_life(
      net,
      topo,
      [spec],
      zone,
      1.0e-12,
      100,
      1.0,
      10.0,
      100,
      [tl_state(1, 10.0, 1.0), tl_state(1, 10.0, 1.0)],
    ) {
    Ok(_) => fail("excess life_states must be rejected")
    Err(e) => e
  }
  assert_true(two.describe().contains("life_states"))
  assert_true(two.describe().contains("specs length"))
  let prof_empty = match
    @dist.run_regcontrol_timed_with_profile_and_life(
      net,
      topo,
      [spec],
      zone,
      1.0e-12,
      100,
      1.0,
      10.0,
      100,
      [],
      flat,
    ) {
    Ok(_) => fail("profile entry empty life_states must be rejected")
    Err(e) => e
  }
  assert_true(prof_empty.describe().contains("life_states"))
  assert_true(prof_empty.describe().contains("specs length"))
  let prof_two = match
    @dist.run_regcontrol_timed_with_profile_and_life(
      net,
      topo,
      [spec],
      zone,
      1.0e-12,
      100,
      1.0,
      10.0,
      100,
      [tl_state(1, 10.0, 1.0), tl_state(1, 10.0, 1.0)],
      flat,
    ) {
    Ok(_) => fail("profile entry excess life_states must be rejected")
    Err(e) => e
  }
  assert_true(prof_two.describe().contains("life_states"))
}

///|
/// 预算充足时新入口的结果（事件 / 档位 / 停止原因 / elapsed / sweeps）与
/// 旧入口完全一致（恒定与带剖面两入口），旧入口新增字段保持 false / [] / []。
test "timed life with sufficient budget matches old entries" {
  let (net, topo, zone) = rt_simple_net()
  let spec = rt_spec("test", [0, 1, 2], 130.0, 0.0, 1.0)
  let old = match
    @dist.run_regcontrol_timed(
      net,
      topo,
      [spec],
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
  let new_run = match
    @dist.run_regcontrol_timed_with_life(
      net,
      topo,
      [spec],
      zone,
      1.0e-12,
      100,
      1.0,
      20.0,
      2,
      [tl_state(100, 1000.0, 1.0)],
    ) {
    Ok(r) => r
    Err(e) => fail(e.describe())
  }
  assert_true(!old.life_enabled())
  assert_eq(old.life_states().length(), 0)
  assert_eq(old.life_rejections().length(), 0)
  assert_eq(old.events().length(), 2)
  assert_eq(old.operations()[0], 2)
  assert_true(old.stop_status()[0] is OperationLimitReached)
  assert_eq(new_run.events().length(), old.events().length())
  for i, ev in old.events() {
    let nev = new_run.events()[i]
    assert_eq(nev.tick(), ev.tick())
    assert_eq(nev.from_tap(), ev.from_tap())
    assert_eq(nev.to_tap(), ev.to_tap())
    assert_eq(nev.direction(), ev.direction())
    assert_eq(nev.controller_name(), ev.controller_name())
  }
  assert_eq(new_run.taps(), old.taps())
  assert_eq(new_run.operations(), old.operations())
  assert_eq(new_run.elapsed_ticks(), old.elapsed_ticks())
  assert_eq(new_run.sweep_count(), old.sweep_count())
  assert_true(new_run.stop_status()[0] is OperationLimitReached)
  assert_eq(
    new_run.stop_status()[0].describe(),
    old.stop_status()[0].describe(),
  )
  assert_true(new_run.life_enabled())
  assert_eq(new_run.life_rejections().length(), 0)
  assert_eq(new_run.life_states()[0].operations(), 2)
  assert_true(rt_near(new_run.life_states()[0].wear(), 2.0, 1.0e-12))

  // 带剖面旧入口 vs 预算充足的新入口。
  let profile = tp_profile(@dist.TimedLoadInterp::PiecewiseConstant, [
    (0.0, 1.15),
    (10.0, 0.85),
  ])
  let p_spec = rt_spec("test", [0, 1, 2], 122.0, 0.0, 1.0)
  let old_prof = match
    @dist.run_regcontrol_timed_with_profile(
      net,
      topo,
      [p_spec],
      zone,
      1.0e-12,
      100,
      1.0,
      20.0,
      100,
      profile,
    ) {
    Ok(r) => r
    Err(e) => fail(e.describe())
  }
  let new_prof = match
    @dist.run_regcontrol_timed_with_profile_and_life(
      net,
      topo,
      [p_spec],
      zone,
      1.0e-12,
      100,
      1.0,
      20.0,
      100,
      [tl_state(100, 1000.0, 1.0)],
      profile,
    ) {
    Ok(r) => r
    Err(e) => fail(e.describe())
  }
  assert_true(!old_prof.life_enabled())
  assert_eq(old_prof.life_states().length(), 0)
  assert_eq(old_prof.life_rejections().length(), 0)
  assert_true(old_prof.events().length() >= 3)
  assert_eq(new_prof.events().length(), old_prof.events().length())
  for i, ev in old_prof.events() {
    let nev = new_prof.events()[i]
    assert_eq(nev.tick(), ev.tick())
    assert_eq(nev.from_tap(), ev.from_tap())
    assert_eq(nev.to_tap(), ev.to_tap())
    assert_eq(nev.direction(), ev.direction())
  }
  assert_eq(new_prof.taps(), old_prof.taps())
  assert_eq(new_prof.operations(), old_prof.operations())
  assert_eq(new_prof.elapsed_ticks(), old_prof.elapsed_ticks())
  assert_eq(new_prof.sweep_count(), old_prof.sweep_count())
  assert_eq(
    new_prof.stop_status().map(s => s.describe()),
    old_prof.stop_status().map(s => s.describe()),
  )
  assert_eq(
    new_prof.stop_status()[0].describe(),
    old_prof.stop_status()[0].describe(),
  )
  assert_true(new_prof.life_enabled())
  assert_eq(new_prof.life_rejections().length(), 0)
  assert_eq(new_prof.life_states()[0].operations(), new_prof.operations()[0])
}

///|
/// IEEE 34 Mod 2：只给 creg1a 3 次寿命预算，其余控制器预算充足；creg1a 恰好
/// 3 个事件（终档 3）后在第 4 次到期动作被拒并终止，其余控制器继续并在
/// horizon 内进入正常终止状态，寿命状态按控制器独立记录。
test "timed life IEEE 34 explicit entry bounds creg1a only" {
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
  let life = [
    tl_state(3, 100.0, 1.0),
    tl_state(100, 1000.0, 1.0),
    tl_state(100, 1000.0, 1.0),
    tl_state(100, 1000.0, 1.0),
    tl_state(100, 1000.0, 1.0),
    tl_state(100, 1000.0, 1.0),
  ]
  let run = match
    @dist.run_regcontrol_timed_with_life(
      net, topo, specs, zone, 1.0e-10, 300, 1.0, 120.0, 100, life,
    ) {
    Ok(r) => r
    Err(e) => fail(e.describe())
  }
  assert_true(run.life_enabled())
  assert_true(run.finished())
  assert_eq(run.taps()[0], 3)
  assert_eq(run.operations()[0], 3)
  assert_true(run.stop_status()[0] is LifeOperationBudgetExhausted)
  let mut creg1a_events = 0
  let creg1a_ticks : Array[Int32] = []
  let counts : Array[Int32] = [0, 0, 0, 0, 0, 0]
  for ev in run.events() {
    counts[ev.controller_index()] += 1
    if ev.controller_name() == "creg1a" {
      creg1a_events += 1
      creg1a_ticks.push(ev.tick())
    }
  }
  assert_eq(creg1a_events, 3)
  assert_eq(creg1a_ticks.length(), 3)
  assert_true(creg1a_ticks[0] < creg1a_ticks[1])
  assert_true(creg1a_ticks[1] < creg1a_ticks[2])
  for i in 0..<6 {
    assert_eq(counts[i], run.operations()[i])
  }
  let reps = run.life_rejections()
  assert_eq(reps.length(), 1)
  assert_eq(reps[0].controller_index(), 0)
  assert_eq(reps[0].controller_name(), "creg1a")
  assert_eq(reps[0].from_tap(), 3)
  assert_eq(reps[0].to_tap(), 4)
  assert_true(reps[0].reason() is OperationBudgetExhausted)
  assert_eq(reps[0].tick(), 21)
  assert_eq(reps[0].time_sec(), 21.0)
  assert_true(reps[0].tick() > creg1a_ticks[2])
  let ls = run.life_states()
  assert_eq(ls.length(), 6)
  assert_eq(ls[0].operations(), 3)
  assert_true(rt_near(ls[0].wear(), 3.0, 1.0e-12))
  for i in 1..<6 {
    assert_eq(ls[i].operations(), run.operations()[i])
    assert_true(rt_near(ls[i].wear(), run.operations()[i].to_double(), 1.0e-12))
    // 其余控制器未触达寿命预算，停止原因不是 life 变体。
    assert_true(!(run.stop_status()[i] is LifeOperationBudgetExhausted))
    assert_true(!(run.stop_status()[i] is LifeWearBudgetExhausted))
    assert_true(run.operations()[i] > 0)
  }
}

///|
/// 旧入口回归锁定：IEEE 34 定时闭环 60 事件 / 终态 13/5/5/12/13/12 /
/// elapsed_ticks=67 / sweeps=29 不变，且新增寿命字段为 false / [] / []。
test "timed regcontrol old entries keep life fields empty" {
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
  assert_eq(run.taps(), [13, 5, 5, 12, 13, 12])
  assert_eq(run.elapsed_ticks(), 67)
  assert_eq(run.sweep_count(), 29)
  assert_true(!run.life_enabled())
  assert_eq(run.life_states().length(), 0)
  assert_eq(run.life_rejections().length(), 0)
  let (snet, stopo, szone) = rt_simple_net()
  let flat = tp_profile(@dist.TimedLoadInterp::PiecewiseConstant, [(0.0, 1.0)])
  let prof = match
    @dist.run_regcontrol_timed_with_profile(
      snet,
      stopo,
      [rt_spec("test", [0, 1, 2], 130.0, 0.0, 1.0)],
      szone,
      1.0e-12,
      100,
      1.0,
      30.0,
      100,
      flat,
    ) {
    Ok(r) => r
    Err(e) => fail(e.describe())
  }
  assert_eq(prof.elapsed_ticks(), 30)
  assert_true(!prof.life_enabled())
  assert_eq(prof.life_states().length(), 0)
  assert_eq(prof.life_rejections().length(), 0)
}
