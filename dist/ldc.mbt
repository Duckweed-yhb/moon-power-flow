// dist/ldc.mbt — 调压器线路压降补偿（LDC / RegControl 补偿器）控制律层。
//
// 这里只做补偿电压折算与动作方向判据，不另起潮流、也不做闭环调档循环：
// 每一拍由外部（潮流驱动）给出调压器二次侧的相电压相量与流过该相的电流
// 相量，本层折算到 PT/CT 二次基准后按
//
//   V_comp = V_pt − I_ct·(R + jX)
//
// 算出补偿点电压，再与目标电压 VReg 在死区 Band 内比较，给出升档 / 降档 /
// 保持 / 顶限位的判断。闭环「求解 → 判动作 → 改 tap → 重解」的循环仍由既有
// OLTC 驱动骨架承担；把 LDC 判据接进真实 IEEE 13 剖面还缺物理基准声明与
// 分相调节器电流映射，见 `docs/ROADMAP.md` 调压器条目。
//
// 口径：补偿器 R/X、目标电压 VReg、死区 Band 都在 PT/CT 二次侧（120 V / 5 A
// 基准）录入；电压 / 电流折算所需的一次侧额定电压与相容量基准由调用方按实际
// 剖面传入，本层不假定全网只有一组基准。

///|
/// 一次 LDC 判据的结果。`AtUpperLimit` / `AtLowerLimit` 表示方向上还想调，
/// 但档位已经顶到上下限。
pub enum LdcStatus {
  InBand
  RaiseTap
  LowerTap
  AtUpperLimit
  AtLowerLimit
}

///|
pub fn LdcStatus::describe(self : LdcStatus) -> String {
  match self {
    InBand => "in compensation band"
    RaiseTap => "raise tap (compensated voltage low)"
    LowerTap => "lower tap (compensated voltage high)"
    AtUpperLimit => "at upper tap limit"
    AtLowerLimit => "at lower tap limit"
  }
}

///|
/// LDC 线路压降补偿器：PT/CT 变比、二次侧补偿阻抗 R+jX、目标电压与死区、
/// 档位上下限与当前档位。
pub struct LdcCompensator {
  pt_ratio : Double
  ct_prim : Double
  ct_sec : Double
  r_sec : Double
  x_sec : Double
  v_reg : Double
  band : Double
  tap : Int32
  tap_min : Int32
  tap_max : Int32
}

///|
/// 构造补偿器。校验：下限 ≤ 上限、当前档在区间内；PT 变比、CT 一二次额定
/// 为正有限数；补偿阻抗有限；目标电压为正有限数；死区非负有限数。
/// 不满足返回结构化错误，不 panic。
pub fn LdcCompensator::new(
  pt_ratio : Double,
  ct_prim : Double,
  ct_sec : Double,
  r_sec : Double,
  x_sec : Double,
  v_reg : Double,
  band : Double,
  tap : Int32,
  tap_min : Int32,
  tap_max : Int32,
) -> Result[LdcCompensator, String] {
  if tap_min > tap_max {
    return Err("tap_min must be <= tap_max")
  }
  if tap < tap_min || tap > tap_max {
    return Err("tap must be within [tap_min, tap_max]")
  }
  if pt_ratio != pt_ratio || pt_ratio <= 0.0 || pt_ratio > 1.0e308 {
    return Err("PT ratio must be a positive finite number")
  }
  if ct_prim != ct_prim || ct_prim <= 0.0 || ct_sec <= 0.0 {
    return Err("CT primary and secondary ratings must be positive")
  }
  if r_sec != r_sec || x_sec != x_sec || r_sec < 0.0 || x_sec < 0.0 {
    return Err("compensation R/X must be non-negative finite numbers")
  }
  if v_reg != v_reg || v_reg <= 0.0 || v_reg > 1.0e308 {
    return Err("target voltage must be a positive finite number")
  }
  if band != band || band < 0.0 || band > 1.0e308 {
    return Err("band must be a non-negative finite number")
  }
  Ok({
    pt_ratio,
    ct_prim,
    ct_sec,
    r_sec,
    x_sec,
    v_reg,
    band,
    tap,
    tap_min,
    tap_max,
  })
}

///|
/// 按 IEEE 13 官方台账构造补偿器。
///
/// 参数来源：`cases/ieee13/IEEE13-official.dss` 第 44–46 行
/// `New RegControl.reg1/2/3 transformer=regX winding=2 VReg=122 Band=2
/// PTRatio=20 CTPrim=700 R=3 X=9`。
///
/// 两点台账未显式给出、按 OpenDSS 默认取值并在此标注：
/// - CTSec=5 A（OpenDSS RegControl 二次额定电流默认 5 A）；
/// - 档位范围 [-16, +16]（OpenDSS RegControl 默认 ±16 档，台账 Transformer
///   命令未列 taps 数）。
pub fn LdcCompensator::ieee13_regulator(
  tap : Int32,
) -> Result[LdcCompensator, String] {
  LdcCompensator::new(20.0, 700.0, 5.0, 3.0, 9.0, 122.0, 2.0, tap, -16, 16)
}

///|
pub fn LdcCompensator::pt_ratio(self : LdcCompensator) -> Double {
  self.pt_ratio
}

///|
pub fn LdcCompensator::ct_prim(self : LdcCompensator) -> Double {
  self.ct_prim
}

///|
pub fn LdcCompensator::ct_sec(self : LdcCompensator) -> Double {
  self.ct_sec
}

///|
pub fn LdcCompensator::r_sec(self : LdcCompensator) -> Double {
  self.r_sec
}

///|
pub fn LdcCompensator::x_sec(self : LdcCompensator) -> Double {
  self.x_sec
}

///|
pub fn LdcCompensator::v_reg(self : LdcCompensator) -> Double {
  self.v_reg
}

///|
/// 死区总宽（二次侧伏特）；半宽 = band / 2。
pub fn LdcCompensator::band(self : LdcCompensator) -> Double {
  self.band
}

///|
/// 死区半宽（二次侧伏特）。
pub fn LdcCompensator::half_band(self : LdcCompensator) -> Double {
  self.band / 2.0
}

///|
/// CT 变比 = CTPrim / CTSec。
pub fn LdcCompensator::ct_ratio(self : LdcCompensator) -> Double {
  self.ct_prim / self.ct_sec
}

///|
pub fn LdcCompensator::tap(self : LdcCompensator) -> Int32 {
  self.tap
}

///|
pub fn LdcCompensator::tap_min(self : LdcCompensator) -> Int32 {
  self.tap_min
}

///|
pub fn LdcCompensator::tap_max(self : LdcCompensator) -> Int32 {
  self.tap_max
}

///|
/// 一次侧相电压标幺值 → PT 二次侧相电压相量（伏特）。
/// `v_nom_ln` 为一次侧额定相电压（伏特，LN）。
pub fn LdcCompensator::pt_voltage(
  self : LdcCompensator,
  v_pu : @model.Cx,
  v_nom_ln : Double,
) -> @model.Cx {
  @model.cx_scale(v_pu, v_nom_ln / self.pt_ratio)
}

///|
/// 一次侧相电流标幺值 → CT 二次侧电流相量（安培）。
/// `s_phase_base_kva` 为每相容量基准（kVA），`v_nom_ln` 为一次侧额定相电压
/// （伏特，LN）；一次侧基准电流 `I_base = S_base·1000 / V_nom`，再除以 CT 变比。
pub fn LdcCompensator::ct_current(
  self : LdcCompensator,
  i_pu : @model.Cx,
  s_phase_base_kva : Double,
  v_nom_ln : Double,
) -> @model.Cx {
  let i_base_a = s_phase_base_kva * 1000.0 / v_nom_ln
  let i_sec = i_base_a / self.ct_ratio()
  @model.cx_scale(i_pu, i_sec)
}

///|
/// 补偿点电压相量：`V_comp = V_pt − I_ct·(R + jX)`，R/X 为二次侧补偿阻抗（Ω）。
pub fn LdcCompensator::compensated(
  self : LdcCompensator,
  pt_v : @model.Cx,
  ct_i : @model.Cx,
) -> @model.Cx {
  let z = @model.cx(self.r_sec, self.x_sec)
  let drop = @model.cx_mul(ct_i, z)
  @model.cx_sub(pt_v, drop)
}

///|
/// 按补偿点电压模长判断动作方向。
pub fn LdcCompensator::status(
  self : LdcCompensator,
  v_comp_mag : Double,
) -> LdcStatus {
  if v_comp_mag < self.v_reg - self.half_band() {
    if self.tap >= self.tap_max {
      return AtUpperLimit
    }
    return RaiseTap
  }
  if v_comp_mag > self.v_reg + self.half_band() {
    if self.tap <= self.tap_min {
      return AtLowerLimit
    }
    return LowerTap
  }
  InBand
}

///|
/// 升一档（钳到上限），返回新的补偿器。
pub fn LdcCompensator::raise_tap(self : LdcCompensator) -> LdcCompensator {
  let next = if self.tap == self.tap_max { self.tap_max } else { self.tap + 1 }
  { ..self, tap: next, }
}

///|
/// 降一档（钳到下限），返回新的补偿器。
pub fn LdcCompensator::lower_tap(self : LdcCompensator) -> LdcCompensator {
  let next = if self.tap == self.tap_min { self.tap_min } else { self.tap - 1 }
  { ..self, tap: next, }
}

///|
/// 一拍完整折算：一次侧电压 / 电流标幺值 → 补偿点电压相量、模长与判据状态。
/// 返回 `(V_comp 相量, |V_comp|, 状态)`。
pub fn LdcCompensator::evaluate(
  self : LdcCompensator,
  v_pu : @model.Cx,
  i_pu : @model.Cx,
  v_nom_ln : Double,
  s_phase_base_kva : Double,
) -> (@model.Cx, Double, LdcStatus) {
  let pt_v = self.pt_voltage(v_pu, v_nom_ln)
  let ct_i = self.ct_current(i_pu, s_phase_base_kva, v_nom_ln)
  let v_comp = self.compensated(pt_v, ct_i)
  let mag = @model.cx_abs(v_comp)
  (v_comp, mag, self.status(mag))
}
