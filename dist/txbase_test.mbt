///|
/// 变压器铭牌 → p.u. 折算公式测试。
///
/// 期望常量按 IEEE 13 xfm1 官方台账（4.16/0.48 kV、500 kVA、%R=0.55、
/// XHL=2.0、taps=[1,1]）手算锁定；基准换算另取 6000 kVA 网络基准作校验。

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
/// 铭牌漏阻抗：%R=0.55、XHL=2.0 → 0.0055 + j0.0200（500 kVA 自身基准）。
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
