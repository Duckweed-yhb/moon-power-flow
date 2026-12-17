///|
/// IEEE 123 官方不平衡子集（单相负荷 S66c）的输出，供
/// `scripts/check_ieee123_imbalance.py` 解析。
///
/// 格式：
///   `v <busname> <node> <|V| pu> <ang deg>`
///   `i <linename> <node> <|I| pu> <ang deg>`
///   `i0 <linename> <|I0| pu> <ang deg>`
///   `vuf <busname> <percent>`

///|
fn deg(c : @model.Cx) -> Double {
  @model.cx_arg(c) * 180.0 / 3.141592653589793
}

///|
fn main {
  let charging_off = match @env.get_env_var("IEEE123_CMATRIX") {
    Some(v) => v == "off"
    None => false
  }
  let net = if charging_off {
    @dist.case_ieee123_imbalance_no_charging()
  } else {
    @dist.case_ieee123_imbalance()
  }
  let topo = match @dist.build_topology(net) {
    Ok(t) => t
    Err(e) => {
      println("err topology " + e.describe())
      return
    }
  }
  let r = match @dist.sweep(net, topo, 1.0e-12, 200) {
    Ok(x) => x
    Err(e) => {
      println("err sweep " + e.describe())
      return
    }
  }
  let bus_names = [
    "150", "150r", "149", "1", "7", "8", "13", "152", "52", "53", "54", "57", "60",
    "62", "63", "64", "65", "66",
  ]
  let line_names = [
    "sw1", "l115", "l3", "l7", "l10", "sw2", "l116", "l52", "l53", "l55", "l58",
    "l61", "l62", "l63", "l64", "l65",
  ]
  for i, name in bus_names {
    let v = r.voltages()[i]
    println(
      "v " +
      name +
      " 1 " +
      @model.cx_abs(v.a()).to_string() +
      " " +
      deg(v.a()).to_string(),
    )
    println(
      "v " +
      name +
      " 2 " +
      @model.cx_abs(v.b()).to_string() +
      " " +
      deg(v.b()).to_string(),
    )
    println(
      "v " +
      name +
      " 3 " +
      @model.cx_abs(v.c()).to_string() +
      " " +
      deg(v.c()).to_string(),
    )
    println(
      "vuf " + name + " " + @dist.voltage_unbalance_percent(v).to_string(),
    )
  }
  // edges[0] 是 reg1a 变压器支路，线路从 edges[1] 开始
  for k, name in line_names {
    let cur = r.branch_currents()[k + 1]
    println(
      "i " +
      name +
      " 1 " +
      @model.cx_abs(cur.a()).to_string() +
      " " +
      deg(cur.a()).to_string(),
    )
    println(
      "i " +
      name +
      " 2 " +
      @model.cx_abs(cur.b()).to_string() +
      " " +
      deg(cur.b()).to_string(),
    )
    println(
      "i " +
      name +
      " 3 " +
      @model.cx_abs(cur.c()).to_string() +
      " " +
      deg(cur.c()).to_string(),
    )
    let i0 = @dist.zero_seq_current(cur)
    println(
      "i0 " +
      name +
      " 0 " +
      @model.cx_abs(i0).to_string() +
      " " +
      deg(i0).to_string(),
    )
  }
  println("metric iterations " + r.iter().to_string())
}
