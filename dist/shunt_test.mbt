///|
/// 并联导纳（电容 / 电感 shunt）单测。
///
/// 口径：Y = G + jB，p.u. 基准内值；电容 B > 0，电感 B < 0。回代电流
/// I_shunt = Y · V，按取用方向汇总到上游支路。
///
/// 纯并联导纳（无负荷）网络是线性的，有闭式解：设根电压 V1 = 1∠0，线路
/// Z = R + jX，节点 2 挂导纳 Y = jB，则
///
///   V1 = V2 + Z·(Y·V2) = V2·(1 + ZY)
///   |V2| = 1 / sqrt((1 − XB)² + (BR)²)
///
/// 期望值由这个闭式解给出，和迭代实现是两条独立路径。
fn shunt_net(r : Double, x : Double, b_uniform : Double) -> @dist.DistNet {
  let z = @model.cx(r, x)
  let z3 = @dist.z3_diag(z, z, z)
  let y = @dist.Phasor::uniform(@model.cx(0.0, b_uniform))
  @dist.DistNet::make(
    [
      @dist.DistNode::make(1, @dist.Phasor::zero()),
      @dist.DistNode::make_with_shunt(2, @dist.Phasor::zero(), y),
    ],
    [@dist.DistEdge::make(1, 2, z3)],
    1,
    @dist.Phasor::balanced(1.0, 0.0),
  )
}

///|
fn closed_mag(r : Double, x : Double, b : Double) -> Double {
  let denom = (1.0 - x * b) * (1.0 - x * b) + b * r * (b * r)
  1.0 / denom.sqrt()
}

///|
fn solve_mag(net : @dist.DistNet) -> Array[Double] raise {
  let topo = match @dist.build_topology(net) {
    Ok(t) => t
    Err(e) => fail(e.describe())
  }
  match @dist.sweep(net, topo, 1.0e-12, 200) {
    Ok(res) => {
      let v = res.voltages()[1]
      [@model.cx_abs(v.a()), @model.cx_abs(v.b()), @model.cx_abs(v.c())]
    }
    Err(e) => fail(e.describe())
  }
}

///|
test "shunt: capacitor raises downstream voltage on inductive line" {
  let r = 0.01
  let x = 0.02
  let b = 0.2
  let mags = solve_mag(shunt_net(r, x, b))
  let expected = closed_mag(r, x, b)
  for mag in mags {
    // 电容向感性线路末端送出无功，电压抬升，方向为 |V2| > 1。
    assert_true(mag > 1.0)
    assert_true(approx_equal(mag, expected, 1.0e-9))
  }
}

///|
test "shunt: on/off voltage difference matches closed form" {
  let r = 0.01
  let x = 0.02
  let b = 0.15
  let off = solve_mag(shunt_net(r, x, 0.0))
  let on = solve_mag(shunt_net(r, x, b))
  let expected_on = closed_mag(r, x, b)
  for i in 0..<3 {
    // 无并联导纳时空载线路电流为零，末端电压等于根电压。
    assert_true(approx_equal(off[i], 1.0, 1.0e-12))
    assert_true(approx_equal(on[i], expected_on, 1.0e-9))
    // 电容投入后的抬升量 = 闭式解 − 空载值。
    assert_true(approx_equal(on[i] - off[i], expected_on - 1.0, 1.0e-9))
  }
}

///|
test "shunt: zero susceptance and negative susceptance stay finite" {
  let r = 0.01
  let x = 0.02
  // B = 0：导纳为零，等价于无并联元件，不崩、电压为 1。
  let zero = solve_mag(shunt_net(r, x, 0.0))
  for mag in zero {
    assert_true(approx_equal(mag, 1.0, 1.0e-12))
  }
  // B < 0：等效并联电感，吸收无功，末端电压应低于 1，且收敛有限。
  let neg = -0.1
  let ind = solve_mag(shunt_net(r, x, neg))
  let expected = closed_mag(r, x, neg)
  for mag in ind {
    assert_true(mag < 1.0)
    assert_true(mag.is_nan() == false && mag.is_inf() == false)
    assert_true(approx_equal(mag, expected, 1.0e-9))
  }
}

///|
test "shunt: single-phase capacitor on c phase leaves a/b untouched" {
  let z = @model.cx(0.01, 0.02)
  let z3 = @dist.z3_diag(z, z, z)
  let y = @dist.phasor(
    @model.cx(0.0, 0.0),
    @model.cx(0.0, 0.0),
    @model.cx(0.0, 0.12),
  )
  let net = @dist.DistNet::make(
    [
      @dist.DistNode::make(1, @dist.Phasor::zero()),
      @dist.DistNode::make_with_shunt(2, @dist.Phasor::zero(), y),
    ],
    [@dist.DistEdge::make(1, 2, z3)],
    1,
    @dist.Phasor::balanced(1.0, 0.0),
  )
  let mags = solve_mag(net)
  // a/b 相无导纳、无负荷，电流为零，末端电压保持 1。
  assert_true(approx_equal(mags[0], 1.0, 1.0e-12))
  assert_true(approx_equal(mags[1], 1.0, 1.0e-12))
  // c 相电容抬升。
  assert_true(mags[2] > 1.0)
}
