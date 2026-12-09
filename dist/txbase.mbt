// dist/txbase.mbt — 变压器铭牌参数到 p.u. 基准的折算，以及跨基准支路的声明式构造。
//
// 两层：
//   1. 纯折算公式（nominal_ratio / off_nominal_gain / nameplate_leakage /
//      leakage_on_base），把物理铭牌换成 p.u. 输入；
//   2. 声明层（ZoneBase / TxNameplate / TxSpec::from_nameplate），让调用方
//      直接声明两侧电压基准与铭牌，由本模块推导求解器要的 k 与 z，而不是
//      自己手算两个数再塞进 TxSpec::new。
//
// 求解器本身不需要改动：`tx_secondary_voltage` 与 `tx_primary_current` 用
// 同一个 k，在「两侧共用容量基准、电压基准各自声明」的口径下恰好就是跨基准
// 变压器的正确关系（推导见 off_nominal_gain 注释）。恒功率负荷的 S_pu 只与
// 容量基准有关、与电压基准无关，因此低压侧负荷按副边基准表达时不需要额外
// 折算；低压侧电流由 I = conj(S/V) 自动落在副边电流基准上。
//
// 口径约定（与 IEEE 13 官方台账一致）：
//   - 电压均为线电压（kV）；三相容量（kVA）；
//   - 变比方向为副边 / 原边；`tap` 为相对额定的非额定档位系数，1.0 即额定；
//   - 漏阻抗铭牌值取变压器自身 (V_nom, S_tx) 基准上的 p.u.；
//   - `r_pct` 是**两绕组 %R 之和**（OpenDSS 的 %Rs 是逐绕组值，xfm1 为
//     [0.55, 0.55]，串联总电阻 1.1%），`x_pct` 取 XHL 总漏抗。

///|
/// 有限正数校验：非有限（NaN / inf）、非正或超界直接返回错误。
fn positive_finite(value : Double, label : String) -> Result[Double, String] {
  if value != value || value <= 0.0 || value > 1.0e308 {
    return Err(label + " must be a positive finite number")
  }
  Ok(value)
}

///|
/// 额定线电压比 n_nom = V1_nom / V2_nom（原边 / 副边）。
///
/// 例：IEEE 13 xfm1 为 4.16 / 0.48 kV，n_nom = 8.6667；副边相电压基准
/// 0.48/√3 = 0.2771 kV，与官方 634 负荷标注的 0.277 kV LN 对齐。
pub fn nominal_ratio(v1_kv : Double, v2_kv : Double) -> Result[Double, String] {
  let v1 = match positive_finite(v1_kv, "primary rated voltage") {
    Ok(x) => x
    Err(e) => return Err(e)
  }
  let v2 = match positive_finite(v2_kv, "secondary rated voltage") {
    Ok(x) => x
    Err(e) => return Err(e)
  }
  Ok(v1 / v2)
}

///|
/// 求解器口径的非额定电压增益 k：副边 p.u. 电压 / 原边 p.u. 电压。
///
/// 推导：物理上 V2_phys = V1_phys / n，实际匝数比 n = n_nom · tap，
/// n_nom = V1_nom / V2_nom。换到两侧各自基准上，
///   V2_pu = V2_phys / V_B2 = V1_pu · V_B1 / (n · V_B2)，
/// 故
///   k = V2_pu / V1_pu = (V_B1 / V_B2) · (V2_nom / V1_nom) / tap。
///
/// 当两侧基准电压取各自额定电压时，k = 1 / tap；tap=1 即额定、k=1。
/// 这个 k 就是 `TxSpec.ratio` 的输入口径（空载 V_sec ≈ k · V_pri）。
pub fn off_nominal_gain(
  v1_nom_kv : Double,
  v2_nom_kv : Double,
  v_b1_kv : Double,
  v_b2_kv : Double,
  tap : Double,
) -> Result[Double, String] {
  let v1n = match positive_finite(v1_nom_kv, "primary rated voltage") {
    Ok(x) => x
    Err(e) => return Err(e)
  }
  let v2n = match positive_finite(v2_nom_kv, "secondary rated voltage") {
    Ok(x) => x
    Err(e) => return Err(e)
  }
  let b1 = match positive_finite(v_b1_kv, "primary base voltage") {
    Ok(x) => x
    Err(e) => return Err(e)
  }
  let b2 = match positive_finite(v_b2_kv, "secondary base voltage") {
    Ok(x) => x
    Err(e) => return Err(e)
  }
  let t = match positive_finite(tap, "tap factor") {
    Ok(x) => x
    Err(e) => return Err(e)
  }
  Ok(b1 / b2 * (v2n / v1n) / t)
}

///|
/// 铭牌漏阻抗（p.u.）：`r_pct` 为两绕组 %R 之和，`x_pct` 为 XHL（百分比）。
///
/// 例：xfm1 的 %Rs=[0.55, 0.55]、XHL=2.0 → 传入 (1.1, 2.0)，得
/// z = 0.0110 + j0.0200（500 kVA 自身基准）。只传单个绕组的 0.55 会少算
/// 一半电阻，那是 OpenDSS `%Rs` 逐绕组口径与本函数总口径的差别。
pub fn nameplate_leakage(
  r_pct : Double,
  x_pct : Double,
) -> Result[@model.Cx, String] {
  let r = match positive_finite(r_pct, "percent resistance") {
    Ok(x) => x
    Err(e) => return Err(e)
  }
  if x_pct != x_pct || x_pct < 0.0 || x_pct > 1.0e308 {
    return Err("percent reactance must be a non-negative finite number")
  }
  Ok(@model.cx(r / 100.0, x_pct / 100.0))
}

///|
/// 漏阻抗基准归算：从铭牌基准 (V_nom2, S_tx) 归算到副边网络基准 (V_B2, S_B)。
///
/// 标准 p.u. 基准换算：
///   Z_pu,new = Z_pu,old · (V_old² / S_old) / (V_new² / S_new)
///            = Z_pu,old · (V_nom2 / V_B2)² · (S_B / S_tx)。
///
/// 两侧电压、容量基准一致时系数为 1，铭牌 p.u. 直接沿用；这也是 `TxSpec.z`
/// 「归算到副边」口径下继续换算的基础。
pub fn leakage_on_base(
  z_pu : @model.Cx,
  v_nom2_kv : Double,
  s_tx_kva : Double,
  v_b2_kv : Double,
  s_b_kva : Double,
) -> Result[@model.Cx, String] {
  let vn = match positive_finite(v_nom2_kv, "secondary rated voltage") {
    Ok(x) => x
    Err(e) => return Err(e)
  }
  let st = match positive_finite(s_tx_kva, "transformer base kVA") {
    Ok(x) => x
    Err(e) => return Err(e)
  }
  let vb = match positive_finite(v_b2_kv, "secondary base voltage") {
    Ok(x) => x
    Err(e) => return Err(e)
  }
  let sb = match positive_finite(s_b_kva, "network base kVA") {
    Ok(x) => x
    Err(e) => return Err(e)
  }
  let factor = vn / vb * (vn / vb) * (sb / st)
  Ok(@model.cx_scale(z_pu, factor))
}

///|
/// 一个电压区的基准声明：线电压基准（kV）与三相容量基准（kVA）。
///
/// 全网共用同一个容量基准是常规做法，也是本库求解器的前提（复功率在 p.u.
/// 下守恒）；电压基准则按变压器额定比逐区下降。`ZoneBase` 只是把这两个数
/// 显式写出来，让 k 与 z 由公式推导，而不是靠算例作者手算。
#derive(Debug, Eq)
pub struct ZoneBase {
  v_kv : Double
  s_kva : Double
}

///|
/// 构造电压区基准。两个数都必须是正的有限值。
pub fn ZoneBase::new(v_kv : Double, s_kva : Double) -> Result[ZoneBase, String] {
  let v = match positive_finite(v_kv, "zone base voltage") {
    Ok(x) => x
    Err(e) => return Err(e)
  }
  let s = match positive_finite(s_kva, "zone base kVA") {
    Ok(x) => x
    Err(e) => return Err(e)
  }
  Ok({ v_kv: v, s_kva: s, })
}

///|
pub fn ZoneBase::voltage_kv(self : ZoneBase) -> Double {
  self.v_kv
}

///|
pub fn ZoneBase::capacity_kva(self : ZoneBase) -> Double {
  self.s_kva
}

///|
/// 相电压基准（kV LN）= 线电压基准 / √3。
pub fn ZoneBase::phase_voltage_kv(self : ZoneBase) -> Double {
  self.v_kv / 3.0.sqrt()
}

///|
/// 电流基准（A）= S_3φ / (√3 · V_LL)。kVA / kV 直接得 A。
pub fn ZoneBase::current_base_a(self : ZoneBase) -> Double {
  self.s_kva / (3.0.sqrt() * self.v_kv)
}

///|
/// 阻抗基准（Ω）= V_LL² / S_3φ。kV² / MVA 得 Ω，故 kVA 要先除 1000。
pub fn ZoneBase::impedance_base_ohm(self : ZoneBase) -> Double {
  self.v_kv * self.v_kv / (self.s_kva / 1000.0)
}

///|
/// 把 p.u. 电压幅值读成该区的线电压（kV）。
pub fn ZoneBase::to_line_kv(self : ZoneBase, v_pu : Double) -> Double {
  v_pu * self.v_kv
}

///|
/// 把 p.u. 电流幅值读成该区的安培值。
pub fn ZoneBase::to_amp(self : ZoneBase, i_pu : Double) -> Double {
  i_pu * self.current_base_a()
}

///|
/// 两绕组变压器铭牌。电压为线电压 kV，容量为三相 kVA。
///
/// `r_pct` 是两绕组 %R 之和（见 `nameplate_leakage`），`x_pct` 取 XHL；
/// `tap` 是相对额定的档位系数，1.0 即额定档。
#derive(Debug, Eq)
pub struct TxNameplate {
  v1_nom_kv : Double
  v2_nom_kv : Double
  s_tx_kva : Double
  r_pct : Double
  x_pct : Double
  tap : Double
}

///|
/// 按 OpenDSS 的逐绕组口径构造铭牌：`r1_pct` / `r2_pct` 分别是原副边 %R，
/// 内部求和成串联总电阻；`xhl_pct` 是高低压绕组间的总漏抗百分比。
///
/// 例：xfm1 `kVs=[4.16,0.48] kVAs=[500,500] XHL=2.0 %Rs=[0.55,0.55] taps=[1,1]`
/// 对应 `from_windings(4.16, 0.48, 500.0, 0.55, 0.55, 2.0, 1.0)`。
pub fn TxNameplate::from_windings(
  v1_nom_kv : Double,
  v2_nom_kv : Double,
  s_tx_kva : Double,
  r1_pct : Double,
  r2_pct : Double,
  xhl_pct : Double,
  tap : Double,
) -> Result[TxNameplate, String] {
  let v1 = match positive_finite(v1_nom_kv, "primary rated voltage") {
    Ok(x) => x
    Err(e) => return Err(e)
  }
  let v2 = match positive_finite(v2_nom_kv, "secondary rated voltage") {
    Ok(x) => x
    Err(e) => return Err(e)
  }
  let s = match positive_finite(s_tx_kva, "transformer base kVA") {
    Ok(x) => x
    Err(e) => return Err(e)
  }
  if r1_pct != r1_pct || r1_pct < 0.0 || r1_pct > 1.0e308 {
    return Err(
      "primary percent resistance must be a non-negative finite number",
    )
  }
  if r2_pct != r2_pct || r2_pct < 0.0 || r2_pct > 1.0e308 {
    return Err(
      "secondary percent resistance must be a non-negative finite number",
    )
  }
  let z = match nameplate_leakage(r1_pct + r2_pct, xhl_pct) {
    Ok(x) => x
    Err(e) => return Err(e)
  }
  let t = match positive_finite(tap, "tap factor") {
    Ok(x) => x
    Err(e) => return Err(e)
  }
  Ok({
    v1_nom_kv: v1,
    v2_nom_kv: v2,
    s_tx_kva: s,
    r_pct: z.re() * 100.0,
    x_pct: z.im() * 100.0,
    tap: t,
  })
}

///|
pub fn TxNameplate::tap(self : TxNameplate) -> Double {
  self.tap
}

///|
/// 由铭牌与两侧电压区基准构造跨基准变压器支路参数。
///
/// 做两件事：
/// - k = `off_nominal_gain(V1_nom, V2_nom, V_B1, V_B2, tap)`，两侧基准取各自
///   额定电压时退化为 1/tap；
/// - z = `leakage_on_base(铭牌 p.u., V2_nom, S_tx, V_B2, S_B)`，归算到副边网络
///   基准后按三相对角展开（本库不建模绕组间互阻抗差异）。
///
/// 两侧容量基准必须相同：求解器的前推回代按 p.u. 复功率守恒推电流，容量基准
/// 不同会让变压器两侧功率对不上。这一条在此显式拒绝，而不是留给结果去偏。
pub fn TxSpec::from_nameplate(
  np : TxNameplate,
  primary : ZoneBase,
  secondary : ZoneBase,
) -> Result[TxSpec, String] {
  if primary.s_kva != secondary.s_kva {
    return Err("primary and secondary zones must share the same capacity base")
  }
  let k = match
    off_nominal_gain(
      np.v1_nom_kv,
      np.v2_nom_kv,
      primary.v_kv,
      secondary.v_kv,
      np.tap,
    ) {
    Ok(x) => x
    Err(e) => return Err(e)
  }
  let z_nameplate = match nameplate_leakage(np.r_pct, np.x_pct) {
    Ok(x) => x
    Err(e) => return Err(e)
  }
  let z_sec = match
    leakage_on_base(
      z_nameplate,
      np.v2_nom_kv,
      np.s_tx_kva,
      secondary.v_kv,
      secondary.s_kva,
    ) {
    Ok(x) => x
    Err(e) => return Err(e)
  }
  TxSpec::new(k, z3_diag(z_sec, z_sec, z_sec))
}
