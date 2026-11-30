///|
fn main {
  let net = @dist.case_ieee4_yy_tap_105()
  let topo = @dist.build_topology(net).unwrap()
  let result = @dist.sweep(net, topo, 1.0e-11, 200).unwrap()
  let names = ["sourcebus", "n2", "n3", "n4"]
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
  }
}
