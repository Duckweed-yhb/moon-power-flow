// dist/sequence.mbt — 零序通路与接地方式（四线制内核配套）。
//
// 对称分量分解本身已在 `dist/unbalance.mbt`（`symmetrical_components` / `rot_a` /
// `Seq`），本文件不重复实现，只补四线制需要的三样：
//   - 逆变换（序 → 相）；
//   - 零序电流 / 零序电压的快捷取值；
//   - 接地方式与「由 4x4 矩阵导出零序阻抗」的闭式关系。
//
// 零序口径（写明，免得被读成通用公式）：
//   相—中性点口径：零序电流 I0 = (Ia + Ib + Ic)/3 经中性线返回时，a 相对中性点的
//   零序压降除以 I0。对 a/b/c 自阻抗 Zs、相间平均互阻抗 Zm = (Z_ab+Z_ac+Z_bc)/3、
//   中性线自阻抗 Znn、根中性点接地阻抗 Zg 的线路，推得
//       Z0 = Zs + 2·Zm + 3·(Znn + Zg)
//   同杆相—中性互阻抗 Zmn 在「相—中性」口径里相消：它同时抬高相电压与中性点电压，
//   两者相减时抵消。与经典三线制结果一致：Znn → 0、Zg → 0 时 Z0 = Zs + 2·Zm。

///|
/// 逆变换：`(V0, V1, V2) → (Va, Vb, Vc)`。与 `symmetrical_components` 互为逆运算。
pub fn inverse_symmetrical_components(seq : Seq) -> Phasor {
  let a = rot_a()
  let a2 = @model.cx_mul(a, a)
  let va = @model.cx_add(@model.cx_add(seq.zero, seq.positive), seq.negative)
  let vb = @model.cx_add(
    @model.cx_add(seq.zero, @model.cx_mul(a2, seq.positive)),
    @model.cx_mul(a, seq.negative),
  )
  let vc = @model.cx_add(
    @model.cx_add(seq.zero, @model.cx_mul(a, seq.positive)),
    @model.cx_mul(a2, seq.negative),
  )
  phasor(va, vb, vc)
}

///|
/// 零序电流 `I0 = (Ia + Ib + Ic) / 3`。
pub fn zero_seq_current(i : Phasor) -> @model.Cx {
  @model.cx_scale(@model.cx_add(@model.cx_add(i.a(), i.b()), i.c()), 1.0 / 3.0)
}

///|
/// 零序电压 `V0 = (Va + Vb + Vc) / 3`（与 `zero_seq_current` 同一个线性组合）。
pub fn zero_seq_voltage(v : Phasor) -> @model.Cx {
  zero_seq_current(v)
}

///|
/// 中性点接地方式（四线制内核里用于根中性点；分支重复接地属后续里程碑）。
pub(all) enum Grounding {
  /// 直接接地：根中性点电压恒为 0。
  Solid
  /// 经阻抗接地：根中性点电压 = −Zg · I_n（I_n 为从中性线返回根的那一份电流）。
  Impedance(@model.Cx)
  /// 不接地：零序没有返回通路。`sweep4` 本轮只接受 `Solid` 与 `Impedance`，
  /// 遇到 `Isolated` 会返回错误而不是给一个看着像解的数。
  Isolated
}

///|
/// 接地阻抗；`Isolated` 返回 `None`（没有通路，不是 0 阻抗）。
pub fn Grounding::impedance(self : Grounding) -> @model.Cx? {
  match self {
    Solid => Some(@model.cx(0.0, 0.0))
    Impedance(z) => Some(z)
    Isolated => None
  }
}

///|
pub fn Grounding::describe(self : Grounding) -> String {
  match self {
    Solid => "solid"
    Impedance(z) => "impedance (" + @model.cx_abs(z).to_string() + " p.u.)"
    Isolated => "isolated"
  }
}

///|
/// 四线制线路的零序阻抗（相—中性点口径，见文件头推导）：
/// `Z0 = Zs + 2·Zm + 3·(Znn + Zg)`，`Zs` 取三相自阻抗平均、`Zm` 取三个相间互阻抗平均。
/// `Isolated` 返回 `None`：零序没有返回通路。
pub fn zero_seq_impedance(z4 : Z4, grounding : Grounding) -> @model.Cx? {
  let zg = match grounding.impedance() {
    Some(z) => z
    None => return None
  }
  let third = 1.0 / 3.0
  let zs = @model.cx_scale(
    @model.cx_add(@model.cx_add(z4.aa, z4.bb), z4.cc),
    third,
  )
  let zm = @model.cx_scale(
    @model.cx_add(@model.cx_add(z4.ab, z4.ac), z4.bc),
    third,
  )
  let two_zm = @model.cx_scale(zm, 2.0)
  let three = @model.cx_scale(@model.cx_add(z4.nn, zg), 3.0)
  Some(@model.cx_add(@model.cx_add(zs, two_zm), three))
}
