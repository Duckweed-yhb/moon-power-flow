///|
/// IEEE 123 全模型载入计数：官方模型 132 母线 / 126 line 元件（118 线码 + 8 开关）/
/// 8 台变压器（7 台调节器 + XFM1）/ 7 个 RegControl / 91 条负荷 / 4 组电容。
/// 缺任何一类都失败；0.6.8 起 Model=2/5 已按 ZIP 电压特性接入、源串联阻抗已串入根母线；
/// 仍为部分接入的项（RegControl 闭环、XFM1 Δ-Δ）也必须如实计数。
test "ieee123 full: element counts match official DSS" {
  let inv = @dist.ieee123_full_counts()
  assert_eq(inv.buses(), 132)
  assert_eq(inv.line_elements(), 126)
  assert_eq(inv.linecode_lines(), 118)
  assert_eq(inv.switches(), 8)
  assert_eq(inv.transformers(), 8)
  assert_eq(inv.regulators(), 7)
  assert_eq(inv.regcontrols(), 7)
  assert_eq(inv.xfm1(), 1)
  assert_eq(inv.loads(), 91)
  assert_eq(inv.loads_wye(), 84)
  assert_eq(inv.loads_delta(), 7)
  assert_eq(inv.loads_model1(), 59)
  assert_eq(inv.loads_model2(), 17)
  assert_eq(inv.loads_model5(), 15)
  assert_eq(inv.loads_three_phase(), 2)
  assert_eq(inv.loads_single_phase(), 89)
  assert_eq(inv.capacitors(), 4)
  assert_eq(inv.regulator_branches(), 4)
  assert_eq(inv.transformer_branches(), 5)
  assert_eq(inv.network_edges(), 131)
  assert_eq(inv.line_charging_edges(), 126)
  // 部分接入的诚实计数。
  assert_eq(inv.regulators_fixed_default_tap(), 0)
  assert_eq(inv.regulators_dynamic(), 7)
  assert_eq(inv.regcontrols_closed_loop(), 7)
  assert_eq(inv.loads_model1_constant_power(), 59)
  assert_eq(inv.loads_model2_zip(), 17)
  assert_eq(inv.loads_model5_zip(), 15)
  assert_eq(inv.loads_zip_applied(), 32)
  assert_eq(inv.xfm1_delta_delta_modeled(), 1)
  assert_eq(inv.source_series_impedance_modeled(), 1)
  let net = @dist.case_ieee123_full()
  assert_eq(net.node_count(), 132)
  assert_eq(net.edge_count(), 131)
  assert_eq(@dist.ieee123_full_bus_names().length(), 132)
  assert_eq(@dist.ieee123_full_line_names().length(), 126)
  assert_eq(@dist.ieee123_full_line_sign().length(), 126)
}

///|
/// 全模型载入后必须自洽收敛：拓扑是一棵树（132 节点 / 131 支路），前推回代收敛，
/// 全部电压/电流为有限值。这一步只验证「载入正确 + 自洽」，不是与 OpenDSS 的 0.5% 对照。
test "ieee123 full: loads and solves self-consistently" {
  let net = @dist.case_ieee123_full()
  let topo = match @dist.build_topology(net) {
    Ok(t) => t
    Err(e) => fail(e.describe())
  }
  assert_eq(topo.order().length(), 132)
  let r = match @dist.sweep(net, topo, 1.0e-10, 300) {
    Ok(x) => x
    Err(e) => fail(e.describe())
  }
  assert_true(r.iter() > 0)
  assert_true(r.max_dv() < 1.0e-10)
  assert_eq(r.voltages().length(), 132)
  assert_eq(r.branch_currents().length(), 131)
  for v in r.voltages() {
    assert_true(!v.a().re().is_nan() && !v.a().im().is_nan())
    assert_true(!v.b().re().is_nan() && !v.b().im().is_nan())
    assert_true(!v.c().re().is_nan() && !v.c().im().is_nan())
  }
  for i in r.branch_currents() {
    assert_true(!i.a().re().is_nan() && !i.a().im().is_nan())
    assert_true(!i.b().re().is_nan() && !i.b().im().is_nan())
    assert_true(!i.c().re().is_nan() && !i.c().im().is_nan())
  }
}

///|
/// XFM1 必须是 Δ-Δ 且启用零序阻断（全模型里仅此一台变压器阻断零序）。
test "ieee123 full: XFM1 is delta-delta with zero-sequence blocking" {
  let net = @dist.case_ieee123_full()
  let idx_61s = match @dist.ieee123_full_bus_index("61s") {
    Some(i) => i
    None => fail("missing bus 61s")
  }
  let idx_610 = match @dist.ieee123_full_bus_index("610") {
    Some(i) => i
    None => fail("missing bus 610")
  }
  let mut blocking = 0
  let mut found = false
  for k in 0..<net.edge_count() {
    let e = net.edge_at(k)
    if e.tx().enabled() && e.tx().zero_sequence_blocked() {
      blocking += 1
    }
    if e.from_id() == idx_61s && e.to_id() == idx_610 {
      found = e.tx().enabled() && e.tx().zero_sequence_blocked()
    }
  }
  assert_eq(blocking, 1)
  assert_true(found)
}

///|
/// 2 节点恒阻抗低压场景的求解辅助。
fn solve_low_voltage_case(net : @dist.DistNet) -> @dist.SweepOk raise {
  let topo = match @dist.build_topology(net) {
    Ok(t) => t
    Err(e) => fail(e.describe())
  }
  match @dist.sweep(net, topo, 1.0e-12, 100) {
    Ok(r) => r
    Err(e) => fail(e.describe())
  }
}

///|
/// ZIP 系数解析：从生成全模型的三类代表负荷读取系数，Model=1 恒功率、
/// Model=2 恒阻抗、Model=5 恒电流（系数来自 OpenDSS 报告的 Model/ZipV）。
test "ieee123 full: load model ZIP coefficients parsed (Model 1/2/5)" {
  let net = @dist.case_ieee123_full()
  // S1a at bus 1: Model=1 -> (1, 0, 0)
  let i1 = match @dist.ieee123_full_bus_index("1") {
    Some(i) => i
    None => fail("missing bus 1")
  }
  let z1 = net.node_at(i1).load_zip()
  assert_true(z1.a0() == 1.0 && z1.a1() == 0.0 && z1.a2() == 0.0)
  assert_true(z1.is_constant_power())
  // S100c at bus 100: Model=2 -> (0, 0, 1)
  let i2 = match @dist.ieee123_full_bus_index("100") {
    Some(i) => i
    None => fail("missing bus 100")
  }
  let z2 = net.node_at(i2).load_zip()
  assert_true(z2.a0() == 0.0 && z2.a1() == 0.0 && z2.a2() == 1.0)
  assert_true(z2.v0() > 0.999 && z2.v0() < 1.0)
  // S10a at bus 10: Model=5 -> (0, 1, 0)
  let i5 = match @dist.ieee123_full_bus_index("10") {
    Some(i) => i
    None => fail("missing bus 10")
  }
  let z5 = net.node_at(i5).load_zip()
  assert_true(z5.a0() == 0.0 && z5.a1() == 1.0 && z5.a2() == 0.0)
  assert_true(z5.v0() > 0.999 && z5.v0() < 1.0)
}

///|
/// 恒阻抗负荷在电压下降时功率随之下降：构造 1→2 两节点低压场景，
/// 根电压从 1.0 降到 0.8，比较同一恒阻抗负荷的端电压与有效功率方向。
test "constant-impedance load power decreases at lower voltage" {
  let z = @model.cx(0.01, 0.02)
  let zero = @model.cx(0.0, 0.0)
  let zip = @dist.LoadZip::new(0.0, 0.0, 1.0, 1.0).unwrap()
  let make = fn(root_mag : Double) -> @dist.DistNet {
    let nodes = [
      @dist.DistNode::make(1, @dist.Phasor::zero()),
      @dist.DistNode::make(2, @dist.phasor(@model.cx(0.10, 0.02), zero, zero)).with_load_zip(
        zip,
      ),
    ]
    let edges = [@dist.DistEdge::make(1, 2, @dist.z3_diag(z, z, z))]
    @dist.DistNet::make(nodes, edges, 1, @dist.Phasor::balanced(root_mag, 0.0))
  }
  let rn = solve_low_voltage_case(make(1.0))
  let rl = solve_low_voltage_case(make(0.8))
  let vn = @model.cx_abs(rn.voltages()[1].a())
  let vl = @model.cx_abs(rl.voltages()[1].a())
  assert_true(vl < vn)
  // 有效负荷功率 S_eff = S0 * (|V|/V0)^2（恒阻抗）
  let pn = 0.10 * zip.scale_at(vn)
  let pl = 0.10 * zip.scale_at(vl)
  assert_true(pn <= 0.10)
  assert_true(pl < pn)
  assert_true(pl < 0.10)
  // 回代电流方向与功率下降一致。
  assert_true(
    @model.cx_abs(rl.branch_currents()[0].a()) <
    @model.cx_abs(rn.branch_currents()[0].a()),
  )
}

///|
/// 源串联阻抗接入后根母线电压低于 1.0（Vsource R1/X1 折算并串入根母线）。
test "ieee123 full: source impedance makes root bus voltage below 1.0" {
  let net = @dist.case_ieee123_full()
  assert_true(!net.source_impedance().is_zero())
  let topo = match @dist.build_topology(net) {
    Ok(t) => t
    Err(e) => fail(e.describe())
  }
  let r = match @dist.sweep(net, topo, 1.0e-10, 300) {
    Ok(x) => x
    Err(e) => fail(e.describe())
  }
  let idx = match @dist.ieee123_full_bus_index("150") {
    Some(i) => i
    None => fail("missing bus 150")
  }
  let v150 = r.voltages()[idx]
  assert_true(@model.cx_abs(v150.a()) < 1.0)
  assert_true(@model.cx_abs(v150.b()) < 1.0)
  assert_true(@model.cx_abs(v150.c()) < 1.0)
  assert_true(@model.cx_abs(v150.a()) > 0.999)
}
