// dist/result_csv.mbt — 潮流结果 CSV 导出（字段与结果 JSON 一一对应）。
//
// 单位口径与 network_io.mbt 一致：功率、电压均为标幺值（p.u.），不输出 MW/Mvar
// 物理单位；相角用弧度。变压器组别相移只在网络输入里以角度（shift_deg，度）出现，
// 结果 CSV 不重复导出。
//
// 分节式 CSV（`#` 注释、空行忽略）：
//
// ```csv
// [meta]
// schema,iterations,max_dv_pu
// moon-power-flow/result/1,5,8.132e-12
// [metrics]
// demand_active_pu,loss_active_pu,root_injection_active_pu,balance_residual_active_pu
// 0.9000,0.002017,0.9020,2.0e-12
// [nodes]
// id,v_a_mag,v_a_angle,v_b_mag,v_b_angle,v_c_mag,v_c_angle
// 1,1.0,0.0,0.9999,-2.0944,0.9999,2.0944
// [branches]
// from,to,i_a_mag,i_a_angle,i_b_mag,i_b_angle,i_c_mag,i_c_angle
// 1,2,0.12,-0.28,0.12,-2.37,0.12,1.89
// ```
//
// 引号规则：本模块导出的都是数值、整数标识与固定 schema 字符串，单元格不自然包含
// 逗号、引号或换行。解析端不支持引号包裹的单元格：任何单元格出现双引号 `"` 即
// 返回 Err（与网络输入 CSV 的限制口径一致），不在此处做 RFC 4180 的 `""` 转义
// 还原。需要在自由文本里携带逗号时，请使用结果 JSON。

///|
/// 导出一次潮流求解结果为分节式 CSV；字段、顺序与 `power_flow_result_to_json` 对应。
pub fn power_flow_result_to_csv(net : DistNet, solved : SweepOk) -> String {
  let demand = load_demand_active(net)
  let loss = total_loss_active(net, solved)
  let injection = root_injection_active(net, solved)
  let residual = injection - demand - loss

  let mut out = ""
  out = out + "[meta]\n"
  out = out + "schema,iterations,max_dv_pu\n"
  out = out +
    "moon-power-flow/result/1," +
    solved.iter().to_string() +
    "," +
    solved.max_dv().to_string() +
    "\n"

  out = out + "[metrics]\n"
  out = out +
    "demand_active_pu,loss_active_pu,root_injection_active_pu,balance_residual_active_pu\n"
  out = out +
    [demand, loss, injection, residual].map(x => x.to_string()).join(",") +
    "\n"

  out = out + "[nodes]\n"
  out = out + "id,v_a_mag,v_a_angle,v_b_mag,v_b_angle,v_c_mag,v_c_angle\n"
  for i in 0..<net.node_count() {
    let vals = phasor_mag_angle(solved.voltages()[i])
    out = out +
      net.node_at(i).id().to_string() +
      "," +
      vals.map(x => x.to_string()).join(",") +
      "\n"
  }

  out = out + "[branches]\n"
  out = out + "from,to,i_a_mag,i_a_angle,i_b_mag,i_b_angle,i_c_mag,i_c_angle\n"
  for k in 0..<net.edge_count() {
    let edge = net.edge_at(k)
    let vals = phasor_mag_angle(solved.branch_currents()[k])
    out = out +
      edge.from_id().to_string() +
      "," +
      edge.to_id().to_string() +
      "," +
      vals.map(x => x.to_string()).join(",") +
      "\n"
  }
  out
}

// ---------- 往返解析（用于导出前往返校验与手工回读） ----------

///|
/// 解析回读的结果 CSV；结构、表头、数值非法时返回 Err。数值口径与导出端一致。
pub fn power_flow_result_from_csv(input : String) -> Result[ResultCsv, String] {
  let mut section : String? = None
  let meta_rows : Array[Array[String]] = []
  let metric_rows : Array[Array[String]] = []
  let node_rows : Array[Array[String]] = []
  let branch_rows : Array[Array[String]] = []

  for raw in split_lines(input) {
    let t = raw.trim().to_owned()
    if t.is_empty() || t.has_prefix("#") {
      continue
    }
    if t == "[meta]" {
      section = Some("meta")
      continue
    }
    if t == "[metrics]" {
      section = Some("metrics")
      continue
    }
    if t == "[nodes]" {
      section = Some("nodes")
      continue
    }
    if t == "[branches]" {
      section = Some("branches")
      continue
    }
    let cells = split_cells(t)
    for cell in cells {
      if cell.contains("\"") {
        return Err(
          "result csv: quoted cells are not supported (free text belongs in JSON)",
        )
      }
    }
    match section {
      Some("meta") => meta_rows.push(cells)
      Some("metrics") => metric_rows.push(cells)
      Some("nodes") => node_rows.push(cells)
      Some("branches") => branch_rows.push(cells)
      Some(_) => return Err("result csv: unknown section state")
      None =>
        return Err("result csv: row appears before any section header: " + t)
    }
  }

  let meta = match parse_meta_rows(meta_rows) {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  let metrics = match parse_metric_rows(metric_rows) {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  let nodes = match result_parse_node_rows(node_rows) {
    Ok(n) => n
    Err(e) => return Err(e)
  }
  let branches = match parse_branch_rows(branch_rows) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let (schema, iterations, max_dv) = meta
  Ok(ResultCsv::{ schema, iterations, max_dv, metrics, nodes, branches, })
}

///|
/// 结果 CSV 回读结果：元信息、四项指标、逐节点电压与逐支路电流模角。
pub struct ResultCsv {
  schema : String
  iterations : Int32
  max_dv : Double
  metrics : Map[String, Double]
  nodes : Array[(Int32, Array[Double])]
  branches : Array[(Int32, Int32, Array[Double])]
}

///|
pub fn ResultCsv::schema(self : ResultCsv) -> String {
  self.schema
}

///|
pub fn ResultCsv::iterations(self : ResultCsv) -> Int32 {
  self.iterations
}

///|
pub fn ResultCsv::max_dv(self : ResultCsv) -> Double {
  self.max_dv
}

///|
pub fn ResultCsv::metrics(self : ResultCsv) -> Map[String, Double] {
  self.metrics
}

///|
/// 逐节点 `(id, [a_mag, a_angle, b_mag, b_angle, c_mag, c_angle])`，角度为弧度。
pub fn ResultCsv::nodes(self : ResultCsv) -> Array[(Int32, Array[Double])] {
  self.nodes
}

///|
/// 逐支路 `(from, to, [i_a_mag, i_a_angle, ...])`，角度为弧度。
pub fn ResultCsv::branches(
  self : ResultCsv,
) -> Array[(Int32, Int32, Array[Double])] {
  self.branches
}

// ---------- 各行解析 ----------

///|
fn result_meta_header() -> Array[String] {
  ["schema", "iterations", "max_dv_pu"]
}

///|
fn result_metric_header() -> Array[String] {
  [
    "demand_active_pu", "loss_active_pu", "root_injection_active_pu", "balance_residual_active_pu",
  ]
}

///|
fn result_node_header() -> Array[String] {
  ["id", "v_a_mag", "v_a_angle", "v_b_mag", "v_b_angle", "v_c_mag", "v_c_angle"]
}

///|
fn result_branch_header() -> Array[String] {
  [
    "from", "to", "i_a_mag", "i_a_angle", "i_b_mag", "i_b_angle", "i_c_mag", "i_c_angle",
  ]
}

///|
fn parse_meta_rows(
  rows : Array[Array[String]],
) -> Result[(String, Int32, Double), String] {
  match check_header(rows, result_meta_header(), "meta") {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  if rows.length() < 2 {
    return Err("result csv: [meta] missing data row")
  }
  let cells = rows[1]
  match check_row_width(cells, result_meta_header().length(), "meta", 1) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let iterations = match cell_int(cells, 1, "meta.iterations") {
    Ok(x) => x
    Err(e) => return Err(e)
  }
  let max_dv = match cell_finite(cells, 2, "meta.max_dv_pu") {
    Ok(x) => x
    Err(e) => return Err(e)
  }
  Ok((cells[0], iterations, max_dv))
}

///|
fn parse_metric_rows(
  rows : Array[Array[String]],
) -> Result[Map[String, Double], String] {
  match check_header(rows, result_metric_header(), "metrics") {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  if rows.length() < 2 {
    return Err("result csv: [metrics] missing data row")
  }
  let cells = rows[1]
  match check_row_width(cells, result_metric_header().length(), "metrics", 1) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let out : Map[String, Double] = Map([])
  for i in 0..<result_metric_header().length() {
    let value = match
      cell_finite(cells, i, "metrics." + result_metric_header()[i]) {
      Ok(x) => x
      Err(e) => return Err(e)
    }
    out[result_metric_header()[i]] = value
  }
  Ok(out)
}

///|
fn result_parse_node_rows(
  rows : Array[Array[String]],
) -> Result[Array[(Int32, Array[Double])], String] {
  match check_header(rows, result_node_header(), "nodes") {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let out : Array[(Int32, Array[Double])] = []
  for r in 1..<rows.length() {
    let cells = rows[r]
    let label = "nodes[" + r.to_string() + "]"
    match check_row_width(cells, result_node_header().length(), "nodes", r) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
    let id = match cell_int(cells, 0, label + ".id") {
      Ok(x) => x
      Err(e) => return Err(e)
    }
    let vals = match six_phasor_cells(cells, 1, label) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    out.push((id, vals))
  }
  Ok(out)
}

///|
fn parse_branch_rows(
  rows : Array[Array[String]],
) -> Result[Array[(Int32, Int32, Array[Double])], String] {
  match check_header(rows, result_branch_header(), "branches") {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let out : Array[(Int32, Int32, Array[Double])] = []
  for r in 1..<rows.length() {
    let cells = rows[r]
    let label = "branches[" + r.to_string() + "]"
    match
      check_row_width(cells, result_branch_header().length(), "branches", r) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
    let from = match cell_int(cells, 0, label + ".from") {
      Ok(x) => x
      Err(e) => return Err(e)
    }
    let to = match cell_int(cells, 1, label + ".to") {
      Ok(x) => x
      Err(e) => return Err(e)
    }
    let vals = match six_phasor_cells(cells, 2, label) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    out.push((from, to, vals))
  }
  Ok(out)
}

///|
fn six_phasor_cells(
  cells : Array[String],
  offset : Int32,
  label : String,
) -> Result[Array[Double], String] {
  let vals : Array[Double] = []
  for j in 0..<6 {
    let value = match
      cell_finite(cells, offset + j, label + ".phasor_" + j.to_string()) {
      Ok(x) => x
      Err(e) => return Err(e)
    }
    vals.push(value)
  }
  Ok(vals)
}

// ---------- 词法辅助 ----------

///|
fn cell_finite(
  cells : Array[String],
  idx : Int32,
  label : String,
) -> Result[Double, String] {
  let text = cells[idx]
  let x = @string.parse_double(text) catch {
    _ => return Err(label + ": '" + text + "' is not a number")
  }
  if x.is_nan() || x.is_inf() {
    return Err(label + ": must be a finite number")
  }
  Ok(x)
}

///|
fn cell_int(
  cells : Array[String],
  idx : Int32,
  label : String,
) -> Result[Int32, String] {
  let text = cells[idx]
  let x = @string.parse_int(text) catch {
    _ => return Err(label + ": '" + text + "' is not an integer")
  }
  Ok(x)
}

///|
fn phasor_mag_angle(v : Phasor) -> Array[Double] {
  [
    @model.cx_abs(v.a()),
    @model.cx_arg(v.a()),
    @model.cx_abs(v.b()),
    @model.cx_arg(v.b()),
    @model.cx_abs(v.c()),
    @model.cx_arg(v.c()),
  ]
}
