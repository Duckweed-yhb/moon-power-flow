///|
/// 三角（delta）接法负荷单测。
///
/// 口径：三角支路复功率 S_ab / S_bc / S_ca 取用为正，p.u. 每相基准；
/// 支路电流 I_xy = conj(S_xy) / conj(V_xy)，线注入
/// I_a = I_ab − I_ca、I_b = I_bc − I_ab、I_c = I_ca − I_bc。
///
/// 解析期望直接由根母线平衡相量手算，与迭代求解是两条独立路径；不平衡 /
/// 单相缺失用极小线路阻抗（压降可忽略），使端电压近似等于根电压。
fn delta_net(
  z : @model.Cx,
  wye : @dist.Phasor,
  sd : @dist.Phasor,
) -> @dist.DistNet {
  let z3 = @dist.z3_diag(z, z, z)
  let node2 = @dist.DistNode::make_with_delta(2, wye, sd)
  @dist.DistNet::make(
    [@dist.DistNode::make(1, @dist.Phasor::zero()), node2],
    [@dist.DistEdge::make(1, 2, z3)],
    1,
    @dist.Phasor::balanced(1.0, 0.0),
  )
}

///|
fn solve(net : @dist.DistNet) -> @dist.SweepOk raise {
  let topo = match @dist.build_topology(net) {
    Ok(t) => t
    Err(e) => fail(e.describe())
  }
  match @dist.sweep(net, topo, 1.0e-12, 200) {
    Ok(res) => res
    Err(e) => fail(e.describe())
  }
}

///|
/// 由给定三相电压手算三角线电流（解析路径）。
fn analytic_line_current(sd : @dist.Phasor, v : @dist.Phasor) -> @dist.Phasor {
  let v_ab = @model.cx_sub(v.a(), v.b())
  let v_bc = @model.cx_sub(v.b(), v.c())
  let v_ca = @model.cx_sub(v.c(), v.a())
  let i_ab = @model.cx_div(@model.cx_conj(sd.a()), @model.cx_conj(v_ab))
  let i_bc = @model.cx_div(@model.cx_conj(sd.b()), @model.cx_conj(v_bc))
  let i_ca = @model.cx_div(@model.cx_conj(sd.c()), @model.cx_conj(v_ca))
  @dist.phasor(
    @model.cx_sub(i_ab, i_ca),
    @model.cx_sub(i_bc, i_ab),
    @model.cx_sub(i_ca, i_bc),
  )
}

///|
test "delta: balanced delta matches equivalent wye" {
  let z = @model.cx(0.01, 0.02)
  let s = @model.cx(0.08, 0.03)
  // 平衡三角：每条支路功率 = 等效星形每相功率（同一每相基准 p.u.）。
  let wye = @dist.Phasor::uniform(s)
  let delta = @dist.Phasor::uniform(s)
  let r_wye = solve(delta_net(z, wye, @dist.Phasor::zero()))
  let r_delta = solve(delta_net(z, @dist.Phasor::zero(), delta))
  let vw = r_wye.voltages()[1]
  let vd = r_delta.voltages()[1]
  for pair in [(vw.a(), vd.a()), (vw.b(), vd.b()), (vw.c(), vd.c())] {
    assert_true(approx_equal(pair.0.re, pair.1.re, 1.0e-9))
    assert_true(approx_equal(pair.0.im, pair.1.im, 1.0e-9))
  }
}

///|
test "delta: unbalanced branch powers match hand-computed line currents" {
  let z = @model.cx(1.0e-6, 1.0e-6)
  let sd = @dist.phasor(
    @model.cx(0.08, 0.02),
    @model.cx(0.05, 0.01),
    @model.cx(0.03, 0.04),
  )
  let net = delta_net(z, @dist.Phasor::zero(), sd)
  let res = solve(net)
  let expected = analytic_line_current(sd, net.v_root())
  let i = res.branch_currents()[0]
  for
    pair in [
      (i.a(), expected.a()),
      (i.b(), expected.b()),
      (i.c(), expected.c()),
    ] {
    assert_true(pair.0.re.is_nan() == false && pair.0.re.is_inf() == false)
    assert_true(approx_equal(pair.0.re, pair.1.re, 1.0e-6))
    assert_true(approx_equal(pair.0.im, pair.1.im, 1.0e-6))
  }
}

///|
test "delta: single two-terminal branch keeps missing phases finite" {
  let z = @model.cx(1.0e-6, 1.0e-6)
  // 只有 b-c 一条支路（两相三角），a 相注入应为零，b/c 为单支路差流。
  let sd = @dist.phasor(
    @model.cx(0.0, 0.0),
    @model.cx(0.06, 0.02),
    @model.cx(0.0, 0.0),
  )
  let net = delta_net(z, @dist.Phasor::zero(), sd)
  let res = solve(net)
  let expected = analytic_line_current(sd, net.v_root())
  let i = res.branch_currents()[0]
  // a 相无支路连接，线注入为零。
  assert_true(approx_equal(i.a().re, 0.0, 1.0e-9))
  assert_true(approx_equal(i.a().im, 0.0, 1.0e-9))
  assert_true(approx_equal(i.b().re, expected.b().re, 1.0e-6))
  assert_true(approx_equal(i.b().im, expected.b().im, 1.0e-6))
  assert_true(approx_equal(i.c().re, expected.c().re, 1.0e-6))
  assert_true(approx_equal(i.c().im, expected.c().im, 1.0e-6))
  for ph in [i.a(), i.b(), i.c()] {
    assert_true(ph.re.is_nan() == false && ph.re.is_inf() == false)
  }
}

///|
test "delta: zero branch power matches no-load voltages" {
  let z = @model.cx(0.01, 0.02)
  let res = solve(delta_net(z, @dist.Phasor::zero(), @dist.Phasor::zero()))
  let v = res.voltages()[1]
  for ph in [v.a(), v.b(), v.c()] {
    assert_true(approx_equal(@model.cx_abs(ph), 1.0, 1.0e-12))
    assert_true(@model.cx_abs(ph).is_nan() == false)
  }
}
