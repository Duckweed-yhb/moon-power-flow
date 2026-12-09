///|
/// IEEE 13 xfm1 跨基准剖面：14 个母线（含 634），逐母逐相打印 p.u. 模长与相角。
///
/// 634 的 p.u. 电压落在副边 0.48 kV 基准上，与 OpenDSS `Bus.puVmagAngle`
/// 同口径；另外打印一行 634 的物理读数（kV LN / A），证明跨基准换算不只是
/// 换了个标尺，而是能读回工程量。
fn main {
  let net = @dist.case_ieee13_xfm1_profile()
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
    // 相角行（弧度）：首字段 `ang` 不是母线名，模长解析器会跳过。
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
  // 副边物理读数：相电压 kV LN。基准 0.48 kV LL → 0.2771 kV LN。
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
