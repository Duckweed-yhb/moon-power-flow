///|
/// IEEE 13「官方 ZIP」剖面单测：系数、电压缩放、求解功率平衡与旧剖面不变性。
/// 官方参数与 `cases/ieee13/IEEE13-official.dss` 逐项一致；两侧同一组参数由
/// `scripts/check_ieee13_zip_opendss.py` 与 OpenDSS 回读对照。
fn ieee13_zip_solve(net : @dist.DistNet) -> @dist.SweepOk raise {
  let topo = match @dist.build_topology(net) {
    Ok(t) => t
    Err(e) => fail(e.describe())
  }
  match @dist.sweep(net, topo, 1.0e-12, 300) {
    Ok(res) => res
    Err(e) => fail(e.describe())
  }
}

///|
fn ieee13_zip_node(net : @dist.DistNet, id : Int32) -> @dist.DistNode raise {
  match net.find_index(id) {
    Some(i) => net.node_at(i)
    None => fail("missing node " + id.to_string())
  }
}

///|
fn ieee13_zip_cx_close(a : @model.Cx, b : @model.Cx) -> Bool {
  @model.cx_abs(@model.cx_sub(a, b)) < 1.0e-15
}

///|
fn ieee13_zip_phasor_close(a : @dist.Phasor, b : @dist.Phasor) -> Bool {
  ieee13_zip_cx_close(a.a(), b.a()) &&
  ieee13_zip_cx_close(a.b(), b.b()) &&
  ieee13_zip_cx_close(a.c(), b.c())
}

///|
/// 按最终电压和节点 `LoadZip` 实际取用的有功（星形 + 三角支路），用于
/// 与 `root_injection_active` / `total_loss_active` 做功率平衡。
fn ieee13_zip_effective_demand(
  net : @dist.DistNet,
  r : @dist.SweepOk,
) -> Double {
  let v = r.voltages()
  let mut sum = 0.0
  for i in 0..<net.node_count() {
    let node = net.node_at(i)
    if node.id() != net.root_id() {
      let z = node.load_zip()
      let vi = v[i]
      let s = node.s()
      sum += s.a().re * z.scale_at(@model.cx_abs(vi.a()))
      sum += s.b().re * z.scale_at(@model.cx_abs(vi.b()))
      sum += s.c().re * z.scale_at(@model.cx_abs(vi.c()))
      let sd = node.delta_branch_power()
      let vab = @model.cx_sub(vi.a(), vi.b())
      let vbc = @model.cx_sub(vi.b(), vi.c())
      let vca = @model.cx_sub(vi.c(), vi.a())
      sum += sd.a().re * z.scale_at(@model.cx_abs(vab))
      sum += sd.b().re * z.scale_at(@model.cx_abs(vbc))
      sum += sd.c().re * z.scale_at(@model.cx_abs(vca))
    }
  }
  sum
}

///|
test "ieee13 zip: official model 2/5 coefficients and voltage bases" {
  let net = @dist.case_ieee13_zip_profile()
  let delta_v0 = 1.7320508075688772
  let wye_v0 = 0.9992600812897368
  // 646 delta b-c: 官方 model=2 → (0, 0, 1)，线电压基准 v0=√3。
  let z646 = ieee13_zip_node(net, 8).load_zip()
  assert_true(z646.a0() == 0.0 && z646.a1() == 0.0 && z646.a2() == 1.0)
  assert_true(approx_equal(z646.v0(), delta_v0, 1.0e-12))
  assert_true(!z646.is_constant_power())
  // 692 delta c-a: 官方 model=5 → (0, 1, 0)，v0=√3。
  let z692 = ieee13_zip_node(net, 9).load_zip()
  assert_true(z692.a0() == 0.0 && z692.a1() == 1.0 && z692.a2() == 0.0)
  assert_true(approx_equal(z692.v0(), delta_v0, 1.0e-12))
  // 611 wye c: 官方 model=5 → (0, 1, 0)，额定相电压 2.4 kV 对应 v0。
  let z611 = ieee13_zip_node(net, 12).load_zip()
  assert_true(z611.a0() == 0.0 && z611.a1() == 1.0 && z611.a2() == 0.0)
  assert_true(approx_equal(z611.v0(), wye_v0, 1.0e-12))
  // 652 wye a: 官方 model=2 → (0, 0, 1)，v0 同星形基准。
  let z652 = ieee13_zip_node(net, 13).load_zip()
  assert_true(z652.a0() == 0.0 && z652.a1() == 0.0 && z652.a2() == 1.0)
  assert_true(approx_equal(z652.v0(), wye_v0, 1.0e-12))
  // 其余负荷保持恒功率 model=1（代表：671 三相三角、675b 星形）。
  assert_true(ieee13_zip_node(net, 4).load_zip().is_constant_power())
  assert_true(ieee13_zip_node(net, 10).load_zip().is_constant_power())
}

///|
test "ieee13 zip: model 2 scales quadratically and model 5 linearly" {
  let net = @dist.case_ieee13_zip_profile()
  let r = 0.9
  let delta_v0 = 1.7320508075688772
  let wye_v0 = 0.9992600812897368
  let z646 = ieee13_zip_node(net, 8).load_zip()
  let z692 = ieee13_zip_node(net, 9).load_zip()
  let z611 = ieee13_zip_node(net, 12).load_zip()
  let z652 = ieee13_zip_node(net, 13).load_zip()
  // 三角支路在 0.9 倍额定线电压（0.9·√3 p.u.）下的缩放。
  assert_true(approx_equal(z646.scale_at(r * delta_v0), 0.81, 1.0e-12))
  assert_true(approx_equal(z646.scale_at(delta_v0), 1.0, 1.0e-12))
  assert_true(approx_equal(z692.scale_at(r * delta_v0), 0.9, 1.0e-12))
  assert_true(approx_equal(z692.scale_at(delta_v0), 1.0, 1.0e-12))
  // 星形负荷在 0.9 倍额定相电压下的缩放。
  assert_true(approx_equal(z611.scale_at(r * wye_v0), 0.9, 1.0e-12))
  assert_true(approx_equal(z652.scale_at(r * wye_v0), 0.81, 1.0e-12))
  assert_true(approx_equal(z652.scale_at(wye_v0), 1.0, 1.0e-12))
}

///|
test "ieee13 zip: ZIP profile converges and satisfies power balance" {
  let net = @dist.case_ieee13_zip_profile()
  let flat = @dist.case_ieee13_delta_profile()
  let r = ieee13_zip_solve(net)
  let r_flat = ieee13_zip_solve(flat)
  let nominal = @dist.load_demand_active(net)
  let eff = ieee13_zip_effective_demand(net, r)
  // 四个 ZIP 负荷端电压都低于额定，实际取用必须小于铭牌恒功率总和。
  assert_true(eff < nominal)
  assert_true(nominal - eff > 1.0e-6)
  let balance = @dist.root_injection_active(net, r) -
    (eff + @dist.total_loss_active(net, r))
  assert_true(balance.abs() < 1.0e-9)
  // 与既有恒功率三角剖面的电压确有差别（同量级，不是数值事故）。
  let mut max_dv = 0.0
  for i in 0..<net.node_count() {
    let a = r.voltages()[i]
    let b = r_flat.voltages()[i]
    for pair in [(a.a(), b.a()), (a.b(), b.b()), (a.c(), b.c())] {
      let dv = (@model.cx_abs(pair.0) - @model.cx_abs(pair.1)).abs()
      if dv > max_dv {
        max_dv = dv
      }
    }
  }
  assert_true(max_dv > 1.0e-5)
  assert_true(max_dv < 1.0e-2)
}

///|
test "ieee13 zip: existing delta profile stays constant power" {
  let base = @dist.case_ieee13_delta_profile()
  let zipn = @dist.case_ieee13_zip_profile()
  assert_eq(base.node_count(), zipn.node_count())
  assert_eq(base.edge_count(), zipn.edge_count())
  for i in 0..<base.node_count() {
    let a = base.node_at(i)
    let b = zipn.node_at(i)
    assert_eq(a.id(), b.id())
    // 拓扑元件数据（星形 / 三角 / 并联导纳）逐节点相同。
    assert_true(ieee13_zip_phasor_close(a.s(), b.s()))
    assert_true(
      ieee13_zip_phasor_close(a.delta_branch_power(), b.delta_branch_power()),
    )
    assert_true(
      ieee13_zip_phasor_close(a.shunt_admittance(), b.shunt_admittance()),
    )
    // 旧三角剖面全部恒功率；新剖面只对 8/9/12/13 四节点启用 ZIP。
    assert_true(a.load_zip().is_constant_power())
    let id = a.id()
    let expects_zip = id == 8 || id == 9 || id == 12 || id == 13
    if expects_zip {
      assert_true(!b.load_zip().is_constant_power())
    } else {
      assert_true(b.load_zip().is_constant_power())
    }
  }
}
