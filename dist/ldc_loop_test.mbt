///|
/// LDC 闭环驱动测试：升 / 降 / 进带即停、零动作、限位即停、动作额度上限、
/// 控制输入结构化报错。
///
/// 闭环机理（防抖、重收敛、限位）由本文件覆盖；补偿折算与 PT/CT 基准口径已在
/// `ldc_test.mbt` 覆盖，这里不重复。

///|
/// 重负荷变压器馈线：1 → 2 为变压器，节点 2 挂较重平衡三相负荷。
fn ldc_heavy_net() -> @dist.DistNet raise {
  let zt = @model.cx(0.03, 0.05)
  let z3 = @dist.z3_diag(zt, zt, zt)
  let tx = match @dist.TxSpec::new(1.0, z3) {
    Ok(t) => t
    Err(e) => fail(e)
  }
  let s = @model.cx(0.28, 0.09)
  @dist.DistNet::make(
    [
      @dist.DistNode::make(1, @dist.Phasor::zero()),
      @dist.DistNode::make(2, @dist.Phasor::uniform(s)),
    ],
    [@dist.DistEdge::make_tx(1, 2, tx)],
    1,
    @dist.Phasor::balanced(1.0, 0.0),
  )
}

///|
/// 轻负荷变压器馈线：负荷很轻，副边电压接近甚至偏高。
fn ldc_light_net() -> @dist.DistNet raise {
  let zt = @model.cx(0.03, 0.05)
  let z3 = @dist.z3_diag(zt, zt, zt)
  let tx = match @dist.TxSpec::new(1.0, z3) {
    Ok(t) => t
    Err(e) => fail(e)
  }
  let s = @model.cx(0.04, 0.01)
  @dist.DistNet::make(
    [
      @dist.DistNode::make(1, @dist.Phasor::zero()),
      @dist.DistNode::make(2, @dist.Phasor::uniform(s)),
    ],
    [@dist.DistEdge::make_tx(1, 2, tx)],
    1,
    @dist.Phasor::balanced(1.0, 0.0),
  )
}

// 隔离折算口径：PT=1、CT 一次额定=1 A、R/X=0，补偿点电压模长 = 122·V_pu；
// 目标/死区在二次侧伏特录入。这里用一个合成 `ZoneBase` 把 pu 折成伏特/安培，
// 要求 phase_voltage_kv = 0.122、current_base_a = 1.0：
//   v_kv = 0.122·√3，current_base_a = s_kva/(√3·v_kv) = 1 ⇒ s_kva = √3·v_kv = 3×0.122。

///|
fn ldc_zone() -> @dist.ZoneBase raise {
  let root3 = 3.0.sqrt()
  match @dist.ZoneBase::new(0.122 * root3, 3.0 * 0.122) {
    Ok(z) => z
    Err(e) => fail(e)
  }
}

///|
fn plain_comp(
  tap : Int32,
  v_reg : Double,
  band : Double,
) -> @dist.LdcCompensator raise {
  match
    @dist.LdcCompensator::new(
      1.0, 1.0, 1.0, 0.0, 0.0, v_reg, band, tap, -16, 16,
    ) {
    Ok(c) => c
    Err(e) => fail(e)
  }
}

///|
fn topo_of(net : @dist.DistNet) -> @dist.Topology raise {
  match @dist.build_topology(net) {
    Ok(t) => t
    Err(e) => fail(e.describe())
  }
}

///|
/// 欠压一次升档后进入死区即停：0 档补偿点 120.40 V（<121），升一档到 1 档
/// 122.87 V（在 [121, 123] 内）；求解 2 次、动作 1 次。
test "ldc loop raises once into band on a heavy feeder" {
  let net = ldc_heavy_net()
  let topo = topo_of(net)
  let comp = plain_comp(0, 122.0, 2.0)
  match @dist.run_ldc(net, topo, comp, 2, 0.02, ldc_zone(), 1.0e-12, 100, 12) {
    Ok(run) => {
      assert_eq(run.compensator().tap(), 1)
      assert_eq(run.moves_count(), 1)
      assert_eq(run.sweep_count(), 2)
      assert_true(run.reached_band())
      match run.stopped() {
        @dist.InBand => ()
        s => fail("expected InBand, got " + s.describe())
      }
      let moves = run.moves()
      assert_eq(moves.length(), 2)
      assert_eq(moves[0].0, 0)
      assert_eq(moves[1].0, 1)
      assert_true(moves[0].1 < 121.0)
      assert_true(moves[1].1 >= 121.0 && moves[1].1 <= 123.0)
    }
    Err(e) => fail(e.describe())
  }
}

///|
/// 过压降档后进入死区即停：0 档 121.79 V（>118），连降两档到 -2 档 116.90 V
/// （在 [114, 118] 内）；求解 3 次、动作 2 次。
test "ldc loop lowers into band on a light feeder" {
  let net = ldc_light_net()
  let topo = topo_of(net)
  let comp = plain_comp(0, 116.0, 2.0)
  match @dist.run_ldc(net, topo, comp, 2, 0.02, ldc_zone(), 1.0e-12, 100, 12) {
    Ok(run) => {
      assert_eq(run.compensator().tap(), -2)
      assert_eq(run.moves_count(), 2)
      assert_eq(run.sweep_count(), 3)
      assert_true(run.reached_band())
      match run.stopped() {
        @dist.InBand => ()
        s => fail("expected InBand, got " + s.describe())
      }
      let moves = run.moves()
      assert_eq(moves.length(), 3)
      assert_true(moves[0].1 > 118.0)
      assert_true(
        moves[moves.length() - 1].1 >= 114.0 &&
        moves[moves.length() - 1].1 <= 118.0,
      )
    }
    Err(e) => fail(e.describe())
  }
}

///|
/// 死区内零动作：首解已在带内，不产生任何调档，只求解一次。
test "ldc loop takes zero action inside band" {
  let net = ldc_heavy_net()
  let topo = topo_of(net)
  let comp = plain_comp(0, 120.4, 1.0)
  match @dist.run_ldc(net, topo, comp, 2, 0.02, ldc_zone(), 1.0e-12, 100, 12) {
    Ok(run) => {
      assert_eq(run.compensator().tap(), 0)
      assert_eq(run.moves_count(), 0)
      assert_eq(run.sweep_count(), 1)
      assert_true(run.reached_band())
      assert_eq(run.moves().length(), 1)
    }
    Err(e) => fail(e.describe())
  }
}

///|
/// 顶到上下限就停：限位状态不再计入动作次数，档位保持不变。
test "ldc loop stops at limits without counting a move" {
  let heavy = ldc_heavy_net()
  let heavy_topo = topo_of(heavy)
  // 已在上限仍欠压（目标 170 V，最乐观档位也够不到）→ AtUpperLimit，不动作。
  let top = plain_comp(16, 170.0, 2.0)
  match
    @dist.run_ldc(heavy, heavy_topo, top, 2, 0.02, ldc_zone(), 1.0e-12, 100, 12) {
    Ok(run) => {
      assert_eq(run.compensator().tap(), 16)
      assert_eq(run.moves_count(), 0)
      assert_eq(run.sweep_count(), 1)
      match run.stopped() {
        @dist.AtUpperLimit => ()
        s => fail("expected AtUpperLimit, got " + s.describe())
      }
    }
    Err(e) => fail(e.describe())
  }
  // 已在下限仍过压 → AtLowerLimit，不动作。
  let light = ldc_light_net()
  let light_topo = topo_of(light)
  let bot = plain_comp(-16, 80.0, 2.0)
  match
    @dist.run_ldc(light, light_topo, bot, 2, 0.02, ldc_zone(), 1.0e-12, 100, 12) {
    Ok(run) => {
      assert_eq(run.compensator().tap(), -16)
      assert_eq(run.moves_count(), 0)
      assert_eq(run.sweep_count(), 1)
      match run.stopped() {
        @dist.AtLowerLimit => ()
        s => fail("expected AtLowerLimit, got " + s.describe())
      }
    }
    Err(e) => fail(e.describe())
  }
}

///|
/// 动作额度用尽：只解一次就判出方向，但没有额度改档，终态保留该方向且不入带。
test "ldc loop exhausts the move budget with an explicit terminal state" {
  let net = ldc_heavy_net()
  let topo = topo_of(net)
  let comp = plain_comp(0, 122.0, 2.0)
  match @dist.run_ldc(net, topo, comp, 2, 0.02, ldc_zone(), 1.0e-12, 100, 0) {
    Ok(run) => {
      assert_eq(run.compensator().tap(), 0)
      assert_eq(run.moves_count(), 0)
      assert_eq(run.sweep_count(), 1)
      assert_true(!run.reached_band())
      match run.stopped() {
        @dist.RaiseTap => ()
        s => fail("expected RaiseTap after budget ran out, got " + s.describe())
      }
    }
    Err(e) => fail(e.describe())
  }
}

///|
/// 控制输入结构化报错：普通线路不是调节器支路；受控节点不存在。不 panic。
test "ldc loop rejects a plain-line feeder and a missing node" {
  let z = @model.cx(0.01, 0.02)
  let z3 = @dist.z3_diag(z, z, z)
  let plain = @dist.DistNet::make(
    [
      @dist.DistNode::make(1, @dist.Phasor::zero()),
      @dist.DistNode::make(2, @dist.Phasor::uniform(@model.cx(0.1, 0.03))),
    ],
    [@dist.DistEdge::make(1, 2, z3)],
    1,
    @dist.Phasor::balanced(1.0, 0.0),
  )
  let plain_topo = topo_of(plain)
  let comp = plain_comp(0, 122.0, 2.0)
  match
    @dist.run_ldc(plain, plain_topo, comp, 2, 0.02, ldc_zone(), 1.0e-12, 100, 5) {
    Ok(_) => fail("plain line must be rejected by the LDC driver")
    Err(e) =>
      match e {
        @dist.LdcLoopErr::Control(_) => ()
        _ => fail("expected a control error")
      }
  }
  let missing = plain_comp(0, 122.0, 2.0)
  match
    @dist.run_ldc(
      plain,
      plain_topo,
      missing,
      99,
      0.02,
      ldc_zone(),
      1.0e-12,
      100,
      5,
    ) {
    Ok(_) => fail("missing node must be rejected")
    Err(e) =>
      match e {
        @dist.LdcLoopErr::Control(_) => ()
        _ => fail("expected a control error")
      }
  }
}

///|
/// 台账参数补偿器（含 R=3/X=9、PT=20、CT=700/5）能穿过闭环跑通一次，
/// 电压电流有限；不承诺与 OpenDSS RegControl 变体一致（见 VERIFICATION）。
test "official-parameter compensator runs through the loop" {
  let net = ldc_heavy_net()
  let topo = topo_of(net)
  let comp = match @dist.LdcCompensator::ieee13_regulator(0) {
    Ok(c) => c
    Err(e) => fail(e)
  }
  match
    @dist.run_ldc(
      net,
      topo,
      comp,
      2,
      0.02,
      @dist.ieee13_primary_zone(),
      1.0e-12,
      100,
      12,
    ) {
    Ok(run) => {
      assert_true(run.result().voltages().length() == 2)
      for p in run.result().voltages() {
        assert_true(p.max_abs() > 0.0 && p.max_abs() < 10.0)
      }
    }
    Err(e) => fail(e.describe())
  }
}

// ---------- 分相独立档位 ----------

///|
/// 三相负荷明显不平衡的变压器馈线：a 最重、c 中等、b 很轻，用来验证三相档位
/// 可以停在**不同**位置。
fn ldc_unbalanced_net() -> @dist.DistNet raise {
  let zt = @model.cx(0.03, 0.05)
  let z3 = @dist.z3_diag(zt, zt, zt)
  let tx = match @dist.TxSpec::new(1.0, z3) {
    Ok(t) => t
    Err(e) => fail(e)
  }
  let load = @dist.phasor(
    @model.cx(0.85, 0.25),
    @model.cx(0.02, 0.005),
    @model.cx(0.30, 0.09),
  )
  @dist.DistNet::make(
    [
      @dist.DistNode::make(1, @dist.Phasor::zero()),
      @dist.DistNode::make(2, load),
    ],
    [@dist.DistEdge::make_tx(1, 2, tx)],
    1,
    @dist.Phasor::balanced(1.0, 0.0),
  )
}

///|
/// 分相独立：不平衡负荷下三相停在不同档位，各自都在带内。这是本轮从「三相共用
/// 一档」改成「每相一档」之后的直接断言——旧实现只能给出一个 tap。
test "per-phase taps settle independently on an unbalanced feeder" {
  let net = ldc_unbalanced_net()
  let topo = topo_of(net)
  let comps : Array[@dist.LdcCompensator] = [
    plain_comp(0, 122.0, 2.0),
    plain_comp(0, 122.0, 2.0),
    plain_comp(0, 122.0, 2.0),
  ]
  match
    @dist.run_ldc_phases(
      net,
      topo,
      comps,
      2,
      0.02,
      ldc_zone(),
      1.0e-12,
      100,
      16,
    ) {
    Ok(run) => {
      let (ta, tb, tc) = run.taps()
      // 负荷越重、需要的补偿越多：a > c > b，三相档位互不相同。
      assert_true(ta > tc)
      assert_true(tc > tb)
      assert_true(run.reached_band())
      let band = run.in_band()
      assert_true(band[0] && band[1] && band[2])
      // 逐相动作次数与逐相档位增量一致（初始都是 0 档）。
      let per = run.moves_per_phase()
      assert_eq(per[0], ta)
      assert_eq(per[1], tb)
      assert_eq(per[2], tc)
      assert_eq(run.moves_count(), per[0] + per[1] + per[2])
      // 分相档位确实落到了求解器的变压器支路上。
      let edge = run.solved_network().edge_at(0)
      match edge.tx().phase_ratio() {
        Some(r) =>
          assert_true(
            (r.a().re() - (1.0 + ta.to_double() * 0.02)).abs() < 1.0e-12,
          )
        None => fail("per-phase ratios must reach the solver")
      }
    }
    Err(e) => fail(e.describe())
  }
}

///|
/// 一相顶到限位不拖住其它相：a 相目标 200 V（无论如何达不到 → 上限即停），
/// b/c 照常调档。这是「每相 tap 独立且互不干扰」的第二个断言。
test "a phase at its limit does not block the other phases" {
  let net = ldc_heavy_net()
  let topo = topo_of(net)
  let comps : Array[@dist.LdcCompensator] = [
    plain_comp(16, 200.0, 2.0),
    plain_comp(0, 122.0, 2.0),
    plain_comp(0, 122.0, 2.0),
  ]
  match
    @dist.run_ldc_phases(
      net,
      topo,
      comps,
      2,
      0.02,
      ldc_zone(),
      1.0e-12,
      100,
      16,
    ) {
    Ok(run) => {
      let (ta, tb, tc) = run.taps()
      assert_eq(ta, 16)
      assert_true(tb > 0)
      assert_true(tc > 0)
      let per = run.moves_per_phase()
      assert_eq(per[0], 0)
      assert_true(per[1] > 0 && per[2] > 0)
      let stopped = run.stopped()
      match stopped[0] {
        @dist.AtUpperLimit => ()
        s => fail("expected AtUpperLimit on phase a, got " + s.describe())
      }
    }
    Err(e) => fail(e.describe())
  }
}

///|
/// 真实 IEEE 13 调压器剖面上的可复现停位：台账参数（R=3 V、X=9 V、PT=20、
/// CTPrim=700、VReg=122、Band=2），步进 5/8%，基准取 `ieee13_primary_zone()`。
/// 本机实测停位 a=+8、b=+5、c=+7，三相都入带，9 次求解。这条断言把停位与
/// 收敛次数钉住：以后谁改了折算口径或判据，这里会先响。
test "ldc settles at a reproducible stop on the ieee13 regulator profile" {
  let net = @dist.case_ieee13_reg_profile(1.0)
  let topo = topo_of(net)
  let c = match @dist.LdcCompensator::ieee13_regulator(0) {
    Ok(x) => x
    Err(e) => fail(e)
  }
  let comps : Array[@dist.LdcCompensator] = [c, c, c]
  match
    @dist.run_ldc_phases(
      net,
      topo,
      comps,
      1,
      0.00625,
      @dist.ieee13_primary_zone(),
      1.0e-12,
      200,
      16,
    ) {
    Ok(run) => {
      let (ta, tb, tc) = run.taps()
      assert_eq(ta, 8)
      assert_eq(tb, 5)
      assert_eq(tc, 7)
      assert_true(run.reached_band())
      assert_eq(run.sweep_count(), 9)
      let (va, vb, vc) = run.v_comp()
      for v in [va, vb, vc] {
        assert_true(v >= 121.0 && v <= 123.0)
      }
    }
    Err(e) => fail(e.describe())
  }
}

// ---------- 动作延时、最小间隔、双向判据 ----------

///|
/// 动作延时只推迟动作，不改变停位：delay_ticks=2 时头两拍只累计不动作，第三拍才动，
/// 停位与 delay=0 完全一致，求解次数从 2 变成 4。
test "delay postpones the first move but keeps the stop" {
  let net = ldc_heavy_net()
  let topo = topo_of(net)
  let fast = match
    @dist.run_ldc(
      net,
      topo,
      plain_comp(0, 122.0, 2.0),
      2,
      0.02,
      ldc_zone(),
      1.0e-12,
      100,
      16,
    ) {
    Ok(r) => r
    Err(e) => fail(e.describe())
  }
  let slow = match
    @dist.run_ldc(
      net,
      topo,
      plain_comp(0, 122.0, 2.0),
      2,
      0.02,
      ldc_zone(),
      1.0e-12,
      100,
      16,
      delay_ticks=2,
    ) {
    Ok(r) => r
    Err(e) => fail(e.describe())
  }
  // 停位一致、入带一致
  assert_eq(slow.compensator().tap(), fast.compensator().tap())
  assert_true(slow.reached_band())
  // 延时把两次求解变成四次：tick0/tick1 只累计，tick2 动作，tick3 复核入带
  assert_eq(fast.sweep_count(), 2)
  assert_eq(slow.sweep_count(), 4)
  assert_eq(slow.moves_count(), 1)
}

///|
/// 最小动作间隔：同一相两次动作之间至少隔 min_interval_ticks 拍。这条用例需要连降
/// 两档，min_interval_ticks=2 时第二档必须等到第 3 拍，求解次数 3 → 4、停位不变。
test "min interval spaces consecutive moves but keeps the stop" {
  let net = ldc_light_net()
  let topo = topo_of(net)
  let fast = match
    @dist.run_ldc(
      net,
      topo,
      plain_comp(0, 116.0, 2.0),
      2,
      0.02,
      ldc_zone(),
      1.0e-12,
      100,
      16,
    ) {
    Ok(r) => r
    Err(e) => fail(e.describe())
  }
  let spaced = match
    @dist.run_ldc(
      net,
      topo,
      plain_comp(0, 116.0, 2.0),
      2,
      0.02,
      ldc_zone(),
      1.0e-12,
      100,
      16,
      min_interval_ticks=2,
    ) {
    Ok(r) => r
    Err(e) => fail(e.describe())
  }
  assert_eq(spaced.compensator().tap(), fast.compensator().tap())
  assert_eq(fast.compensator().tap(), -2)
  assert_eq(fast.sweep_count(), 3)
  assert_eq(spaced.sweep_count(), 4)
  assert_eq(spaced.moves_count(), 2)
  // 轨迹里两次动作分别发生在第 0 拍和第 2 拍：档位序列 0, -1, -1, -2
  let taps : Array[Int32] = []
  let trace = spaced.moves()
  for m in trace {
    taps.push(m.0)
  }
  assert_eq(taps, [0, -1, -1, -2])
}

///|
/// 双向判据：调节器支路复功率为负（功率倒送）时用反向目标 / 死区。
/// 同一张「下游有电源」的网，正向目标会降档，反向目标（126 V ± 1）判定在带内、
/// 不动作。
fn ldc_reverse_net() -> @dist.DistNet raise {
  let zt = @model.cx(0.03, 0.05)
  let z3 = @dist.z3_diag(zt, zt, zt)
  let tx = match @dist.TxSpec::new(1.0, z3) {
    Ok(t) => t
    Err(e) => fail(e)
  }
  // 负负荷 = 下游电源：功率由 2 倒送到 1
  let s = @model.cx(-1.0, -0.3)
  @dist.DistNet::make(
    [
      @dist.DistNode::make(1, @dist.Phasor::zero()),
      @dist.DistNode::make(2, @dist.Phasor::uniform(s)),
    ],
    [@dist.DistEdge::make_tx(1, 2, tx)],
    1,
    @dist.Phasor::balanced(1.0, 0.0),
  )
}

///|
test "reverse power flow switches to the reverse band" {
  let net = ldc_reverse_net()
  let topo = topo_of(net)
  let zone = ldc_zone()
  // 先量出这组反送工况下 PT 二次侧的补偿点电压（R=0 时 V_comp = V_pt），再用它搭
  // 两组目标：正向目标比它高 4 V（必然升档），反向目标等于它（必然在带内）。
  let probe = plain_comp(0, 122.0, 2.0)
  let solved = match @dist.sweep(net, topo, 1.0e-12, 100) {
    Ok(x) => x
    Err(e) => fail(e.describe())
  }
  let v_pu = solved.voltages()[1].a()
  let v_pt = @model.cx_abs(probe.pt_voltage_zone(v_pu, zone))
  // 方向确实被判为倒送（支路复功率实部为负）
  assert_true(@dist.power_flows_reverse(v_pu, solved.branch_currents()[0].a()))

  // 正向目标 = 实测电压 + 4 V、死区 2 → 欠压升档
  let forward = match
    @dist.run_ldc(
      net,
      topo,
      plain_comp(0, v_pt + 4.0, 2.0),
      2,
      0.02,
      zone,
      1.0e-12,
      100,
      4,
    ) {
    Ok(r) => r
    Err(e) => fail(e.describe())
  }
  assert_true(forward.moves_count() > 0)
  assert_true(forward.compensator().tap() > 0)

  // 反向目标 = 实测电压、死区 2 → 在带内不动。若方向判断失效（仍按正向目标
  // v_pt+4 判），这里会升档，所以「0 次动作」正是方向切换的判据。
  let comp = match plain_comp(0, v_pt + 4.0, 2.0).with_reverse(v_pt, 2.0) {
    Ok(c) => c
    Err(e) => fail(e)
  }
  let reverse = match
    @dist.run_ldc(net, topo, comp, 2, 0.02, zone, 1.0e-12, 100, 4) {
    Ok(r) => r
    Err(e) => fail(e.describe())
  }
  assert_eq(reverse.moves_count(), 0)
  assert_eq(reverse.compensator().tap(), 0)
}

///|
test "per-phase reverse flag is reported" {
  let net = ldc_reverse_net()
  let topo = topo_of(net)
  let comps : Array[@dist.LdcCompensator] = [
    plain_comp(0, 122.0, 2.0),
    plain_comp(0, 122.0, 2.0),
    plain_comp(0, 122.0, 2.0),
  ]
  match
    @dist.run_ldc_phases(net, topo, comps, 2, 0.02, ldc_zone(), 1.0e-12, 100, 4) {
    Ok(run) => {
      let rev = run.reverse()
      assert_true(rev[0] && rev[1] && rev[2])
    }
    Err(e) => fail(e.describe())
  }
}

///|
test "negative delay or interval is rejected" {
  let net = ldc_heavy_net()
  let topo = topo_of(net)
  let comps : Array[@dist.LdcCompensator] = [
    plain_comp(0, 122.0, 2.0),
    plain_comp(0, 122.0, 2.0),
    plain_comp(0, 122.0, 2.0),
  ]
  match
    @dist.run_ldc_phases(
      net,
      topo,
      comps,
      2,
      0.02,
      ldc_zone(),
      1.0e-12,
      100,
      16,
      delay_ticks=-1,
    ) {
    Ok(_) => fail("negative delay_ticks must be rejected")
    Err(e) => assert_true(e.describe().contains("delay_ticks"))
  }
  match
    @dist.run_ldc_phases(
      net,
      topo,
      comps,
      2,
      0.02,
      ldc_zone(),
      1.0e-12,
      100,
      16,
      min_interval_ticks=-1,
    ) {
    Ok(_) => fail("negative min_interval_ticks must be rejected")
    Err(e) => assert_true(e.describe().contains("min_interval_ticks"))
  }
}
