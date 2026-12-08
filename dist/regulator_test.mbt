///|
/// 固定档位调压器（不含 LDC 控制律）的支路与剖面自检。
///
/// 建模边界：IEEE 13 三台单相调节器（reg1/2/3，650.x→rg60.x）在固定档位下
/// 合并为一条三相同变比 TxSpec 支路（650=节点14 → RG60=节点1）；分相独立档位
/// 与闭环 LDC 控制律仍是后续缺口，不在本文件覆盖。
fn regulator_solve(net : @dist.DistNet) -> @dist.SweepOk raise {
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
/// 星形/三角两种负荷口径下，带固定档位调节器的剖面都是辐射状且收敛。
test "regulated star and delta profiles are radial and converge" {
  let nets = [
    @dist.case_ieee13_reg_profile(1.0),
    @dist.case_ieee13_delta_reg_profile(1.0),
  ]
  for net in nets {
    let r = regulator_solve(net)
    for p in r.voltages() {
      assert_true(p.max_abs() > 0.0 && p.max_abs() < 10.0)
    }
  }
}

///|
/// 调节器支路端点、变比与对角阻抗：14(650)→1(RG60)，变比由档位参数给出，
/// 互阻抗为零（调节器按相独立，不在相间耦合）。
test "regulator branch connects 650 to RG60 with diagonal impedance" {
  let net = @dist.case_ieee13_reg_profile(1.05)
  let reg = net.edge_at(0)
  assert_true(reg.from_id() == 14)
  assert_true(reg.to_id() == 1)
  assert_true(reg.tx().enabled())
  assert_true((reg.tx().ratio() - 1.05).abs() < 1.0e-12)
  assert_true(reg.tx().phase_shift_deg().abs() < 1.0e-12)
  assert_true(reg.tx().z().off_diag_max_abs() < 1.0e-12)
}

///|
/// 档位抬高（k 从 1.00 到 1.05）时下游带电相电压模长上升，方向正确。
test "higher fixed tap raises downstream phase voltage" {
  let low = regulator_solve(@dist.case_ieee13_reg_profile(1.0))
  let high = regulator_solve(@dist.case_ieee13_reg_profile(1.05))
  let net_low = @dist.case_ieee13_reg_profile(1.0)
  let idx = match net_low.find_index(2) {
    Some(k) => k
    None => fail("node 632 missing")
  }
  let v_low = @model.cx_abs(low.voltages()[idx].a())
  let v_high = @model.cx_abs(high.voltages()[idx].a())
  // 5% 档位增益，扣除漏阻抗压降后下游 a 相仍应明显抬升
  assert_true(v_high > v_low + 1.0e-3)
}

///|
/// 档位 = 1.0（额定档）时，调节器近似旁路：与无调节器基线剖面对比，下游
/// 母线电压差仅来自铭牌漏阻抗（约 1e-4 p.u. 量级），容差 1e-3 p.u.。
test "tap 1.0 regulator stays close to bypass profile" {
  let bypass = regulator_solve(@dist.case_ieee13_series_profile())
  let reg = regulator_solve(@dist.case_ieee13_reg_profile(1.0))
  let net_bypass = @dist.case_ieee13_series_profile()
  let net_reg = @dist.case_ieee13_reg_profile(1.0)
  let mut worst = 0.0
  let mut id = 1
  while id <= 13 {
    let ib = match net_bypass.find_index(id) {
      Some(k) => k
      None => fail("node missing")
    }
    let ir = match net_reg.find_index(id) {
      Some(k) => k
      None => fail("node missing")
    }
    let diff = bypass.voltages()[ib].sub(reg.voltages()[ir]).max_abs()
    if diff > worst {
      worst = diff
    }
    id += 1
  }
  assert_true(worst < 1.0e-3)
}
