// dist/model.mbt — 三相不平衡配电网的数据结构（纯计算，标幺值 p.u.）。
//
// 与 model/ 的单相平衡模型并列：model/ 面向输电级正序网络，本包面向配电级
// 辐射状三相网络。约定：
//   - 电压为相对地相电压相量，电流为相电流；
//   - 负荷功率 S = P + jQ，按"取用"为正（与 model/ 的"注入"为正相反），
//     求解器在回代时用 conj(S/V) 得到负荷电流；
//   - 支路用 3x3 复阻抗矩阵描述，保留相间互阻抗，支持三相参数不对称。

///|
/// 三相复相量：a/b/c 三相各自一个复数。
pub struct Phasor {
  a : @model.Cx
  b : @model.Cx
  c : @model.Cx
}

///|
/// 由三个复数构造相量。
pub fn phasor(a : @model.Cx, b : @model.Cx, c : @model.Cx) -> Phasor {
  { a, b, c, }
}

///|
/// 全部为零的相量。
pub fn Phasor::zero() -> Phasor {
  { a: @model.cx(0.0, 0.0), b: @model.cx(0.0, 0.0), c: @model.cx(0.0, 0.0), }
}

///|
/// 三相同一个复数值。
pub fn Phasor::uniform(v : @model.Cx) -> Phasor {
  { a: v, b: v, c: v, }
}

///|
/// 平衡三相：幅值 mag，a 相角 angle（弧度），b/c 依次滞后 120°。
pub fn Phasor::balanced(mag : Double, angle : Double) -> Phasor {
  let pi = 3.141592653589793
  {
    a: @model.cx_polar(mag, angle),
    b: @model.cx_polar(mag, angle - 2.0 * pi / 3.0),
    c: @model.cx_polar(mag, angle + 2.0 * pi / 3.0),
  }
}

///|
pub fn Phasor::a(self : Phasor) -> @model.Cx {
  self.a
}

///|
pub fn Phasor::b(self : Phasor) -> @model.Cx {
  self.b
}

///|
pub fn Phasor::c(self : Phasor) -> @model.Cx {
  self.c
}

///|
pub fn Phasor::add(self : Phasor, other : Phasor) -> Phasor {
  {
    a: @model.cx_add(self.a, other.a),
    b: @model.cx_add(self.b, other.b),
    c: @model.cx_add(self.c, other.c),
  }
}

///|
pub fn Phasor::sub(self : Phasor, other : Phasor) -> Phasor {
  {
    a: @model.cx_sub(self.a, other.a),
    b: @model.cx_sub(self.b, other.b),
    c: @model.cx_sub(self.c, other.c),
  }
}

///|
/// 按逐相投切状态置零：断开的相电流 / 电压取零，合闸相保持原值。
pub fn Phasor::apply_switch(self : Phasor, sw : Switch) -> Phasor {
  let zero = @model.cx(0.0, 0.0)
  {
    a: if sw.a() {
      self.a
    } else {
      zero
    },
    b: if sw.b() {
      self.b
    } else {
      zero
    },
    c: if sw.c() {
      self.c
    } else {
      zero
    },
  }
}

///|
/// 三相同乘一个实标量（变压器变比这类逐相同比例缩放用）。
pub fn Phasor::scale(self : Phasor, k : Double) -> Phasor {
  {
    a: @model.cx_scale(self.a, k),
    b: @model.cx_scale(self.b, k),
    c: @model.cx_scale(self.c, k),
  }
}

///|
/// 逐相除以一个复标量（用于 conj(S/V) 之类的逐相运算）。
pub fn Phasor::map_div(self : Phasor, den : Phasor) -> Phasor {
  {
    a: @model.cx_div(self.a, den.a),
    b: @model.cx_div(self.b, den.b),
    c: @model.cx_div(self.c, den.c),
  }
}

///|
/// 逐相共轭。
pub fn Phasor::conj(self : Phasor) -> Phasor {
  {
    a: @model.cx_conj(self.a),
    b: @model.cx_conj(self.b),
    c: @model.cx_conj(self.c),
  }
}

///|
/// 三相中最大的复模长（用于收敛判据）。
pub fn Phasor::max_abs(self : Phasor) -> Double {
  let a = @model.cx_abs(self.a)
  let b = @model.cx_abs(self.b)
  let c = @model.cx_abs(self.c)
  if a.is_nan() || b.is_nan() || c.is_nan() {
    return a + b + c
  }
  let m = if a > b { a } else { b }
  if c > m {
    c
  } else {
    m
  }
}

///|
/// 对称 3x3 复阻抗矩阵。只存上三角的六个元素，对角为自阻抗，
/// 非对角为相间互阻抗；矩阵按对称处理（Z_ab = Z_ba 等）。
pub struct Z3 {
  aa : @model.Cx
  bb : @model.Cx
  cc : @model.Cx
  ab : @model.Cx
  ac : @model.Cx
  bc : @model.Cx
}

///|
/// 无相间耦合的对角阻抗矩阵。
pub fn z3_diag(za : @model.Cx, zb : @model.Cx, zc : @model.Cx) -> Z3 {
  let zero = @model.cx(0.0, 0.0)
  { aa: za, bb: zb, cc: zc, ab: zero, ac: zero, bc: zero, }
}

///|
/// 完整对称阻抗矩阵：给定三个自阻抗与三个互阻抗。
pub fn z3_symmetric(
  aa : @model.Cx,
  bb : @model.Cx,
  cc : @model.Cx,
  ab : @model.Cx,
  ac : @model.Cx,
  bc : @model.Cx,
) -> Z3 {
  { aa, bb, cc, ab, ac, bc, }
}

///|
/// 三个互阻抗（ab / ac / bc）模长的最大值；用于校验支路是否无相间耦合。
pub fn Z3::off_diag_max_abs(self : Z3) -> Double {
  let mut m = @model.cx_abs(self.ab)
  let ac = @model.cx_abs(self.ac)
  let bc = @model.cx_abs(self.bc)
  if ac > m {
    m = ac
  }
  if bc > m {
    m = bc
  }
  m
}

///|
/// 对称阻抗矩阵乘三相电流相量，得到三相电压降。
pub fn Z3::mul(self : Z3, i : Phasor) -> Phasor {
  let va = @model.cx_add(
    @model.cx_add(@model.cx_mul(self.aa, i.a), @model.cx_mul(self.ab, i.b)),
    @model.cx_mul(self.ac, i.c),
  )
  let vb = @model.cx_add(
    @model.cx_add(@model.cx_mul(self.ab, i.a), @model.cx_mul(self.bb, i.b)),
    @model.cx_mul(self.bc, i.c),
  )
  let vc = @model.cx_add(
    @model.cx_add(@model.cx_mul(self.ac, i.a), @model.cx_mul(self.bc, i.b)),
    @model.cx_mul(self.cc, i.c),
  )
  { a: va, b: vb, c: vc, }
}

///|
/// 该 3x3 阻抗矩阵是否全零。
pub fn Z3::is_zero(self : Z3) -> Bool {
  let nz = fn(z : @model.Cx) -> Bool { z.re() != 0.0 || z.im() != 0.0 }
  !(nz(self.aa) ||
  nz(self.bb) ||
  nz(self.cc) ||
  nz(self.ab) ||
  nz(self.ac) ||
  nz(self.bc))
}

///|
/// 负荷电压静特性：`S(V) = S0 · (a0 + a1·(|V|/v0) + a2·(|V|/v0)²)`。
/// `a0/a1/a2` 分别对应恒功率 / 恒电流 / 恒阻抗；`v0` 为额定电压（p.u.）。
pub struct LoadZip {
  a0 : Double
  a1 : Double
  a2 : Double
  v0 : Double
}

///|
/// 构造负荷电压静特性；系数需为非负有限数，`v0` 需为正有限数。
pub fn LoadZip::new(
  a0 : Double,
  a1 : Double,
  a2 : Double,
  v0 : Double,
) -> Result[LoadZip, String] {
  if a0.is_nan() || a0 < 0.0 || a0 > 1.0e308 {
    return Err("load zip: a0 must be a non-negative finite number")
  }
  if a1.is_nan() || a1 < 0.0 || a1 > 1.0e308 {
    return Err("load zip: a1 must be a non-negative finite number")
  }
  if a2.is_nan() || a2 < 0.0 || a2 > 1.0e308 {
    return Err("load zip: a2 must be a non-negative finite number")
  }
  if v0.is_nan() || v0 <= 0.0 || v0 > 1.0e308 {
    return Err("load zip: v0 must be a positive finite number")
  }
  Ok({ a0, a1, a2, v0, })
}

///|
/// 默认恒功率特性（旧行为）。
pub fn LoadZip::constant_power() -> LoadZip {
  { a0: 1.0, a1: 0.0, a2: 0.0, v0: 1.0, }
}

///|
pub fn LoadZip::a0(self : LoadZip) -> Double {
  self.a0
}

///|
pub fn LoadZip::a1(self : LoadZip) -> Double {
  self.a1
}

///|
pub fn LoadZip::a2(self : LoadZip) -> Double {
  self.a2
}

///|
pub fn LoadZip::v0(self : LoadZip) -> Double {
  self.v0
}

///|
/// 按电压模长缩放负荷功率：`a0 + a1·(|V|/v0) + a2·(|V|/v0)²`。
pub fn LoadZip::scale_at(self : LoadZip, v_mag : Double) -> Double {
  let r = v_mag / self.v0
  self.a0 + self.a1 * r + self.a2 * r * r
}

///|
/// 是否为默认恒功率（未设置电压相关特性）。
pub fn LoadZip::is_constant_power(self : LoadZip) -> Bool {
  self.a0 == 1.0 && self.a1 == 0.0 && self.a2 == 0.0
}

///|
/// 对称 3x3 复导纳矩阵（并联充电导纳；含相间互导纳 Y_ab = Y_ba 等）。
/// 只存上三角六个元素；用于线路 pi 模型的 CMatrix 3x3 折算结果。
pub struct Y3 {
  aa : @model.Cx
  bb : @model.Cx
  cc : @model.Cx
  ab : @model.Cx
  ac : @model.Cx
  bc : @model.Cx
}

///|
/// 全零 3x3 导纳矩阵。
pub fn y3_zero() -> Y3 {
  let zero = @model.cx(0.0, 0.0)
  { aa: zero, bb: zero, cc: zero, ab: zero, ac: zero, bc: zero, }
}

///|
/// 对称 3x3 导纳矩阵：三个自导纳与三个互导纳（Y_ab / Y_ac / Y_bc）。
pub fn y3_symmetric(
  aa : @model.Cx,
  bb : @model.Cx,
  cc : @model.Cx,
  ab : @model.Cx,
  ac : @model.Cx,
  bc : @model.Cx,
) -> Y3 {
  { aa, bb, cc, ab, ac, bc, }
}

///|
pub fn Y3::aa(self : Y3) -> @model.Cx {
  self.aa
}

///|
pub fn Y3::bb(self : Y3) -> @model.Cx {
  self.bb
}

///|
pub fn Y3::cc(self : Y3) -> @model.Cx {
  self.cc
}

///|
pub fn Y3::ab(self : Y3) -> @model.Cx {
  self.ab
}

///|
pub fn Y3::ac(self : Y3) -> @model.Cx {
  self.ac
}

///|
pub fn Y3::bc(self : Y3) -> @model.Cx {
  self.bc
}

///|
/// 两个 3x3 导纳矩阵逐元素相加。
pub fn Y3::add(self : Y3, other : Y3) -> Y3 {
  {
    aa: @model.cx_add(self.aa, other.aa),
    bb: @model.cx_add(self.bb, other.bb),
    cc: @model.cx_add(self.cc, other.cc),
    ab: @model.cx_add(self.ab, other.ab),
    ac: @model.cx_add(self.ac, other.ac),
    bc: @model.cx_add(self.bc, other.bc),
  }
}

///|
/// 3x3 导纳矩阵乘实标量（pi 模型折半用）。
pub fn Y3::scale(self : Y3, k : Double) -> Y3 {
  {
    aa: @model.cx_scale(self.aa, k),
    bb: @model.cx_scale(self.bb, k),
    cc: @model.cx_scale(self.cc, k),
    ab: @model.cx_scale(self.ab, k),
    ac: @model.cx_scale(self.ac, k),
    bc: @model.cx_scale(self.bc, k),
  }
}

///|
/// 对称 3x3 导纳矩阵乘三相电压相量，得到并联电流 I = Y · V（含相间耦合）。
pub fn Y3::mul(self : Y3, v : Phasor) -> Phasor {
  let ia = @model.cx_add(
    @model.cx_add(@model.cx_mul(self.aa, v.a), @model.cx_mul(self.ab, v.b)),
    @model.cx_mul(self.ac, v.c),
  )
  let ib = @model.cx_add(
    @model.cx_add(@model.cx_mul(self.ab, v.a), @model.cx_mul(self.bb, v.b)),
    @model.cx_mul(self.bc, v.c),
  )
  let ic = @model.cx_add(
    @model.cx_add(@model.cx_mul(self.ac, v.a), @model.cx_mul(self.bc, v.b)),
    @model.cx_mul(self.cc, v.c),
  )
  { a: ia, b: ib, c: ic, }
}

///|
/// 按逐相投切状态屏蔽矩阵：断开的相把对应的行和列置零（对称）。
pub fn Y3::apply_switch(self : Y3, sw : Switch) -> Y3 {
  let zero = @model.cx(0.0, 0.0)
  {
    aa: if sw.a() {
      self.aa
    } else {
      zero
    },
    bb: if sw.b() {
      self.bb
    } else {
      zero
    },
    cc: if sw.c() {
      self.cc
    } else {
      zero
    },
    ab: if sw.a() && sw.b() {
      self.ab
    } else {
      zero
    },
    ac: if sw.a() && sw.c() {
      self.ac
    } else {
      zero
    },
    bc: if sw.b() && sw.c() {
      self.bc
    } else {
      zero
    },
  }
}

///|
/// 矩阵是否全零（六个元素实部虚部均为 0）。
pub fn Y3::is_zero(self : Y3) -> Bool {
  self.aa.re == 0.0 &&
  self.aa.im == 0.0 &&
  self.bb.re == 0.0 &&
  self.bb.im == 0.0 &&
  self.cc.re == 0.0 &&
  self.cc.im == 0.0 &&
  self.ab.re == 0.0 &&
  self.ab.im == 0.0 &&
  self.ac.re == 0.0 &&
  self.ac.im == 0.0 &&
  self.bc.re == 0.0 &&
  self.bc.im == 0.0
}

///|
/// 逐相复导纳相乘：Y · V（并联导纳电流用）。
pub fn phasor_mul(a : Phasor, b : Phasor) -> Phasor {
  {
    a: @model.cx_mul(a.a, b.a),
    b: @model.cx_mul(a.b, b.b),
    c: @model.cx_mul(a.c, b.c),
  }
}

///|
/// 配电母线：外部编号 + 三相星形负荷复功率（取用为正，缺相填 0）+ 三相对地
/// 并联导纳（p.u.，Y = G + jB；电容 B > 0，电感 B < 0；缺相填 0）+ 三角
/// 支路复功率（取用为正；`a` 相量分量为 S_ab、`b` 为 S_bc、`c` 为 S_ca，
/// 无该支路填 0）。
pub struct DistNode {
  id : Int32
  s : Phasor
  y_shunt : Phasor
  y_shunt_matrix : Y3
  s_delta : Phasor
  load_zip : LoadZip
}

///|
/// 无并联导纳、无三角负荷的母线（等价于 `y_shunt`、`s_delta` 全零）。
pub fn DistNode::make(id : Int32, s : Phasor) -> DistNode {
  {
    id,
    s,
    y_shunt: Phasor::zero(),
    y_shunt_matrix: y3_zero(),
    s_delta: Phasor::zero(),
    load_zip: LoadZip::constant_power(),
  }
}

///|
/// 带三相对地并联导纳的母线。导纳为 p.u. 基准内值，换算依据见算例注释。
pub fn DistNode::make_with_shunt(
  id : Int32,
  s : Phasor,
  y_shunt : Phasor,
) -> DistNode {
  {
    id,
    s,
    y_shunt,
    y_shunt_matrix: y3_zero(),
    s_delta: Phasor::zero(),
    load_zip: LoadZip::constant_power(),
  }
}

///|
/// 带三角支路负荷的母线：`s_delta` 三分量依次为 S_ab / S_bc / S_ca（取用为正）。
pub fn DistNode::make_with_delta(
  id : Int32,
  s : Phasor,
  s_delta : Phasor,
) -> DistNode {
  {
    id,
    s,
    y_shunt: Phasor::zero(),
    y_shunt_matrix: y3_zero(),
    s_delta,
    load_zip: LoadZip::constant_power(),
  }
}

///|
/// 同时带并联导纳与三角支路负荷的母线。
pub fn DistNode::make_with_shunt_delta(
  id : Int32,
  s : Phasor,
  y_shunt : Phasor,
  s_delta : Phasor,
) -> DistNode {
  {
    id,
    s,
    y_shunt,
    y_shunt_matrix: y3_zero(),
    s_delta,
    load_zip: LoadZip::constant_power(),
  }
}

///|
/// 带 3x3 并联导纳矩阵的母线（`y_shunt` 为逐相对角项，`y_shunt_matrix` 为含相间互导纳的 3x3 矩阵）。
pub fn DistNode::make_with_shunt_matrix(
  id : Int32,
  s : Phasor,
  y_shunt : Phasor,
  y_shunt_matrix : Y3,
) -> DistNode {
  {
    id,
    s,
    y_shunt,
    y_shunt_matrix,
    s_delta: Phasor::zero(),
    load_zip: LoadZip::constant_power(),
  }
}

///|
/// 复制母线并替换逐相并联导纳与 3x3 并联导纳矩阵，其余字段不变。
pub fn DistNode::with_shunt_matrix(
  self : DistNode,
  y_shunt : Phasor,
  y_shunt_matrix : Y3,
) -> DistNode {
  {
    id: self.id,
    s: self.s,
    y_shunt,
    y_shunt_matrix,
    s_delta: self.s_delta,
    load_zip: self.load_zip,
  }
}

///|
/// 3x3 并联导纳矩阵（含相间互导纳，p.u.）。
pub fn DistNode::shunt_admittance_matrix(self : DistNode) -> Y3 {
  self.y_shunt_matrix
}

///|
/// 复制母线并替换负荷电压静特性，其余字段不变。
pub fn DistNode::with_load_zip(self : DistNode, load_zip : LoadZip) -> DistNode {
  {
    id: self.id,
    s: self.s,
    y_shunt: self.y_shunt,
    y_shunt_matrix: self.y_shunt_matrix,
    s_delta: self.s_delta,
    load_zip,
  }
}

///|
/// 该母线的负荷电压静特性（默认恒功率）。
pub fn DistNode::load_zip(self : DistNode) -> LoadZip {
  self.load_zip
}

///|
pub fn DistNode::id(self : DistNode) -> Int32 {
  self.id
}

///|
pub fn DistNode::s(self : DistNode) -> Phasor {
  self.s
}

///|
/// 三相对地并联导纳（p.u.），Y = G + jB；电容 B > 0。
pub fn DistNode::shunt_admittance(self : DistNode) -> Phasor {
  self.y_shunt
}

///|
/// 三角支路复功率（p.u.）：`a`=S_ab、`b`=S_bc、`c`=S_ca；无支路填 0。
pub fn DistNode::delta_branch_power(self : DistNode) -> Phasor {
  self.s_delta
}

///|
/// 两绕组变压器支路参数：变比 + 漏阻抗。
///
/// 口径（标幺值，与全库一致）：
/// - `ratio` 为副边 / 原边的非额定变比 k，空载时 `V_sec ≈ k · V_pri`；
///   k=1 表示额定变比、无变比偏移；
/// - `phase_ratio` 非 `None` 时逐相覆盖 `ratio`：三台单相调节器各挂一相，
///   每相 tap 可以不同（IEEE 13 的 reg1/2/3 就是这样）。`None` 表示三相共用
///   `ratio`，旧行为不变；
/// - `z` 为归算到副边（下游侧）的漏阻抗 3x3 矩阵；
/// - `shift_deg` 为组别相移（度，正序 +θ、负序 −θ），0 表示不建模相移；
/// - `zero_seq_blocked` 为真时按 Δ-Δ / Δ 侧无零序通路处理：电压与电流
///   在变比折算前都先投影掉零序分量（`dist/txshift.mbt`），零序既不传压也不传流；
/// - 不建励磁支路。
pub struct TxSpec {
  ratio : Double
  z : Z3
  enabled : Bool
  shift_deg : Double
  phase_ratio : Phasor?
  zero_seq_blocked : Bool
}

///|
/// 非变压器支路的占位参数：变比 1、相移 0、阻抗不参与计算。
pub fn TxSpec::disabled() -> TxSpec {
  let zero = @model.cx(0.0, 0.0)
  {
    ratio: 1.0,
    z: z3_diag(zero, zero, zero),
    enabled: false,
    shift_deg: 0.0,
    phase_ratio: None,
    zero_seq_blocked: false,
  }
}

///|
/// 构造变压器参数。变比必须是正的有限数；漏阻抗三个自阻抗不能全为零
/// （全零等于理想变比，没有漏压降，那是纯变比节点而不是变压器支路）。
pub fn TxSpec::new(ratio : Double, z : Z3) -> Result[TxSpec, String] {
  if ratio != ratio || ratio <= 0.0 || ratio > 1.0e308 {
    return Err("transformer ratio must be a positive finite number")
  }
  let all_zero = z.aa.re == 0.0 &&
    z.aa.im == 0.0 &&
    z.bb.re == 0.0 &&
    z.bb.im == 0.0 &&
    z.cc.re == 0.0 &&
    z.cc.im == 0.0
  if all_zero {
    return Err("transformer leakage impedance must not be all zero")
  }
  Ok({
    ratio,
    z,
    enabled: true,
    shift_deg: 0.0,
    phase_ratio: None,
    zero_seq_blocked: false,
  })
}

///|
/// 组别相移（度）：正序旋转，负序反向；0 表示按纯变比处理。
pub fn TxSpec::phase_shift_deg(self : TxSpec) -> Double {
  self.shift_deg
}

///|
/// 复制变压器参数并设置组别相移；非有限角度直接返回原值（不抛错，便于读档时容错）。
/// 正序按 +deg、负序按 −deg 旋转，零序不动，详见 `dist/txshift.mbt`。
pub fn TxSpec::with_phase_shift(self : TxSpec, deg : Double) -> TxSpec {
  if deg != deg || deg.abs() > 1.0e308 {
    return self
  }
  {
    ratio: self.ratio,
    z: self.z,
    enabled: self.enabled,
    shift_deg: deg,
    phase_ratio: self.phase_ratio,
    zero_seq_blocked: self.zero_seq_blocked,
  }
}

///|
/// 逐相变比（三台单相调节器各挂一相）。三个分量都必须是正的有限数，否则
/// 原值返回（读档容错口径，与 `with_phase_shift` 一致）。
pub fn TxSpec::with_phase_ratios(self : TxSpec, r : Phasor) -> TxSpec {
  let ok = fn(z : @model.Cx) -> Bool {
    let v = z.re()
    v == v && v > 0.0 && v <= 1.0e308 && z.im() == 0.0
  }
  if !(ok(r.a()) && ok(r.b()) && ok(r.c())) {
    return self
  }
  {
    ratio: self.ratio,
    z: self.z,
    enabled: self.enabled,
    shift_deg: self.shift_deg,
    phase_ratio: Some(r),
    zero_seq_blocked: self.zero_seq_blocked,
  }
}

///|
/// Δ-Δ / Δ 侧无零序通路：电压与电流折算时投影掉零序分量。
pub fn TxSpec::with_zero_sequence_blocked(
  self : TxSpec,
  blocked : Bool,
) -> TxSpec {
  {
    ratio: self.ratio,
    z: self.z,
    enabled: self.enabled,
    shift_deg: self.shift_deg,
    phase_ratio: self.phase_ratio,
    zero_seq_blocked: blocked,
  }
}

///|
/// 该变压器是否阻断零序（Δ-Δ 接线）。
pub fn TxSpec::zero_sequence_blocked(self : TxSpec) -> Bool {
  self.zero_seq_blocked
}

///|
/// 逐相变比；`None` 表示三相共用标量 `ratio`。
pub fn TxSpec::phase_ratio(self : TxSpec) -> Phasor? {
  self.phase_ratio
}

///|
/// 某一相（0=a、1=b、2=c）实际生效的变比：有逐相值时用它，否则用标量。
pub fn TxSpec::ratio_of(self : TxSpec, phase : Int32) -> Double {
  match self.phase_ratio {
    None => self.ratio
    Some(r) =>
      match phase {
        0 => r.a().re()
        1 => r.b().re()
        _ => r.c().re()
      }
  }
}

///|
pub fn TxSpec::ratio(self : TxSpec) -> Double {
  self.ratio
}

///|
pub fn TxSpec::z(self : TxSpec) -> Z3 {
  self.z
}

///|
pub fn TxSpec::enabled(self : TxSpec) -> Bool {
  self.enabled
}

///|
/// 支路逐相投切状态：`true` 为合闸（导通），`false` 为断开（缺相 / 断线）。
pub struct Switch {
  a : Bool
  b : Bool
  c : Bool
}

///|
/// 三相全合闸（普通线路默认状态）。
pub fn Switch::closed() -> Switch {
  { a: true, b: true, c: true, }
}

///|
/// 断开指定相（0=a，1=b，2=c），其余保持；返回新状态。
pub fn Switch::open_phase(self : Switch, phase : Int32) -> Switch {
  match phase {
    0 => { a: false, b: self.b, c: self.c, }
    1 => { a: self.a, b: false, c: self.c, }
    _ => { a: self.a, b: self.b, c: false, }
  }
}

///|
pub fn Switch::a(self : Switch) -> Bool {
  self.a
}

///|
pub fn Switch::b(self : Switch) -> Bool {
  self.b
}

///|
pub fn Switch::c(self : Switch) -> Bool {
  self.c
}

///|
/// 配电支路：from → to，3x3 复阻抗矩阵；可选挂变压器参数与逐相投切状态。
pub struct DistEdge {
  from_id : Int32
  to_id : Int32
  z : Z3
  tx : TxSpec
  sw : Switch
}

///|
/// 普通线路支路（无变压器、三相全合闸）。
pub fn DistEdge::make(from_id : Int32, to_id : Int32, z : Z3) -> DistEdge {
  { from_id, to_id, z, tx: TxSpec::disabled(), sw: Switch::closed(), }
}

///|
/// 变压器支路：漏阻抗用 `tx.z`，线路参数 `z` 不参与计算；变比与漏阻抗来自 `tx`。
pub fn DistEdge::make_tx(
  from_id : Int32,
  to_id : Int32,
  tx : TxSpec,
) -> DistEdge {
  let zero = @model.cx(0.0, 0.0)
  { from_id, to_id, z: z3_diag(zero, zero, zero), tx, sw: Switch::closed(), }
}

///|
/// 复制支路并替换变压器变比（OLTC 调档时用，漏阻抗、组别相移与端点不变）。
pub fn DistEdge::with_ratio(self : DistEdge, ratio : Double) -> DistEdge {
  let tx = {
    ratio,
    z: self.tx.z(),
    enabled: true,
    shift_deg: self.tx.phase_shift_deg(),
    phase_ratio: self.tx.phase_ratio(),
    zero_seq_blocked: self.tx.zero_sequence_blocked(),
  }
  { from_id: self.from_id, to_id: self.to_id, z: self.z, tx, sw: self.sw, }
}

///|
/// 复制支路并替换为逐相变比（分相独立调压时用；同时清掉标量 `ratio` 的主导地位，
/// 但保留它作为三相回退值）。
pub fn DistEdge::with_phase_ratios(self : DistEdge, r : Phasor) -> DistEdge {
  {
    from_id: self.from_id,
    to_id: self.to_id,
    z: self.z,
    tx: self.tx.with_phase_ratios(r),
    sw: self.sw,
  }
}

///|
/// 复制支路并替换逐相投切状态。
pub fn DistEdge::with_switch(self : DistEdge, sw : Switch) -> DistEdge {
  { from_id: self.from_id, to_id: self.to_id, z: self.z, tx: self.tx, sw, }
}

///|
pub fn DistEdge::from_id(self : DistEdge) -> Int32 {
  self.from_id
}

///|
pub fn DistEdge::to_id(self : DistEdge) -> Int32 {
  self.to_id
}

///|
pub fn DistEdge::z(self : DistEdge) -> Z3 {
  self.z
}

///|
pub fn DistEdge::tx(self : DistEdge) -> TxSpec {
  self.tx
}

///|
pub fn DistEdge::sw(self : DistEdge) -> Switch {
  self.sw
}

///|
/// 三相辐射状配电网络：母线表 + 支路表 + 根母线编号与根三相电压。
pub struct DistNet {
  nodes : Array[DistNode]
  edges : Array[DistEdge]
  root_id : Int32
  v_root : Phasor
  source_z : Z3
}

///|
/// 构造网络。合法性（编号唯一、辐射状、连通、根存在）由 topology 校验，
/// 本构造只负责打包。
pub fn DistNet::make(
  nodes : Array[DistNode],
  edges : Array[DistEdge],
  root_id : Int32,
  v_root : Phasor,
) -> DistNet {
  let zero = @model.cx(0.0, 0.0)
  { nodes, edges, root_id, v_root, source_z: z3_diag(zero, zero, zero), }
}

///|
/// 复制网络并设置源串联阻抗（接在理想源与根母线之间，3x3 p.u.）。
pub fn DistNet::with_source_impedance(self : DistNet, source_z : Z3) -> DistNet {
  {
    nodes: self.nodes,
    edges: self.edges,
    root_id: self.root_id,
    v_root: self.v_root,
    source_z,
  }
}

///|
/// 源串联阻抗（默认全零，即根母线为理想 1.0 p.u.）。
pub fn DistNet::source_impedance(self : DistNet) -> Z3 {
  self.source_z
}

///|
pub fn DistNet::node_count(self : DistNet) -> Int32 {
  self.nodes.length()
}

///|
pub fn DistNet::nodes(self : DistNet) -> Array[DistNode] {
  self.nodes
}

///|
pub fn DistNet::edge_count(self : DistNet) -> Int32 {
  self.edges.length()
}

///|
pub fn DistNet::node_at(self : DistNet, i : Int32) -> DistNode {
  self.nodes[i]
}

///|
pub fn DistNet::edge_at(self : DistNet, k : Int32) -> DistEdge {
  self.edges[k]
}

///|
pub fn DistNet::root_id(self : DistNet) -> Int32 {
  self.root_id
}

///|
pub fn DistNet::v_root(self : DistNet) -> Phasor {
  self.v_root
}

///|
/// 按外部编号查内部下标，找不到返回 None。
pub fn DistNet::find_index(self : DistNet, id : Int32) -> Int32? {
  let n = self.nodes.length()
  let mut i = 0
  while i < n {
    if self.nodes[i].id == id {
      return Some(i)
    }
    i += 1
  }
  None
}
