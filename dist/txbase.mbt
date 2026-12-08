// dist/txbase.mbt — 变压器铭牌参数到 p.u. 基准的折算公式（纯计算，不改网络基准声明）。
//
// 本模块只做「物理铭牌 → p.u. 输入」的折算，供后续跨基准变压器接入复用。
// 当前求解器仍在单一电压基准内运行：两侧基准不同的真正跨基准建模，需先扩
// 网络的分绕组基准声明结构（前置条件见 `docs/ROADMAP.md` 的 xfm1 条目）。
//
// 口径约定（与 IEEE 13 官方台账一致）：
//   - 电压均为线电压（kV）；三相容量（kVA）；
//   - 变比方向为副边 / 原边；`tap` 为相对额定的非额定档位系数，1.0 即额定；
//   - 漏阻抗铭牌值取变压器自身 (V_nom, S_tx) 基准上的 p.u.。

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
/// 铭牌漏阻抗（p.u.）：`r_pct` 为 %R，`x_pct` 为 XHL（百分比）。
///
/// 例：xfm1 %R=0.55、XHL=2.0 → z = 0.0055 + j0.0200（500 kVA 自身基准）。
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
