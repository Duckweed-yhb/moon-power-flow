///|
/// IEEE 13 xfm1 跨基准 + 三角负荷剖面：14 个母线（含 634）。
/// 671/646/692 按官方 `conn=delta` 经 `s_delta` 接入，634 侧仍为三相星形负荷。
/// 输出格式与 `ieee13_xfm1_demo` 一致，供同一个对照脚本按变体切换。
fn main {
  let net = @dist.case_ieee13_xfm1_delta_profile()
  let topo = @dist.build_topology(net).unwrap()
  let result = @dist.sweep(net, topo, 1.0e-10, 300).unwrap()
  let names = [
    "rg60", "632", "670", "671", "680", "633", "645", "646", "692", "675", "684",
    "611", "652", "634",
  ]
  for i, voltage in result.voltages() {
    println(
      names[i] +
      " " +
      @model.cx_abs(voltage.a()).to_string() +
      " " +
      @model.cx_abs(voltage.b()).to_string() +
      " " +
      @model.cx_abs(voltage.c()).to_string(),
    )
    println(
      "ang " +
      names[i] +
      " " +
      @model.cx_arg(voltage.a()).to_string() +
      " " +
      @model.cx_arg(voltage.b()).to_string() +
      " " +
      @model.cx_arg(voltage.c()).to_string(),
    )
  }
  let sec = @dist.ieee13_secondary_zone()
  let v634 = result.voltages()[13]
  println(
    "kv634 " +
    (sec.phase_voltage_kv() * @model.cx_abs(v634.a())).to_string() +
    " " +
    (sec.phase_voltage_kv() * @model.cx_abs(v634.b())).to_string() +
    " " +
    (sec.phase_voltage_kv() * @model.cx_abs(v634.c())).to_string(),
  )
  println("ibase634 " + sec.current_base_a().to_string())
}
