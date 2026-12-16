///|
/// 回归：IEEE 123 三个生成子集里的开关线 sw1（edges[1]）等效 3x3 阻抗必须等于
/// OpenDSS `Lines.RMatrix()` × `Length` / Z_base：
///   RMatrix 每单位长度 0.001 Ω、Length=0.001 mi → 总 1e-6 Ω；
///   Z_base = 4.16² / 5 = 3.46112 Ω → 2.889238e-7 p.u.。
/// 旧 `gen_ieee123_subset.py` 把硬编码 `r1=1e-3 Ω` 当成总电阻，放大了 1000 倍；
/// 2026-12-17 依据 cmatrix 对照记录修复（见 docs/evidence/2026-12-17-ieee123-cmatrix/）。
test "ieee123 sw1 impedance matches OpenDSS RMatrix x Length" {
  let expected_r = 0.001 * 0.001 / (4.16 * 4.16 / 5.0)
  let i_a = @dist.phasor(
    @model.cx(1.0, 0.0),
    @model.cx(0.0, 0.0),
    @model.cx(0.0, 0.0),
  )
  let cases = [
    ("subset", @dist.case_ieee123_subset()),
    ("imbalance", @dist.case_ieee123_imbalance()),
    ("imbalance_multi", @dist.case_ieee123_imbalance_multi()),
  ]
  for item in cases {
    let name = item.0
    let net = item.1
    let v = net.edge_at(1).z().mul(i_a)
    let diff = @model.cx_abs(@model.cx_sub(v.a(), @model.cx(expected_r, 0.0)))
    // 生成器按 12 位小数舍入（2.88924e-7），舍入误差 1.8e-13 p.u.；
    // 旧的 1000 倍换算错误是 2.886e-4 p.u.，取 1e-12 仍能稳定捕获。
    if diff > 1.0e-12 {
      abort(name + " sw1 Zaa mismatch: |d| = " + diff.to_string())
    }
    if @model.cx_abs(v.b()) > 1.0e-18 || @model.cx_abs(v.c()) > 1.0e-18 {
      abort(name + " sw1 mutual impedance should be zero")
    }
  }
}
