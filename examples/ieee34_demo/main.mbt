///|
/// IEEE 34 官方 Mod 2 全模型输出，供 `scripts/check_ieee34_opendss.py` 解析。
///
/// 格式：
///   `v <busname> <node> <|V| pu> <ang deg>`
///   `i <linename> <node> <|I| pu> <ang deg>`（方向统一为 OpenDSS Bus1->Bus2）
///   `metric iterations <n>` / `metric max_dv <x>`
///   `tap <regcontrol> <int>`

///|
fn deg(c : @model.Cx) -> Double {
  @model.cx_arg(c) * 180.0 / 3.141592653589793
}

///|
fn main {
  let inv = @dist.ieee34_counts()
  println(
    "counts buses=" +
    inv.buses().to_string() +
    " lines=" +
    inv.lines().to_string() +
    " transformers=" +
    inv.transformers().to_string() +
    " regulators=" +
    inv.regulators().to_string() +
    " regcontrols=" +
    inv.regcontrols().to_string() +
    " loads=" +
    inv.loads().to_string() +
    " loads_model1=" +
    inv.loads_model1().to_string() +
    " loads_model2=" +
    inv.loads_model2().to_string() +
    " loads_model5=" +
    inv.loads_model5().to_string() +
    " capacitors=" +
    inv.capacitors().to_string() +
    " loads_wye=" +
    inv.loads_wye().to_string() +
    " loads_delta=" +
    inv.loads_delta().to_string() +
    " loads_three_phase=" +
    inv.loads_three_phase().to_string() +
    " loads_single_phase=" +
    inv.loads_single_phase().to_string() +
    " regulator_banks=" +
    inv.regulator_banks().to_string() +
    " transformer_branches=" +
    inv.transformer_branches().to_string() +
    " network_edges=" +
    inv.network_edges().to_string() +
    " line_charging_edges=" +
    inv.line_charging_edges().to_string(),
  )
  println(
    "partial regulators_fixed_default_tap=" +
    inv.regulators_fixed_default_tap().to_string() +
    " regulators_dynamic=" +
    inv.regulators_dynamic().to_string() +
    " regcontrols_closed_loop=" +
    inv.regcontrols_closed_loop().to_string() +
    " loads_model1_constant_power=" +
    inv.loads_model1_constant_power().to_string() +
    " loads_model2_zip=" +
    inv.loads_model2_zip().to_string() +
    " loads_model5_zip=" +
    inv.loads_model5_zip().to_string() +
    " loads_zip_applied=" +
    inv.loads_zip_applied().to_string() +
    " source_series_impedance_modeled=" +
    inv.source_series_impedance_modeled().to_string() +
    " station_transformers_delta_wye=" +
    inv.station_transformers_delta_wye().to_string() +
    " station_transformers_wye_wye=" +
    inv.station_transformers_wye_wye().to_string(),
  )
  let run = match @dist.case_ieee34_regulated(100) {
    Ok(x) => x
    Err(e) => {
      println("err regcontrol " + e.describe())
      return
    }
  }
  let r = run.result()
  println("metric iterations " + r.iter().to_string())
  println("metric max_dv " + r.max_dv().to_string())
  println("metric control_iters " + run.control_iters().to_string())
  println(
    "metric control_converged " +
    (if run.converged() { 1 } else { 0 }).to_string(),
  )
  println("metric control_sweeps " + run.sweep_count().to_string())
  for spec in run.specs() {
    println("tap " + spec.name() + " " + spec.tap().to_string())
  }
  for i, spec in run.specs() {
    println(
      "vcomp " +
      spec.name() +
      " " +
      run.v_comp()[i].to_string() +
      " " +
      run.stopped()[i].describe(),
    )
  }
  let names = @dist.ieee34_bus_names()
  for i, name in names {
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
  }
  let lnames = @dist.ieee34_line_names()
  let signs = @dist.ieee34_line_sign()
  for k, name in lnames {
    let cur = r.branch_currents()[k]
    let sgn = signs[k]
    let ca = if sgn < 0 { @model.cx_neg(cur.a()) } else { cur.a() }
    let cb = if sgn < 0 { @model.cx_neg(cur.b()) } else { cur.b() }
    let cc = if sgn < 0 { @model.cx_neg(cur.c()) } else { cur.c() }
    println(
      "i " +
      name +
      " 1 " +
      @model.cx_abs(ca).to_string() +
      " " +
      deg(ca).to_string(),
    )
    println(
      "i " +
      name +
      " 2 " +
      @model.cx_abs(cb).to_string() +
      " " +
      deg(cb).to_string(),
    )
    println(
      "i " +
      name +
      " 3 " +
      @model.cx_abs(cc).to_string() +
      " " +
      deg(cc).to_string(),
    )
  }
}
