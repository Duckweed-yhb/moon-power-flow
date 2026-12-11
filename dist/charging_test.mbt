// dist/charging_test.mbt — 线路对地电容的折算与半充电分配。
//
// pi 模型的半充电就是两端母线上的并联导纳，因此这里既锁定折算公式（闭式手算），
// 也锁定「平分到两端」与「断开相不挂电容」两条结构性事实。

///|
fn expect_close(
  tag : String,
  want : Double,
  got : Double,
  tol : Double,
) -> Unit raise {
  if (want - got).abs() > tol {
    fail(
      tag +
      ": expected " +
      want.to_string() +
      ", got " +
      got.to_string() +
      " (tol " +
      tol.to_string() +
      ")",
    )
  }
}

///|
/// 折算闭式：b[pu] = 2π f C length / (S_B / V_LL²)。
/// mtx606 每相 383.948 nF/mi、692→675 为 500 ft，5 MVA / 4.16 kV 基准。
test "charging susceptance matches the closed form" {
  let base = match @dist.ZoneBase::new(4.16, 5000.0) {
    Ok(b) => b
    Err(e) => fail(e)
  }
  let got = match
    @dist.charging_susceptance_pu(
      383.948,
      @dist.feet_to_mile(500.0),
      60.0,
      base,
    ) {
    Ok(b) => b
    Err(e) => fail(e)
  }
  let pi = 3.141592653589793
  let want = 2.0 *
    pi *
    60.0 *
    (383.948 * 1.0e-9) *
    (500.0 / 5280.0) /
    (5000.0 / 1000.0 / (4.16 * 4.16))
  expect_close("b606", want, got, 1.0e-15)
  // 量级自检：这条线路全长电纳在 4.7e-5 p.u. 附近（与 p.u. 基准同量级才合理）。
  assert_true(got > 4.0e-5 && got < 5.5e-5)
}

///|
/// 非法输入必须是 Err，不是 NaN 或负电纳。
test "charging susceptance rejects invalid parameters" {
  let base = match @dist.ZoneBase::new(4.16, 5000.0) {
    Ok(b) => b
    Err(e) => fail(e)
  }
  for (c, len, f) in [(-1.0, 0.1, 60.0), (100.0, -0.1, 60.0), (100.0, 0.1, 0.0)] {
    match @dist.charging_susceptance_pu(c, len, f, base) {
      Ok(_) => fail("invalid charging parameters must be rejected")
      Err(_) => ()
    }
  }
}

///|
/// 半充电平分到两端：带对地电容的网络必须与「两端各挂 b/2 的母线并联导纳」
/// 完全同解——这是 pi 模型的定义，不是近似。
test "line charging splits half to each end" {
  let z = @model.cx(0.01, 0.02)
  let z3 = @dist.z3_diag(z, z, z)
  let load = @dist.Phasor::uniform(@model.cx(0.10, 0.05))
  let plain = @dist.DistNet::make(
    [
      @dist.DistNode::make(1, @dist.Phasor::zero()),
      @dist.DistNode::make(2, load),
    ],
    [@dist.DistEdge::make(1, 2, z3)],
    1,
    @dist.Phasor::balanced(1.0, 0.0),
  )
  let b = 1.0e-2
  let charged = match
    @dist.with_line_charging(plain, [@dist.uniform_susceptance(b)]) {
    Ok(n) => n
    Err(e) => fail(e)
  }
  let half = @model.cx(0.0, b / 2.0)
  let explicit = @dist.DistNet::make(
    [
      @dist.DistNode::make_with_shunt(
        1,
        @dist.Phasor::zero(),
        @dist.Phasor::uniform(half),
      ),
      @dist.DistNode::make_with_shunt(2, load, @dist.Phasor::uniform(half)),
    ],
    [@dist.DistEdge::make(1, 2, z3)],
    1,
    @dist.Phasor::balanced(1.0, 0.0),
  )
  let r1 = solve_or_fail(charged)
  let r2 = solve_or_fail(explicit)
  for i in 0..<2 {
    expect_close(
      "charged node " + i.to_string() + ".a",
      r2.voltages()[i].a().re(),
      r1.voltages()[i].a().re(),
      1.0e-15,
    )
    expect_close(
      "charged node " + i.to_string() + ".a.im",
      r2.voltages()[i].a().im(),
      r1.voltages()[i].a().im(),
      1.0e-15,
    )
  }
  // 两端各拿到 b/2，原并联导纳为零。
  let y1 = charged.node_at(0).shunt_admittance()
  expect_close("from side", b / 2.0, y1.a().im(), 1.0e-18)
  expect_close(
    "to side",
    b / 2.0,
    charged.node_at(1).shunt_admittance().c().im(),
    1.0e-18,
  )
}

///|
/// 断开相不挂电容：单相 a 的支路只把电纳加到两端母线的 a 相。
test "line charging skips open phases" {
  let z = @model.cx(0.01, 0.02)
  let z3 = @dist.z3_diag(z, z, z)
  let only_a = @dist.Switch::closed().open_phase(1).open_phase(2)
  let net = @dist.DistNet::make(
    [
      @dist.DistNode::make(1, @dist.Phasor::zero()),
      @dist.DistNode::make(2, @dist.Phasor::uniform(@model.cx(0.1, 0.05))),
    ],
    [@dist.DistEdge::make(1, 2, z3).with_switch(only_a)],
    1,
    @dist.Phasor::balanced(1.0, 0.0),
  )
  let b = 4.0e-3
  let charged = match
    @dist.with_line_charging(net, [@dist.uniform_susceptance(b)]) {
    Ok(n) => n
    Err(e) => fail(e)
  }
  let y = charged.node_at(1).shunt_admittance()
  expect_close("a phase", b / 2.0, y.a().im(), 1.0e-18)
  assert_true(y.b().im() == 0.0)
  assert_true(y.c().im() == 0.0)
}

///|
/// 支路数不匹配必须报错（避免「少给一条支路就静默少算一段电容」）。
test "line charging requires one vector per branch" {
  let net = @dist.case_ieee13_series_profile()
  match @dist.with_line_charging(net, [@dist.Phasor::zero()]) {
    Ok(_) => fail("branch count mismatch must be rejected")
    Err(e) => assert_true(e.contains("one susceptance vector per branch"))
  }
}

///|
/// 13 节点剖面上开启对地电容：仍收敛，且 652（684→652 单相线路末端）电压
/// 抬升，量级在 1e-5 p.u. 左右——与 OpenDSS 实测的 +1.823e-5 p.u. 同量级。
/// 精确的同口径对照由 `scripts/check_ieee13_charging_opendss.py` 承担。
test "charged ieee13 profile raises the 652 phase voltage slightly" {
  let plain = @dist.case_ieee13_series_profile()
  let charged = @dist.case_ieee13_series_profile_charged()
  assert_true(plain.node_count() == charged.node_count())
  let r0 = solve_or_fail(plain)
  let r1 = solve_or_fail(charged)
  let i = match charged.find_index(13) {
    Some(k) => k
    None => fail("node 13 (652) must exist")
  }
  let v0 = r0.voltages()[i].a()
  let v1 = r1.voltages()[i].a()
  let d = @model.cx_abs(v1) - @model.cx_abs(v0)
  assert_true(d > 0.0)
  expect_close("652.a voltage rise", 1.823e-5, d, 5.0e-6)
}
