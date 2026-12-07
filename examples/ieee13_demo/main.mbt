///|
fn main {
  let net = @dist.case_ieee13_series_profile()
  let topo = @dist.build_topology(net).unwrap()
  let result = @dist.sweep(net, topo, 1.0e-10, 300).unwrap()
  let names = [
    "rg60", "632", "670", "671", "680", "633", "645", "646", "692", "675", "684",
    "611", "652",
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
}
