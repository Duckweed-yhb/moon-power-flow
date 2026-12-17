// dist/charging_matrix_test.mbt — 3x3 相间充电导纳（CMatrix）的折算、半充电分配与求解器接入。

///|
fn expect_close_cx(
  tag : String,
  want : @model.Cx,
  got : @model.Cx,
  tol : Double,
) -> Unit raise {
  let d = @model.cx_abs(@model.cx_sub(want, got))
  if d > tol {
    fail(
      tag +
      ": expected " +
      @model.cx_abs(want).to_string() +
      ", got " +
      @model.cx_abs(got).to_string() +
      " (|d|=" +
      d.to_string() +
      ")",
    )
  }
}

///|
/// 3x3 导纳矩阵乘法必须包含相间互导纳项（非对角元也参与）。
test "charging matrix: Y3::mul includes mutual terms" {
  let z0 = @model.cx(0.0, 0.0)
  let y = @dist.y3_symmetric(
    @model.cx(0.0, 0.10),
    @model.cx(0.0, 0.20),
    @model.cx(0.0, 0.30),
    @model.cx(0.0, 0.05),
    @model.cx(0.0, -0.02),
    @model.cx(0.0, 0.03),
  )
  let v = @dist.phasor(@model.cx(1.0, 0.0), z0, z0)
  let i = y.mul(v)
  expect_close_cx("a", @model.cx(0.0, 0.10), i.a(), 1.0e-15)
  expect_close_cx("b", @model.cx(0.0, 0.05), i.b(), 1.0e-15)
  expect_close_cx("c", @model.cx(0.0, -0.02), i.c(), 1.0e-15)
}

///|
/// pi 模型折半：半矩阵并到两端母线；原逐相对角导纳保留；断开相的行/列清零。
test "charging matrix: with_line_charging_matrix splits half to both ends" {
  let z = @model.cx(0.01, 0.02)
  let z3 = @dist.z3_diag(z, z, z)
  let y_diag = @dist.phasor(
    @model.cx(0.001, 0.004),
    @model.cx(0.0, 0.0),
    @model.cx(0.0, 0.0),
  )
  let net = @dist.DistNet::make(
    [
      @dist.DistNode::make(1, @dist.Phasor::zero()),
      @dist.DistNode::make_with_shunt(2, @dist.Phasor::zero(), y_diag),
    ],
    [@dist.DistEdge::make(1, 2, z3)],
    1,
    @dist.Phasor::balanced(1.0, 0.0),
  )
  let y = @dist.y3_symmetric(
    @model.cx(0.0, 0.004),
    @model.cx(0.0, 0.006),
    @model.cx(0.0, 0.008),
    @model.cx(0.0, -0.001),
    @model.cx(0.0, 0.0),
    @model.cx(0.0, 0.002),
  )
  let charged = match @dist.with_line_charging_matrix(net, [y]) {
    Ok(n) => n
    Err(e) => fail(e)
  }
  let m1 = charged.node_at(0).shunt_admittance_matrix()
  let m2 = charged.node_at(1).shunt_admittance_matrix()
  expect_close_cx("from aa", @model.cx(0.0, 0.002), m1.aa(), 1.0e-18)
  expect_close_cx("from bb", @model.cx(0.0, 0.003), m1.bb(), 1.0e-18)
  expect_close_cx("from cc", @model.cx(0.0, 0.004), m1.cc(), 1.0e-18)
  expect_close_cx("from ab", @model.cx(0.0, -0.0005), m1.ab(), 1.0e-18)
  expect_close_cx("from bc", @model.cx(0.0, 0.001), m1.bc(), 1.0e-18)
  expect_close_cx("to aa", @model.cx(0.0, 0.002), m2.aa(), 1.0e-18)
  expect_close_cx("to ab", @model.cx(0.0, -0.0005), m2.ab(), 1.0e-18)
  // 原有逐相对角导纳保留。
  expect_close_cx(
    "to diag a",
    @model.cx(0.001, 0.004),
    charged.node_at(1).shunt_admittance().a(),
    1.0e-18,
  )
  // 断开 b 相：b 的行/列清零，a-c 互导纳保留。
  let sw = @dist.Switch::closed().open_phase(1)
  let masked = y.apply_switch(sw)
  expect_close_cx("mask aa", y.aa(), masked.aa(), 1.0e-18)
  expect_close_cx("mask bb", @model.cx(0.0, 0.0), masked.bb(), 1.0e-18)
  expect_close_cx("mask ab", @model.cx(0.0, 0.0), masked.ab(), 1.0e-18)
  expect_close_cx("mask ac", y.ac(), masked.ac(), 1.0e-18)
  expect_close_cx("mask bc", @model.cx(0.0, 0.0), masked.bc(), 1.0e-18)
}

///|
/// 求解器把 Y3 计入回代电流：只有相间互导纳（对角为 0）时，支路电流非零且
/// 等于 Y3 · V（证明不是只算了对角线）。
test "charging matrix: solver applies off-diagonal shunt in sweep" {
  let z = @model.cx(0.01, 0.02)
  let z3 = @dist.z3_diag(z, z, z)
  let y = @dist.y3_symmetric(
    @model.cx(0.0, 0.0),
    @model.cx(0.0, 0.0),
    @model.cx(0.0, 0.0),
    @model.cx(0.0, 0.05),
    @model.cx(0.0, 0.0),
    @model.cx(0.0, 0.0),
  )
  let net = @dist.DistNet::make(
    [
      @dist.DistNode::make(1, @dist.Phasor::zero()),
      @dist.DistNode::make_with_shunt_matrix(
        2,
        @dist.Phasor::zero(),
        @dist.Phasor::zero(),
        y,
      ),
    ],
    [@dist.DistEdge::make(1, 2, z3)],
    1,
    @dist.Phasor::balanced(1.0, 0.0),
  )
  let topo = match @dist.build_topology(net) {
    Ok(t) => t
    Err(e) => fail(e.describe())
  }
  let res = match @dist.sweep(net, topo, 1.0e-14, 200) {
    Ok(r) => r
    Err(e) => fail(e.describe())
  }
  let v2 = res.voltages()[1]
  let i = res.branch_currents()[0]
  let expected = y.mul(v2)
  // 非零的互导纳项让 b 相电流出现（a 相也有），且回代电流正是 Y3·V。
  assert_true(@model.cx_abs(@model.cx_sub(i.b(), expected.b())) < 1.0e-12)
  assert_true(@model.cx_abs(i.b()) > 1.0e-3)
  assert_true(@model.cx_abs(i.a()) > 1.0e-3)
}

///|
/// 生成算例的充电导纳值锁定：l115 的 CMatrix（nF/单位长度）× Length 0.4
/// 按 Z_base = 4.16²/5 = 3.46112 Ω 折成 p.u. 后 pi 模型两端各半。
///
/// CMatrix 对角 [2.851710072, 3.004631862, 2.71134756]，互容
/// [-0.920293787, -0.350755566, -0.585011253] nF/单位长度；
/// 半导纳 b = 0.5 * 2π·60·C·0.4·1e-9·Z_base（注意互容为负，虚部为负）。
test "ieee123 subset l115 charging admittance matches OpenDSS CMatrix formula" {
  let charged = @dist.case_ieee123_subset()
  let plain = @dist.case_ieee123_subset_no_charging()
  let pi = 3.141592653589793
  let zb = 4.16 * 4.16 / 5.0
  let scale = pi * 60.0 * 0.4 * 1.0e-9 * zb
  let want_aa = @model.cx(0.0, 2.851710072 * scale)
  let want_bb = @model.cx(0.0, 3.004631862 * scale)
  let want_cc = @model.cx(0.0, 2.71134756 * scale)
  let want_ab = @model.cx(0.0, -0.920293787 * scale)
  let want_ac = @model.cx(0.0, -0.350755566 * scale)
  let want_bc = @model.cx(0.0, -0.585011253 * scale)
  let m149 = charged.node_at(2).shunt_admittance_matrix()
  let m1 = charged.node_at(3).shunt_admittance_matrix()
  for label_m in [("149", m149), ("1", m1)] {
    let name = label_m.0
    let m = label_m.1
    expect_close_cx(name + ".aa", want_aa, m.aa(), 1.0e-12)
    expect_close_cx(name + ".bb", want_bb, m.bb(), 1.0e-12)
    expect_close_cx(name + ".cc", want_cc, m.cc(), 1.0e-12)
    expect_close_cx(name + ".ab", want_ab, m.ab(), 1.0e-12)
    expect_close_cx(name + ".ac", want_ac, m.ac(), 1.0e-12)
    expect_close_cx(name + ".bc", want_bc, m.bc(), 1.0e-12)
  }
  // 互容非零（负虚部），不是只有对角线的对地电容。
  assert_true(m149.ab().im() < 0.0)
  assert_true(@model.cx_abs(m149.ab()) > 1.0e-7)
  // after the 0.6.5 integration the generated case carries charging; the
  // no-charging variant keeps the same topology with zero shunt matrices.
  assert_true(plain.node_at(2).shunt_admittance_matrix().is_zero())
  assert_true(plain.node_at(3).shunt_admittance_matrix().is_zero())
}

///|
/// 支路数不匹配必须报错（与逐相 `with_line_charging` 同口径）。
test "charging matrix: requires one matrix per branch" {
  let net = @dist.case_ieee123_subset_no_charging()
  match @dist.with_line_charging_matrix(net, [@dist.y3_zero()]) {
    Ok(_) => fail("branch count mismatch must be rejected")
    Err(e) => assert_true(e.contains("one 3x3 admittance matrix per branch"))
  }
}
