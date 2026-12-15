///|
/// 显式四线制算例（3 母线 / 4 导体 / 根中性点直接接地）的逐导体输出。
///
/// 数据来自 `dist/fourwire_case.mbt`（由
/// `docs/evidence/2026-12-16-four-wire-reference/four_wire_case.json` 生成）。
/// 输入格式（供 `scripts/check_fourwire_opendss.py` 解析）：
///   `v <bus> <|Va|> <ang_a> <|Vb|> <ang_b> <|Vc|> <ang_c> <|Vn|> <ang_n>`  p.u. / 度
///   `i <line> <|Ia|> <ang_a> ... <|In|> <ang_n>`                            p.u. / 度
///   `metric iterations <n>` / `metric max_dv <x>`

///|
fn mag_ang(c : @model.Cx) -> String {
  @model.cx_abs(c).to_string() +
  " " +
  (@model.cx_arg(c) * 180.0 / 3.141592653589793).to_string()
}

///|
fn quad_line(tag : String, index : Int32, q : @dist.Quad) -> String {
  tag +
  " " +
  index.to_string() +
  " " +
  mag_ang(q.a()) +
  " " +
  mag_ang(q.b()) +
  " " +
  mag_ang(q.c()) +
  " " +
  mag_ang(q.n())
}

///|
fn main {
  let fw = match @dist.case_fourwire_demo() {
    Ok(x) => x
    Err(m) => {
      println("err " + m)
      return
    }
  }
  let r = match @dist.sweep4(fw, 1.0e-13, 200) {
    Ok(x) => x
    Err(e) => {
      println("err " + e.describe())
      return
    }
  }
  for i, q in r.voltages() {
    println(quad_line("v", i, q))
  }
  for k, q in r.branch_currents() {
    println(quad_line("i", k, q))
  }
  println("metric iterations " + r.iter().to_string())
  println("metric max_dv " + r.max_dv().to_string())
}
