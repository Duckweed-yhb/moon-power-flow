///|
/// IEEE 123 全模型载入计数：官方模型 132 母线 / 126 line 元件（118 线码 + 8 开关）/
/// 8 台变压器（7 台调节器 + XFM1）/ 7 个 RegControl / 91 条负荷 / 4 组电容。
/// 缺任何一类都失败；部分接入项（RegControl 闭环、Model=2/5 ZIP、XFM1 Δ-Δ、源阻抗）
/// 也必须如实计数，不能悄悄写成已接入。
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
  assert_eq(inv.regulators_fixed_default_tap(), 7)
  assert_eq(inv.regulators_dynamic(), 0)
  assert_eq(inv.regcontrols_closed_loop(), 0)
  assert_eq(inv.loads_model2_constant_power(), 17)
  assert_eq(inv.loads_model5_constant_power(), 15)
  assert_eq(inv.xfm1_delta_delta_modeled(), 0)
  assert_eq(inv.source_series_impedance_modeled(), 0)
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
