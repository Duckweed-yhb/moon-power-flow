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

// 隔离折算口径：PT=1、CT 变比 1、R/X=0，补偿点电压模长 = 122·V_pu；
// 目标/死区在二次侧伏特录入。一次侧基准仅为把 pu 折成伏特，取值自洽即可。

///|
const V_NOM_LN : Double = 122.0

///|
const S_BASE_KVA : Double = 0.122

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
  match
    @dist.run_ldc(
      net,
      topo,
      comp,
      2,
      0.02,
      V_NOM_LN,
      S_BASE_KVA,
      1.0e-12,
      100,
      12,
    ) {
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
  match
    @dist.run_ldc(
      net,
      topo,
      comp,
      2,
      0.02,
      V_NOM_LN,
      S_BASE_KVA,
      1.0e-12,
      100,
      12,
    ) {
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
  match
    @dist.run_ldc(
      net,
      topo,
      comp,
      2,
      0.02,
      V_NOM_LN,
      S_BASE_KVA,
      1.0e-12,
      100,
      12,
    ) {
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
    @dist.run_ldc(
      heavy,
      heavy_topo,
      top,
      2,
      0.02,
      V_NOM_LN,
      S_BASE_KVA,
      1.0e-12,
      100,
      12,
    ) {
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
    @dist.run_ldc(
      light,
      light_topo,
      bot,
      2,
      0.02,
      V_NOM_LN,
      S_BASE_KVA,
      1.0e-12,
      100,
      12,
    ) {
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
  match
    @dist.run_ldc(
      net,
      topo,
      comp,
      2,
      0.02,
      V_NOM_LN,
      S_BASE_KVA,
      1.0e-12,
      100,
      0,
    ) {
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
    @dist.run_ldc(
      plain,
      plain_topo,
      comp,
      2,
      0.02,
      V_NOM_LN,
      S_BASE_KVA,
      1.0e-12,
      100,
      5,
    ) {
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
      V_NOM_LN,
      S_BASE_KVA,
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
    @dist.run_ldc(net, topo, comp, 2, 0.02, 2400.0, 1666.7, 1.0e-12, 100, 12) {
    Ok(run) => {
      assert_true(run.result().voltages().length() == 2)
      for p in run.result().voltages() {
        assert_true(p.max_abs() > 0.0 && p.max_abs() < 10.0)
      }
    }
    Err(e) => fail(e.describe())
  }
}
