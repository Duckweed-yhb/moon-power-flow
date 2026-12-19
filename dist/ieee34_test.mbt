///|
/// IEEE 34 官方 Mod 2 载入计数：56 母线 / 51 线路 / 8 台变压器（2 台站变（SubXF Δ-Y、
/// XFM1 Y-Y）+ 6 台单相调节器合并为 2 条支路）/ 6 个 RegControl / 38 条负荷 /
/// 2 组电容；树为 56 节点 55 支路。
test "ieee34: element counts match official Mod 2 DSS" {
  let inv = @dist.ieee34_counts()
  assert_eq(inv.buses(), 56)
  assert_eq(inv.lines(), 51)
  assert_eq(inv.transformers(), 8)
  assert_eq(inv.regulators(), 6)
  assert_eq(inv.regcontrols(), 6)
  assert_eq(inv.loads(), 38)
  assert_eq(inv.capacitors(), 2)
  assert_eq(inv.regulator_banks(), 2)
  assert_eq(inv.transformer_branches(), 4)
  assert_eq(inv.network_edges(), 55)
  assert_eq(inv.line_charging_edges(), 51)
  assert_eq(inv.loads_model1_constant_power(), inv.loads_model1())
  assert_eq(inv.loads_model2_zip(), inv.loads_model2())
  assert_eq(inv.loads_model5_zip(), inv.loads_model5())
  assert_eq(inv.loads_zip_applied(), inv.loads_model2() + inv.loads_model5())
  assert_eq(inv.regulators_fixed_default_tap(), 0)
  assert_eq(inv.regulators_dynamic(), 6)
  assert_eq(inv.regcontrols_closed_loop(), 6)
  assert_eq(inv.source_series_impedance_modeled(), 1)
  assert_eq(inv.station_transformers_delta_wye(), 1)
  assert_eq(inv.station_transformers_wye_wye(), 1)
  let net = @dist.case_ieee34()
  assert_eq(net.node_count(), 56)
  assert_eq(net.edge_count(), 55)
  assert_eq(@dist.ieee34_bus_names().length(), 56)
  assert_eq(@dist.ieee34_line_names().length(), 51)
  assert_eq(@dist.ieee34_line_sign().length(), 51)
}

///|
/// IEEE 34 载入后必须自洽收敛（三电压等级、含 Δ-Y 组别相移与零序阻断）。
test "ieee34: loads and solves self-consistently" {
  let net = @dist.case_ieee34()
  let topo = match @dist.build_topology(net) {
    Ok(t) => t
    Err(e) => fail(e.describe())
  }
  assert_eq(topo.order().length(), 56)
  let r = match @dist.sweep(net, topo, 1.0e-10, 300) {
    Ok(x) => x
    Err(e) => fail(e.describe())
  }
  assert_true(r.iter() > 0)
  assert_true(r.max_dv() < 1.0e-10)
  assert_eq(r.voltages().length(), 56)
  assert_eq(r.branch_currents().length(), 55)
  for v in r.voltages() {
    assert_true(!v.a().re().is_nan() && !v.a().im().is_nan())
    assert_true(!v.b().re().is_nan() && !v.b().im().is_nan())
    assert_true(!v.c().re().is_nan() && !v.c().im().is_nan())
  }
}

///|
/// 调节器闭环必须全部入带/顶限位并给出 6 个控制器档位。
test "ieee34: RegControl closed loop converges" {
  let run = match @dist.case_ieee34_regulated(100) {
    Ok(x) => x
    Err(e) => fail(e.describe())
  }
  assert_true(run.converged())
  assert_eq(run.specs().length(), 6)
  assert_eq(run.taps().length(), 6)
  assert_true(run.result().max_dv() < 1.0e-9)
}

///|
/// SubXF 是 Δ-Y 且启用零序阻断与组别相移；XFM1 是 Y-Y 不阻断。
test "ieee34: station transformer connections and zero-sequence blocking" {
  let net = @dist.case_ieee34()
  let idx_root = match @dist.ieee34_bus_index("sourcebus") {
    Some(i) => i
    None => fail("missing sourcebus")
  }
  let idx_800 = match @dist.ieee34_bus_index("800") {
    Some(i) => i
    None => fail("missing bus 800")
  }
  let idx_832 = match @dist.ieee34_bus_index("832") {
    Some(i) => i
    None => fail("missing bus 832")
  }
  let idx_888 = match @dist.ieee34_bus_index("888") {
    Some(i) => i
    None => fail("missing bus 888")
  }
  let mut blocked_count = 0
  let mut subxf_ok = false
  let mut xfm1_ok = false
  for k in 0..<net.edge_count() {
    let e = net.edge_at(k)
    if e.tx().enabled() && e.tx().zero_sequence_blocked() {
      blocked_count += 1
    }
    if e.from_id() == idx_root && e.to_id() == idx_800 {
      subxf_ok = e.tx().enabled() &&
        e.tx().zero_sequence_blocked() &&
        e.tx().phase_shift_deg() == -30.0
    }
    if e.from_id() == idx_832 && e.to_id() == idx_888 {
      xfm1_ok = e.tx().enabled() && !e.tx().zero_sequence_blocked()
    }
  }
  assert_eq(blocked_count, 1)
  assert_true(subxf_ok)
  assert_true(xfm1_ok)
}
