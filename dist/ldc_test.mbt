///|
/// LDC 补偿器测试：参数校验、台账取值、升 / 降 / 保持 / 限位、补偿压降方向、
/// PT/CT 基准折算。
fn ldc_near(a : Double, b : Double, tol : Double) -> Bool {
  (a - b).abs() <= tol
}

///|
/// 非法配置结构化拒绝：PT/CT 变比、目标电压、死区、档位区间。
test "ldc rejects invalid configuration" {
  match
    @dist.LdcCompensator::new(0.0, 700.0, 5.0, 3.0, 9.0, 122.0, 2.0, 0, -16, 16) {
    Ok(_) => fail("zero PT ratio must be rejected")
    Err(e) => assert_true(e.contains("PT"))
  }
  match
    @dist.LdcCompensator::new(20.0, 0.0, 5.0, 3.0, 9.0, 122.0, 2.0, 0, -16, 16) {
    Ok(_) => fail("zero CT primary must be rejected")
    Err(e) => assert_true(e.contains("CT"))
  }
  match
    @dist.LdcCompensator::new(20.0, 700.0, 5.0, 3.0, 9.0, 0.0, 2.0, 0, -16, 16) {
    Ok(_) => fail("zero target must be rejected")
    Err(e) => assert_true(e.contains("target"))
  }
  match
    @dist.LdcCompensator::new(
      20.0, 700.0, 5.0, 3.0, 9.0, 122.0, -1.0, 0, -16, 16,
    ) {
    Ok(_) => fail("negative band must be rejected")
    Err(e) => assert_true(e.contains("band"))
  }
  assert_true(
    @dist.LdcCompensator::new(
      20.0, 700.0, 5.0, 3.0, 9.0, 122.0, 2.0, 17, -16, 16,
    )
    is Err(_),
  )
  assert_true(
    @dist.LdcCompensator::new(20.0, 700.0, 5.0, 3.0, 9.0, 122.0, 2.0, 0, 5, -5)
    is Err(_),
  )
}

///|
/// 官方台账取值：VReg=122、Band=2、PT=20、CTPrim=700、R=3、X=9，
/// 二次额定 5 A、档位 ±16 为 OpenDSS 默认（台账未列，见模块注释）。
test "ieee13 regulator carries the official settings" {
  let c = match @dist.LdcCompensator::ieee13_regulator(0) {
    Ok(x) => x
    Err(e) => fail(e)
  }
  assert_eq(c.pt_ratio(), 20.0)
  assert_eq(c.ct_prim(), 700.0)
  assert_eq(c.ct_sec(), 5.0)
  assert_eq(c.r_sec(), 3.0)
  assert_eq(c.x_sec(), 9.0)
  assert_eq(c.v_reg(), 122.0)
  assert_eq(c.band(), 2.0)
  assert_eq(c.half_band(), 1.0)
  assert_eq(c.ct_ratio(), 140.0)
  assert_eq(c.tap_min(), -16)
  assert_eq(c.tap_max(), 16)
  assert_eq(c.tap(), 0)
}

///|
/// 补偿点电压低于下限 → 升档；高于上限 → 降档；带内保持；到限位不动。
test "status distinguishes raise lower in-band and limits" {
  let c = match @dist.LdcCompensator::ieee13_regulator(0) {
    Ok(x) => x
    Err(e) => fail(e)
  }
  // 120 V < 121 V 下限 → 升档
  match c.status(120.0) {
    @dist.RaiseTap => ()
    s => fail("expected RaiseTap, got " + s.describe())
  }
  // 124 V > 123 V 上限 → 降档
  match c.status(124.0) {
    @dist.LowerTap => ()
    s => fail("expected LowerTap, got " + s.describe())
  }
  // 122 V 在 [121, 123] 内 → 保持
  match c.status(122.0) {
    @dist.InBand => ()
    s => fail("expected InBand, got " + s.describe())
  }
  // 边界：121.0 / 123.0 都在闭区间内
  match c.status(121.0) {
    @dist.InBand => ()
    s => fail("expected InBand at lower edge, got " + s.describe())
  }
  match c.status(123.0) {
    @dist.InBand => ()
    s => fail("expected InBand at upper edge, got " + s.describe())
  }
  // 顶到上限仍想升 → AtUpperLimit
  let top = match @dist.LdcCompensator::ieee13_regulator(16) {
    Ok(x) => x
    Err(e) => fail(e)
  }
  match top.status(120.0) {
    @dist.AtUpperLimit => ()
    s => fail("expected AtUpperLimit, got " + s.describe())
  }
  // 压到下限仍想降 → AtLowerLimit
  let bot = match @dist.LdcCompensator::ieee13_regulator(-16) {
    Ok(x) => x
    Err(e) => fail(e)
  }
  match bot.status(124.0) {
    @dist.AtLowerLimit => ()
    s => fail("expected AtLowerLimit, got " + s.describe())
  }
}

///|
/// 升 / 降档钳到上下限。
test "tap movement is clamped to the limits" {
  let top = match @dist.LdcCompensator::ieee13_regulator(16) {
    Ok(x) => x
    Err(e) => fail(e)
  }
  assert_eq(top.raise_tap().tap(), 16)
  let bot = match @dist.LdcCompensator::ieee13_regulator(-16) {
    Ok(x) => x
    Err(e) => fail(e)
  }
  assert_eq(bot.lower_tap().tap(), -16)
  let mid = match @dist.LdcCompensator::ieee13_regulator(0) {
    Ok(x) => x
    Err(e) => fail(e)
  }
  assert_eq(mid.raise_tap().tap(), 1)
  assert_eq(mid.lower_tap().tap(), -1)
}

///|
/// 基准折算：电压从 `ZoneBase` 的相电压基准取（4.16 kV 线电压 → 2401.78 V LN），
/// 电流取「相对 CT 一次额定的标尺值」：I_pu × I_base / CTPrim。
/// 这里同时锁住「zone 形式 = 原始形式」——两条路径必须逐位相同，否则就有两套基准。
test "pt and ct scaling follow the primary base" {
  let c = match @dist.LdcCompensator::ieee13_regulator(0) {
    Ok(x) => x
    Err(e) => fail(e)
  }
  let zone = @dist.ieee13_primary_zone()
  // 1.0 pu 相电压 → PT 二次 = (4.16/√3 kV)/20
  let v_ln = zone.phase_voltage_kv() * 1000.0
  let pt_v = c.pt_voltage_zone(@model.cx(1.0, 0.0), zone)
  assert_true(ldc_near(@model.cx_abs(pt_v), v_ln / 20.0, 1.0e-9))
  assert_true(ldc_near(@model.cx_abs(pt_v), 120.0889, 1.0e-3))
  // zone 形式与原始形式同源
  let raw = c.pt_voltage(@model.cx(1.0, 0.0), v_ln)
  assert_true(ldc_near(@model.cx_abs(pt_v), @model.cx_abs(raw), 0.0))
  // 1.0 pu 电流 → I_base / CTPrim = 693.9/700
  let ct_i = c.ct_current_zone(@model.cx(1.0, 0.0), zone)
  assert_true(
    ldc_near(@model.cx_abs(ct_i), zone.current_base_a() / 700.0, 1.0e-12),
  )
  assert_true(ldc_near(@model.cx_abs(ct_i), 0.9913, 1.0e-4))
  // 同一组基准下，CT 变比 140 仍可读，但不再参与补偿折算（R/X 是伏特）
  assert_eq(c.ct_ratio(), 140.0)
}

///|
/// 补偿压降方向：同一组测量，串上 R+jX 后补偿点电压低于 PT 电压；R 加大，
/// 压降更大、补偿点电压更低。
test "compensation drop subtracts from the PT voltage" {
  let c = match @dist.LdcCompensator::ieee13_regulator(0) {
    Ok(x) => x
    Err(e) => fail(e)
  }
  let v_pu = @model.cx(1.020833333333, 0.0) // PT 二次 ≈ 122.5 V
  let i_pu = @model.cx(0.6, -0.2)
  let pt_v = c.pt_voltage(v_pu, 2400.0)
  let ct_i = c.ct_current_pu(i_pu, 694.44)
  let comp = c.compensated(pt_v, ct_i)
  // 有补偿阻抗时，补偿点模长低于 PT 侧模长
  assert_true(@model.cx_abs(comp) < @model.cx_abs(pt_v) - 1.0e-9)
  // 把 R 加大，压降更大，补偿点电压更低
  let c_big_r = match
    @dist.LdcCompensator::new(
      20.0, 700.0, 5.0, 6.0, 9.0, 122.0, 2.0, 0, -16, 16,
    ) {
    Ok(x) => x
    Err(e) => fail(e)
  }
  let comp_big = c_big_r.compensated(pt_v, ct_i)
  assert_true(@model.cx_abs(comp_big) < @model.cx_abs(comp) - 1.0e-9)
}

///|
/// 补偿阻抗改变时动作方向改变：零补偿时 122.5 V 在带内；串上官方 R+jX 后
/// 压降把补偿点电压压到下限以下，判据由保持转为升档。
test "compensation impedance flips the action direction" {
  let v_pu = @model.cx(1.020833333333, 0.0) // PT 二次 ≈ 122.5 V
  let i_pu = @model.cx(0.6, -0.2)
  let zero = match
    @dist.LdcCompensator::new(
      20.0, 700.0, 5.0, 0.0, 0.0, 122.0, 2.0, 0, -16, 16,
    ) {
    Ok(x) => x
    Err(e) => fail(e)
  }
  let off = zero.evaluate(v_pu, i_pu, 2400.0, 694.44)
  match off.2 {
    @dist.InBand => ()
    s => fail("zero compensation should be in band, got " + s.describe())
  }
  let ldc = match @dist.LdcCompensator::ieee13_regulator(0) {
    Ok(x) => x
    Err(e) => fail(e)
  }
  let on = ldc.evaluate(v_pu, i_pu, 2400.0, 694.44)
  assert_true(on.1 < 121.0)
  match on.2 {
    @dist.RaiseTap => ()
    s => fail("official R/X should drive a raise, got " + s.describe())
  }
}

///|
/// 端到端折算：返回补偿点相量、模长与状态；补偿相量等于 PT 电压减去补偿压降。
test "evaluate returns phasor magnitude and status" {
  let c = match @dist.LdcCompensator::ieee13_regulator(0) {
    Ok(x) => x
    Err(e) => fail(e)
  }
  let v_pu = @model.cx(1.0, 0.0)
  let i_pu = @model.cx(0.0, 0.0)
  let (v_comp, mag, status) = c.evaluate(v_pu, i_pu, 2400.0, 694.44)
  assert_true(ldc_near(mag, 120.0, 1.0e-9))
  assert_true(ldc_near(v_comp.re(), 120.0, 1.0e-9))
  match status {
    @dist.RaiseTap => ()
    s => fail("120 V below 121 should raise, got " + s.describe())
  }
}

///|
/// 双向判据：`status_dir` 按方向切换目标与死区，限位判据不变。
test "status_dir switches target and band with the power direction" {
  let c = match @dist.LdcCompensator::ieee13_regulator(0) {
    Ok(x) => x
    Err(e) => fail(e)
  }
  // 反向目标 118 ± 1
  let d = match c.with_reverse(118.0, 2.0) {
    Ok(x) => x
    Err(e) => fail(e)
  }
  assert_eq(d.v_reg_reverse(), 118.0)
  assert_eq(d.band_reverse(), 2.0)
  // 122 V：正向在带内，反向高于上限 → 降档
  match d.status_dir(122.0, false) {
    @dist.InBand => ()
    s => fail("forward 122 V should be in band, got " + s.describe())
  }
  match d.status_dir(122.0, true) {
    @dist.LowerTap => ()
    s => fail("reverse 122 V should lower, got " + s.describe())
  }
  // 117.5 V：反向带 [117, 119] 内 → 在带内；116.5 V 才低于下限 → 升档
  match d.status_dir(117.5, true) {
    @dist.InBand => ()
    s => fail("reverse 117.5 V should be in band, got " + s.describe())
  }
  match d.status_dir(116.5, true) {
    @dist.RaiseTap => ()
    s => fail("reverse 116.5 V should raise, got " + s.describe())
  }
  // 反向下顶到上限仍然报 AtUpperLimit
  let top = match @dist.LdcCompensator::ieee13_regulator(16) {
    Ok(x) => x
    Err(e) => fail(e)
  }
  let top_rev = match top.with_reverse(130.0, 2.0) {
    Ok(x) => x
    Err(e) => fail(e)
  }
  match top_rev.status_dir(120.0, true) {
    @dist.AtUpperLimit => ()
    s => fail("expected AtUpperLimit, got " + s.describe())
  }
}

///|
test "with_reverse rejects invalid targets and bands" {
  let c = match @dist.LdcCompensator::ieee13_regulator(0) {
    Ok(x) => x
    Err(e) => fail(e)
  }
  match c.with_reverse(0.0, 2.0) {
    Ok(_) => fail("zero reverse target must be rejected")
    Err(e) => assert_true(e.contains("reverse target"))
  }
  match c.with_reverse(118.0, -1.0) {
    Ok(_) => fail("negative reverse band must be rejected")
    Err(e) => assert_true(e.contains("reverse band"))
  }
  // 方向判定：复功率实部为正 = 正向
  let v = @model.cx(1.0, 0.0)
  assert_true(@dist.power_flows_reverse(v, @model.cx(-0.5, 0.0)))
  assert_true(!@dist.power_flows_reverse(v, @model.cx(0.5, 0.0)))
}

///|
/// 直读 CT rating 值与剖面常数一致（2026-12-31 opendssdirect 0.9.4 实测：
/// `RegControls.CTPrimary()` 读的正是 OpenDSS 内部字段 `CTRating`，其 DSS
/// 属性名为 `CTPrim`，见 `scripts/check_regcontrol_ct_rating_opendss.py`）：
/// IEEE 13 三台 700 A、IEEE 34 六台 100 A；标尺电流 = I_pu·I_base/CTPrim，
/// R/X 按伏特解释。
test "ct rating matches directly-read opendss values" {
  let ieee13 = match @dist.LdcCompensator::ieee13_regulator(0) {
    Ok(x) => x
    Err(e) => fail(e)
  }
  assert_eq(ieee13.ct_prim(), 700.0)
  assert_eq(ieee13.pt_ratio(), 20.0)
  assert_eq(ieee13.ct_ratio(), 140.0)
  let specs = @dist.ieee34_regcontrol_specs()
  assert_eq(specs.length(), 6)
  for spec in specs {
    let c = spec.compensator()
    assert_eq(c.ct_prim(), 100.0)
    assert_eq(c.pt_ratio(), 120.0)
    assert_eq(c.ct_ratio(), 20.0)
    // 1.0 p.u. 电流（该电压区基准 1000 A）→ 1000/100 = 10 单位标尺值
    let i = c.ct_current_pu(@model.cx(1.0, 0.0), 1000.0)
    assert_true(ldc_near(@model.cx_abs(i), 10.0, 1.0e-12))
  }
}
