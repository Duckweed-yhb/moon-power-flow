// dist/delta.mbt — 三角（delta）接法负荷的支路电流与线注入换算。
//
// 三角支路由线电压驱动，不复用星形的相电压方程。设三条支路复功率（取用为正）
// 为 S_ab / S_bc / S_ca，线电压 V_ab = Va − Vb，其余类推：
//
//   S_xy = V_xy · I_xy*  ⇒  I_xy = conj(S_xy) / conj(V_xy)
//
// 支路电流换算成节点线注入（取用方向，从线路流入负荷）：
//
//   I_a = I_ab − I_ca
//   I_b = I_bc − I_ab
//   I_c = I_ca − I_bc
//
// 只有一两条支路有负荷时，其余支路电流取零；两相三角（如 b-c、c-a）就是
// 单支路差流，缺失相注入为零。断开相由调用方按 supplied 开关置零。

///|
/// 单条三角支路电流；支路无负荷或线电压近似为零时返回零，避免 0/0 出 NaN。
fn branch_current(s : @model.Cx, v_branch : @model.Cx) -> @model.Cx {
  if s.re == 0.0 && s.im == 0.0 {
    return @model.cx(0.0, 0.0)
  }
  if @model.cx_abs(v_branch) < 1.0e-12 {
    return @model.cx(0.0, 0.0)
  }
  @model.cx_div(@model.cx_conj(s), @model.cx_conj(v_branch))
}

///|
/// 三角支路负荷换算到三相线电流（取用方向），`sw` 为逐相供电状态。
pub fn delta_line_current(s_delta : Phasor, v : Phasor, sw : Switch) -> Phasor {
  let v_ab = @model.cx_sub(v.a(), v.b())
  let v_bc = @model.cx_sub(v.b(), v.c())
  let v_ca = @model.cx_sub(v.c(), v.a())
  let i_ab = branch_current(s_delta.a(), v_ab)
  let i_bc = branch_current(s_delta.b(), v_bc)
  let i_ca = branch_current(s_delta.c(), v_ca)
  let ia = @model.cx_sub(i_ab, i_ca)
  let ib = @model.cx_sub(i_bc, i_ab)
  let ic = @model.cx_sub(i_ca, i_bc)
  phasor(ia, ib, ic).apply_switch(sw)
}
