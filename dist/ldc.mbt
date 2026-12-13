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
// 口径：补偿器 R/X 是**二次侧伏特**（OpenDSS RegControl 里 R/X 的单位就是伏特，
// 不是欧姆），目标电压 VReg 与死区 Band 也在 PT/CT 二次侧；电压折算的一次侧
// 额定相电压与电流基准由 `ZoneBase` 提供（`pt_voltage_zone` / `ct_current_zone`），
// 本层不再自带一套 kVA→A 的换算，避免两处基准各自漂移。
//
// 电流口径（2026-12-12 以 OpenDSS 实测校准后修正）：参与补偿的电流是
// **相对 CT 一次额定值的标尺值**（I_pu_net × I_base / CTPrim），不是「二次侧安培」。
// 旧口径把二次安培直接乘欧姆，对 reg1 的 592 A 会算出 40 V 压降，而 OpenDSS
// 自己在该工况下停在 +9 档，补偿压降只有 8 V 量级（实测见 `docs/VERIFICATION.md`
// §3.6）。量纲上也只有「伏特 × 标尺值」才成立。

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
///
/// 双向：`v_reg` / `band` 是**正向**（功率由电源流向负荷）的目标与死区；
/// `v_reg_rev` / `band_rev` 是**反向**（功率倒送）的一组，缺省与正向相同。
/// 方向由调用方从调节器支路的复功率符号判定（`power_flows_reverse`）。
pub struct LdcCompensator {
  pt_ratio : Double
  ct_prim : Double
  ct_sec : Double
  r_sec : Double
  x_sec : Double
  v_reg : Double
  band : Double
  v_reg_rev : Double
  band_rev : Double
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
    v_reg_rev: v_reg,
    band_rev: band,
    tap,
    tap_min,
    tap_max,
  })
}

///|
/// 设置反向（功率倒送）时的目标电压与死区。两个数必须为正 / 非负有限数，
/// 不满足返回结构化错误。
pub fn LdcCompensator::with_reverse(
  self : LdcCompensator,
  v_reg_rev : Double,
  band_rev : Double,
) -> Result[LdcCompensator, String] {
  if v_reg_rev != v_reg_rev || v_reg_rev <= 0.0 || v_reg_rev > 1.0e308 {
    return Err("reverse target voltage must be a positive finite number")
  }
  if band_rev != band_rev || band_rev < 0.0 || band_rev > 1.0e308 {
    return Err("reverse band must be a non-negative finite number")
  }
  Ok({ ..self, v_reg_rev, band_rev, })
}

///|
/// 反向目标电压（二次侧伏特）。
pub fn LdcCompensator::v_reg_reverse(self : LdcCompensator) -> Double {
  self.v_reg_rev
}

///|
/// 反向死区总宽（二次侧伏特）。
pub fn LdcCompensator::band_reverse(self : LdcCompensator) -> Double {
  self.band_rev
}

///|
/// 由调节器支路的复功率判定功率是否倒送：`S = V·conj(I)` 的实部为负即反向。
/// 电压 / 电流取同一个参考侧即可（两侧只差一个正变比，不改变符号）。
pub fn power_flows_reverse(v : @model.Cx, i : @model.Cx) -> Bool {
  @model.cx_mul(v, @model.cx_conj(i)).re() < 0.0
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
/// 一次侧相电流标幺值 → **相对 CT 一次额定值的标尺值**（无量纲）。
/// `i_base_a` 是网络该电压区的相电流基准（A），CTPrim 是 CT 一次额定电流（A）：
/// 一次侧电流 A = I_pu × i_base_a，除以 CTPrim 即 OpenDSS 补偿器用的标尺值。
///
/// 例：IEEE 13 reg1，I_base = 694.44 A、CTPrim = 700 A，I_pu = 0.853 → 0.846。
pub fn LdcCompensator::ct_current_pu(
  self : LdcCompensator,
  i_pu : @model.Cx,
  i_base_a : Double,
) -> @model.Cx {
  @model.cx_scale(i_pu, i_base_a / self.ct_prim)
}

///|
/// 一次侧相电压标幺值 → PT 二次侧相电压（伏特），基准全部来自 `zone`（线电压
/// 与三相容量基准同源），不再由调用方另传两个数。
pub fn LdcCompensator::pt_voltage_zone(
  self : LdcCompensator,
  v_pu : @model.Cx,
  zone : ZoneBase,
) -> @model.Cx {
  self.pt_voltage(v_pu, zone.phase_voltage_kv() * 1000.0)
}

///|
/// 一次侧相电流标幺值 → CT 标尺值，电流基准来自 `zone.current_base_a()`。
pub fn LdcCompensator::ct_current_zone(
  self : LdcCompensator,
  i_pu : @model.Cx,
  zone : ZoneBase,
) -> @model.Cx {
  self.ct_current_pu(i_pu, zone.current_base_a())
}

///|
/// 按电压区基准折算的一拍：`V_comp = V_pt − I_pu·(R + jX)`，R/X 为伏特。
///
/// `reverse` 为真时用反向目标 / 死区判据（功率倒送工况）。
pub fn LdcCompensator::evaluate_zone_dir(
  self : LdcCompensator,
  v_pu : @model.Cx,
  i_pu : @model.Cx,
  zone : ZoneBase,
  reverse : Bool,
) -> (@model.Cx, Double, LdcStatus) {
  let pt_v = self.pt_voltage_zone(v_pu, zone)
  let ct_i = self.ct_current_zone(i_pu, zone)
  let v_comp = self.compensated(pt_v, ct_i)
  let mag = @model.cx_abs(v_comp)
  (v_comp, mag, self.status_dir(mag, reverse))
}

///|
/// 按电压区基准折算的一拍（正向口径）。
pub fn LdcCompensator::evaluate_zone(
  self : LdcCompensator,
  v_pu : @model.Cx,
  i_pu : @model.Cx,
  zone : ZoneBase,
) -> (@model.Cx, Double, LdcStatus) {
  self.evaluate_zone_dir(v_pu, i_pu, zone, false)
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
/// 按补偿点电压模长与方向判断动作方向：正向用 `v_reg`/`band`，反向用
/// `v_reg_rev`/`band_rev`。限位判据两边一致。
pub fn LdcCompensator::status_dir(
  self : LdcCompensator,
  v_comp_mag : Double,
  reverse : Bool,
) -> LdcStatus {
  let target = if reverse { self.v_reg_rev } else { self.v_reg }
  let half = if reverse { self.band_rev / 2.0 } else { self.band / 2.0 }
  if v_comp_mag < target - half {
    if self.tap >= self.tap_max {
      return AtUpperLimit
    }
    return RaiseTap
  }
  if v_comp_mag > target + half {
    if self.tap <= self.tap_min {
      return AtLowerLimit
    }
    return LowerTap
  }
  InBand
}

///|
/// 按补偿点电压模长判断动作方向（正向口径）。
pub fn LdcCompensator::status(
  self : LdcCompensator,
  v_comp_mag : Double,
) -> LdcStatus {
  self.status_dir(v_comp_mag, false)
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
/// 一拍完整折算（原始形式）：一次侧电压 / 电流标幺值 → 补偿点电压相量、模长与
/// 判据状态。`v_nom_ln` 为一次侧额定相电压（V，LN），`i_base_a` 为该区相电流
/// 基准（A）。返回 `(V_comp 相量, |V_comp|, 状态)`。
///
/// 新代码优先用 `evaluate_zone`：基准从同一个 `ZoneBase` 取，不会两处漂移。
pub fn LdcCompensator::evaluate(
  self : LdcCompensator,
  v_pu : @model.Cx,
  i_pu : @model.Cx,
  v_nom_ln : Double,
  i_base_a : Double,
) -> (@model.Cx, Double, LdcStatus) {
  let pt_v = self.pt_voltage(v_pu, v_nom_ln)
  let ct_i = self.ct_current_pu(i_pu, i_base_a)
  let v_comp = self.compensated(pt_v, ct_i)
  let mag = @model.cx_abs(v_comp)
  (v_comp, mag, self.status(mag))
}
