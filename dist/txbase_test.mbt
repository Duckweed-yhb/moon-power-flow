///|
/// 变压器铭牌 → p.u. 折算公式与跨基准声明层测试。
///
/// 期望常量按 IEEE 13 xfm1 官方台账（4.16/0.48 kV、500 kVA、%Rs=[0.55,0.55]
/// 即串联总 %R=1.1、XHL=2.0、taps=[1,1]）手算锁定；基准换算另取 6000 kVA
/// 网络基准作校验。

///|
fn base_near(a : Double, b : Double, tol : Double) -> Bool {
  (a - b).abs() <= tol
}

///|
/// 额定线电压比：4.16/0.48 = 8.6667；副边相电压 0.2771 kV LN。
test "nominal ratio matches IEEE 13 xfm1 ratings" {
  match @dist.nominal_ratio(4.16, 0.48) {
    Ok(n) => {
      assert_true(base_near(n, 8.666666666666668, 1.0e-9))
      let ln2 = 0.48 / 3.0.sqrt()
      assert_true(base_near(ln2, 0.27712812921102037, 1.0e-9))
    }
    Err(e) => fail(e)
  }
}

///|
/// 两侧基准等于额定电压时，k = 1/tap：额定档 k=1，0.95 档 k=1.05263。
test "off-nominal gain reduces to reciprocal tap at equal bases" {
  match @dist.off_nominal_gain(4.16, 0.48, 4.16, 0.48, 1.0) {
    Ok(k) => assert_true(base_near(k, 1.0, 1.0e-12))
    Err(e) => fail(e)
  }
  match @dist.off_nominal_gain(4.16, 0.48, 4.16, 0.48, 0.95) {
    Ok(k) => assert_true(base_near(k, 1.0526315789473684, 1.0e-12))
    Err(e) => fail(e)
  }
}

///|
/// 基准与额定不一致时，增益再乘基准电压比 V_B1/V_B2。
test "off-nominal gain carries the base voltage ratio" {
  // 原边基准 4.16 kV、副边基准 0.48 kV；额定同为 4.16/0.48、tap=1 → k=1。
  match @dist.off_nominal_gain(4.16, 0.48, 4.16, 0.48, 1.0) {
    Ok(k) => assert_true(base_near(k, 1.0, 1.0e-12))
    Err(e) => fail(e)
  }
  // 若副边网络基准改为 0.42 kV（基准比偏离额定比），k 按基准比折算。
  match @dist.off_nominal_gain(4.16, 0.48, 4.16, 0.42, 1.0) {
    Ok(k) => assert_true(base_near(k, 4.16 / 0.42 * (0.48 / 4.16), 1.0e-12))
    Err(e) => fail(e)
  }
}

///|
/// 铭牌漏阻抗百分比换算：传入总 %R=0.55、XHL=2.0 → 0.0055 + j0.0200。
/// 注意本函数收的是**两绕组之和**，xfm1 的总 %R 是 1.1（见下一条测试），
/// 这里的 0.55 只是一个通用百分比输入，不是 xfm1 的串联总电阻。
test "nameplate leakage converts percent to pu" {
  match @dist.nameplate_leakage(0.55, 2.0) {
    Ok(z) => {
      assert_true(base_near(z.re(), 0.0055, 1.0e-12))
      assert_true(base_near(z.im(), 0.02, 1.0e-12))
    }
    Err(e) => fail(e)
  }
}

///|
/// 漏阻抗基准归算：电压基准不变、容量 500→6000 kVA，系数 S_B/S_tx = 12。
test "leakage base conversion scales by voltage and capacity ratio" {
  let z = match @dist.nameplate_leakage(0.55, 2.0) {
    Ok(x) => x
    Err(e) => fail(e)
  }
  // 铭牌基准与网络基准一致：系数 1，原值沿用。
  match @dist.leakage_on_base(z, 0.48, 500.0, 0.48, 500.0) {
    Ok(z0) => {
      assert_true(base_near(z0.re(), 0.0055, 1.0e-12))
      assert_true(base_near(z0.im(), 0.02, 1.0e-12))
    }
    Err(e) => fail(e)
  }
  // 归算到 6000 kVA 网络基准、同电压：系数 12 → 0.066 + j0.24。
  match @dist.leakage_on_base(z, 0.48, 500.0, 0.48, 6000.0) {
    Ok(z1) => {
      assert_true(base_near(z1.re(), 0.066, 1.0e-12))
      assert_true(base_near(z1.im(), 0.24, 1.0e-12))
    }
    Err(e) => fail(e)
  }
}

///|
/// 非法铭牌参数必须被构造层拒掉：非正电压 / 容量 / 档位、NaN、非有限值。
test "rating inputs reject non-positive and non-finite values" {
  match @dist.nominal_ratio(0.0, 0.48) {
    Ok(_) => fail("zero primary voltage must be rejected")
    Err(e) => assert_true(e.contains("positive"))
  }
  match @dist.off_nominal_gain(4.16, 0.48, 4.16, 0.48, -1.0) {
    Ok(_) => fail("negative tap must be rejected")
    Err(e) => assert_true(e.contains("positive"))
  }
  match @dist.nameplate_leakage(0.55, -1.0) {
    Ok(_) => fail("negative percent reactance must be rejected")
    Err(e) => assert_true(e.contains("non-negative"))
  }
  let nan = 0.0 / 0.0
  match @dist.leakage_on_base(@model.cx(0.01, 0.02), nan, 500.0, 0.48, 6000.0) {
    Ok(_) => fail("NaN base voltage must be rejected")
    Err(e) => assert_true(e.contains("positive"))
  }
}

///|
/// xfm1 逐绕组 %R 求和：OpenDSS `%Rs=[0.55,0.55]` 的串联总电阻是 1.1%，
/// 不是 0.55%。这是本仓台账口径曾经写错、由 OpenDSS 实测纠正的一处。
test "xfm1 nameplate sums per-winding percent resistance" {
  match
    @dist.TxNameplate::from_windings(4.16, 0.48, 500.0, 0.55, 0.55, 2.0, 1.0) {
    Ok(np) => {
      assert_true(base_near(np.tap(), 1.0, 1.0e-12))
      // 由铭牌重新取漏阻抗：总 %R=1.1 → 0.011，XHL=2.0 → 0.020。
      let z = match
        @dist.TxSpec::from_nameplate(
          np,
          @dist.ieee13_primary_zone(),
          @dist.ieee13_secondary_zone(),
        ) {
        Ok(t) => t
        Err(e) => fail(e)
      }
      // 500 kVA → 5000 kVA 网络基准，系数 10：0.11 + j0.20。
      let za = z.z().mul(@dist.Phasor::balanced(1.0, 0.0)).a()
      assert_true(base_near(za.re(), 0.11, 1.0e-12))
      assert_true(base_near(za.im(), 0.20, 1.0e-12))
      // 三相对角展开，无相间互阻抗。
      assert_true(base_near(z.z().off_diag_max_abs(), 0.0, 1.0e-15))
    }
    Err(e) => fail(e)
  }
}

///|
/// 电压区基准派生量：相电压 / 电流基准 / 阻抗基准，以及 p.u. → 工程量读回。
/// 原边 4.16 kV、副边 0.48 kV，共用 5000 kVA 三相容量基准。
test "zone base derives phase voltage current and impedance bases" {
  let pri = @dist.ieee13_primary_zone()
  let sec = @dist.ieee13_secondary_zone()
  assert_true(base_near(pri.voltage_kv(), 4.16, 1.0e-12))
  assert_true(base_near(pri.capacity_kva(), 5000.0, 1.0e-9))
  assert_true(base_near(pri.phase_voltage_kv(), 2.4017771198288433, 1.0e-9))
  assert_true(base_near(sec.phase_voltage_kv(), 0.27712812921102037, 1.0e-12))
  // I_B = S / (sqrt3 * V_LL)：693.93 A 与 6014.07 A。
  assert_true(base_near(pri.current_base_a(), 693.9306120067617, 1.0e-9))
  assert_true(base_near(sec.current_base_a(), 6014.065304058602, 1.0e-9))
  // Z_B = V_LL^2 / S_3phi：3.46112 Ω 与 0.04608 Ω。
  assert_true(base_near(pri.impedance_base_ohm(), 3.46112, 1.0e-12))
  assert_true(base_near(sec.impedance_base_ohm(), 0.04608, 1.0e-12))
  // 读回工程量：0.93 p.u. 在副边是 0.4464 kV LL；2.0 p.u. 电流是 12028.13 A。
  assert_true(base_near(sec.to_line_kv(0.93), 0.4464, 1.0e-12))
  assert_true(base_near(sec.to_amp(2.0), 12028.130608117204, 1.0e-8))
}

///|
/// 两侧基准取各自额定电压、额定档时 k=1；档位偏离额定则 k=1/tap。
test "from_nameplate derives unity gain at rated bases and tap" {
  let np = match
    @dist.TxNameplate::from_windings(4.16, 0.48, 500.0, 0.55, 0.55, 2.0, 1.0) {
    Ok(x) => x
    Err(e) => fail(e)
  }
  match
    @dist.TxSpec::from_nameplate(
      np,
      @dist.ieee13_primary_zone(),
      @dist.ieee13_secondary_zone(),
    ) {
    Ok(t) => {
      assert_true(base_near(t.ratio(), 1.0, 1.0e-12))
      assert_true(t.enabled())
    }
    Err(e) => fail(e)
  }
  let tapped = match
    @dist.TxNameplate::from_windings(4.16, 0.48, 500.0, 0.55, 0.55, 2.0, 0.95) {
    Ok(x) => x
    Err(e) => fail(e)
  }
  match
    @dist.TxSpec::from_nameplate(
      tapped,
      @dist.ieee13_primary_zone(),
      @dist.ieee13_secondary_zone(),
    ) {
    Ok(t) => assert_true(base_near(t.ratio(), 1.0526315789473684, 1.0e-12))
    Err(e) => fail(e)
  }
}

///|
/// 副边网络基准偏离额定电压时，k 按基准比折算、漏阻抗按 (V_nom/V_B)² 归算。
/// 取副边基准 0.42 kV：k = 0.48/0.42，z 乘 (0.48/0.42)²·10。
test "from_nameplate follows non-rated secondary base" {
  let np = match
    @dist.TxNameplate::from_windings(4.16, 0.48, 500.0, 0.55, 0.55, 2.0, 1.0) {
    Ok(x) => x
    Err(e) => fail(e)
  }
  let odd = match @dist.ZoneBase::new(0.42, 5000.0) {
    Ok(z) => z
    Err(e) => fail(e)
  }
  match @dist.TxSpec::from_nameplate(np, @dist.ieee13_primary_zone(), odd) {
    Ok(t) => {
      assert_true(base_near(t.ratio(), 0.48 / 0.42, 1.0e-12))
      let f = 0.48 / 0.42 * (0.48 / 0.42) * 10.0
      let za = t.z().mul(@dist.Phasor::balanced(1.0, 0.0)).a()
      assert_true(base_near(za.re(), 0.011 * f, 1.0e-12))
      assert_true(base_near(za.im(), 0.020 * f, 1.0e-12))
    }
    Err(e) => fail(e)
  }
}

///|
/// 两侧容量基准不同必须被显式拒绝：求解器按 p.u. 复功率守恒推电流，
/// 容量基准不一致会让变压器两侧功率对不上。
test "from_nameplate rejects mismatched capacity bases" {
  let np = match
    @dist.TxNameplate::from_windings(4.16, 0.48, 500.0, 0.55, 0.55, 2.0, 1.0) {
    Ok(x) => x
    Err(e) => fail(e)
  }
  let small = match @dist.ZoneBase::new(0.48, 500.0) {
    Ok(z) => z
    Err(e) => fail(e)
  }
  match @dist.TxSpec::from_nameplate(np, @dist.ieee13_primary_zone(), small) {
    Ok(_) => fail("mismatched capacity base must be rejected")
    Err(e) => assert_true(e.contains("capacity base"))
  }
}

///|
/// 基准与铭牌构造层的非法输入：非正电压 / 容量、负 %R、非正档位。
test "zone base and winding nameplate reject invalid inputs" {
  match @dist.ZoneBase::new(0.0, 5000.0) {
    Ok(_) => fail("zero base voltage must be rejected")
    Err(e) => assert_true(e.contains("positive"))
  }
  match @dist.ZoneBase::new(0.48, -1.0) {
    Ok(_) => fail("negative base kVA must be rejected")
    Err(e) => assert_true(e.contains("positive"))
  }
  match
    @dist.TxNameplate::from_windings(4.16, 0.48, 500.0, -0.1, 0.55, 2.0, 1.0) {
    Ok(_) => fail("negative winding resistance must be rejected")
    Err(e) => assert_true(e.contains("non-negative"))
  }
  match
    @dist.TxNameplate::from_windings(4.16, 0.48, 500.0, 0.55, 0.55, 2.0, 0.0) {
    Ok(_) => fail("zero tap must be rejected")
    Err(e) => assert_true(e.contains("positive"))
  }
}

///|
/// xfm1 剖面端到端：14 母线 13 支路（辐射树），633→634 是启用的变压器支路，
/// 求解收敛且 634 电压低于 633（漏阻抗压降），三角变体同样成立。
test "ieee13 xfm1 profiles solve with 634 below 633" {
  let nets = [
    @dist.case_ieee13_xfm1_profile(),
    @dist.case_ieee13_xfm1_delta_profile(),
  ]
  for net in nets {
    assert_eq(net.node_count(), 14)
    assert_eq(net.edge_count(), 13)
    let last = net.edge_at(12)
    assert_eq(last.from_id(), 6)
    assert_eq(last.to_id(), 15)
    assert_true(last.tx().enabled())
    assert_true(base_near(last.tx().ratio(), 1.0, 1.0e-12))
    let topo = match @dist.build_topology(net) {
      Ok(t) => t
      Err(e) => fail(e.describe())
    }
    let result = match @dist.sweep(net, topo, 1.0e-10, 300) {
      Ok(r) => r
      Err(e) => fail(e.describe())
    }
    let v633 = result.voltages()[5]
    let v634 = result.voltages()[13]
    for phase in 0..<3 {
      let a633 = match phase {
        0 => @model.cx_abs(v633.a())
        1 => @model.cx_abs(v633.b())
        _ => @model.cx_abs(v633.c())
      }
      let a634 = match phase {
        0 => @model.cx_abs(v634.a())
        1 => @model.cx_abs(v634.b())
        _ => @model.cx_abs(v634.c())
      }
      assert_true(a634 > 0.5)
      assert_true(a634 < a633)
    }
  }
}

///|
/// 跨基准剖面的序列化往返：`from_nameplate` 推出的 k 与归算后的 z、以及母线
/// 上的并联电容与三角负荷，都必须无损写进 JSON 再读回来，读回后逐相电压一致。
///
/// 注意 JSON schema 是纯 p.u. 口径，变压器只存 ratio/z/shift_deg，不存铭牌与
/// 电压区基准本身——provenance 由调用方（算例或上游台账）保留。
test "xfm1 cross-base profiles survive json round trip" {
  let nets = [
    @dist.case_ieee13_xfm1_profile(),
    @dist.case_ieee13_xfm1_delta_profile(),
  ]
  for net in nets {
    let json = @dist.dist_net_to_json(net)
    let back = match @dist.dist_net_from_json(json) {
      Ok(n) => n
      Err(e) => fail(e)
    }
    assert_eq(back.node_count(), net.node_count())
    assert_eq(back.edge_count(), net.edge_count())
    let tx0 = net.edge_at(12).tx()
    let tx1 = back.edge_at(12).tx()
    assert_true(tx1.enabled())
    assert_true(base_near(tx1.ratio(), tx0.ratio(), 1.0e-15))
    let z0 = tx0.z().mul(@dist.Phasor::balanced(1.0, 0.0)).a()
    let z1 = tx1.z().mul(@dist.Phasor::balanced(1.0, 0.0)).a()
    assert_true(base_near(z1.re(), z0.re(), 1.0e-15))
    assert_true(base_near(z1.im(), z0.im(), 1.0e-15))
    // 675 并联电容与（三角变体的）671 三角负荷必须逐分量还原。
    for i in 0..<net.node_count() {
      let n0 = net.node_at(i)
      let n1 = back.node_at(i)
      let y0 = n0.shunt_admittance()
      let y1 = n1.shunt_admittance()
      assert_true(base_near(y1.a().im(), y0.a().im(), 1.0e-15))
      assert_true(base_near(y1.c().im(), y0.c().im(), 1.0e-15))
      let d0 = n0.delta_branch_power()
      let d1 = n1.delta_branch_power()
      assert_true(base_near(d1.a().re(), d0.a().re(), 1.0e-15))
      assert_true(base_near(d1.b().im(), d0.b().im(), 1.0e-15))
    }
    let topo0 = match @dist.build_topology(net) {
      Ok(t) => t
      Err(e) => fail(e.describe())
    }
    let r0 = match @dist.sweep(net, topo0, 1.0e-10, 300) {
      Ok(r) => r
      Err(e) => fail(e.describe())
    }
    let topo1 = match @dist.build_topology(back) {
      Ok(t) => t
      Err(e) => fail(e.describe())
    }
    let r1 = match @dist.sweep(back, topo1, 1.0e-10, 300) {
      Ok(r) => r
      Err(e) => fail(e.describe())
    }
    for i in 0..<14 {
      let a = r0.voltages()[i]
      let b = r1.voltages()[i]
      assert_true(
        base_near(@model.cx_abs(a.a()), @model.cx_abs(b.a()), 1.0e-14),
      )
      assert_true(
        base_near(@model.cx_abs(a.b()), @model.cx_abs(b.b()), 1.0e-14),
      )
      assert_true(
        base_near(@model.cx_abs(a.c()), @model.cx_abs(b.c()), 1.0e-14),
      )
    }
  }
}
