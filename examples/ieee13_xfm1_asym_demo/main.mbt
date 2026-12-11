///|
/// xfm1 逐绕组 %R 不等的变体（%Rs=[0.55,0.85] → 串联总 %R=1.4）：
/// 输出格式与 examples/ieee13_xfm1_demo 完全一致，供
/// scripts/check_ieee13_xfm1_opendss.py 用同一套解析逐相 / 逐 kV 比较。
fn main {
  let net = @dist.case_ieee13_xfm1_asym_profile()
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
