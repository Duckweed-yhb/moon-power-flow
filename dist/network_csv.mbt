// dist/network_csv.mbt — CSV 网络输入（与 JSON 共用同一套语义校验）。
//
// 单位口径与 network_io.mbt 一致：只认标幺值（p.u.），负荷取用为正，电压角度
// 用弧度。CSV 解析只负责分节、分列与数值/布尔词法解析，拼成与 JSON 相同的
// 文档形状后交给 net_from_json_doc；未知节点、重复编号、负电阻、全零自阻抗、
// 非有限值、缺字段等语义失败路径与 JSON 输入完全相同，不另写一套判断。
//
// 支持的 CSV 结构（`#` 开头为注释，空行忽略）：
//
// ```csv
// [meta]
// root_id,vroot_mag,vroot_angle
// 1,1.0,0.0
// [nodes]
// id,pa,pb,pc,qa,qb,qc
// 1,0,0,0,0,0,0
// 2,0.05,0.05,0.05,0.01,0.01,0.01
// [edges]
// from,to,ra,xa,rb,xb,rc,xc,rab,xab,rac,xac,rbc,xbc,tx_ratio,shift_deg,sw_a,sw_b,sw_c
// 1,2,0.01,0.02,0.01,0.02,0.01,0.02,0,0,0,0,0,0,,,,true,true,true
// ```
//
// 限制：单元格内不支持引号内嵌逗号；本模块只做网络输入，潮流结果导出仍走
// JSON（`power_flow_result_to_json`）。

///|
fn meta_header() -> Array[String] {
  ["root_id", "vroot_mag", "vroot_angle"]
}

///|
fn node_header() -> Array[String] {
  ["id", "pa", "pb", "pc", "qa", "qb", "qc"]
}

///|
fn edge_header() -> Array[String] {
  [
    "from", "to", "ra", "xa", "rb", "xb", "rc", "xc", "rab", "xab", "rac", "xac",
    "rbc", "xbc", "tx_ratio", "shift_deg", "sw_a", "sw_b", "sw_c",
  ]
}

///|
/// 从 CSV 严格校验并构造网络；非法输入返回 Err 并带行 / 列定位说明。
pub fn dist_net_from_csv(input : String) -> Result[DistNet, String] {
  let meta_rows : Array[Array[String]] = []
  let node_rows : Array[Array[String]] = []
  let edge_rows : Array[Array[String]] = []
  let mut section : String? = None

  for raw in split_lines(input) {
    let t = raw.trim().to_owned()
    if t.is_empty() || t.has_prefix("#") {
      continue
    }
    if t == "[meta]" {
      section = Some("meta")
      continue
    }
    if t == "[nodes]" {
      section = Some("nodes")
      continue
    }
    if t == "[edges]" {
      section = Some("edges")
      continue
    }
    let cells = split_cells(t)
    match section {
      Some("meta") => meta_rows.push(cells)
      Some("nodes") => node_rows.push(cells)
      Some("edges") => edge_rows.push(cells)
      Some(_) => return Err("csv: unknown section state")
      None => return Err("csv: row appears before any section header: " + t)
    }
  }

  let meta = match parse_meta(meta_rows) {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  let nodes = match parse_node_rows(node_rows) {
    Ok(n) => n
    Err(e) => return Err(e)
  }
  let edges = match parse_edge_rows(edge_rows) {
    Ok(e) => e
    Err(e) => return Err(e)
  }

  let doc = assemble_doc(meta, nodes, edges)
  net_from_json_doc(doc)
}

// ---------- 行 / 列解析 ----------

///|
fn split_lines(input : String) -> Array[String] {
  let cleaned = input.replace_all(old="\r", new="")
  cleaned.split("\n").map(x => x.to_owned()).to_array()
}

///|
fn split_cells(line : String) -> Array[String] {
  line.split(",").map(x => x.trim().to_owned()).to_array()
}

///|
fn check_header(
  rows : Array[Array[String]],
  expected : Array[String],
  section : String,
) -> Result[Unit, String] {
  if rows.length() == 0 {
    return Err("csv: missing [" + section + "] section")
  }
  let header = rows[0]
  if header.length() != expected.length() {
    return Err(
      "csv: [" +
      section +
      "] header expects " +
      expected.length().to_string() +
      " columns, got " +
      header.length().to_string(),
    )
  }
  for i in 0..<expected.length() {
    if header[i] != expected[i] {
      return Err(
        "csv: [" +
        section +
        "] header column " +
        i.to_string() +
        " expects '" +
        expected[i] +
        "', got '" +
        header[i] +
        "'",
      )
    }
  }
  Ok(())
}

///|
fn check_row_width(
  cells : Array[String],
  expected : Int32,
  section : String,
  row : Int32,
) -> Result[Unit, String] {
  if cells.length() != expected {
    return Err(
      "csv: [" +
      section +
      "] row " +
      row.to_string() +
      " expects " +
      expected.to_string() +
      " columns, got " +
      cells.length().to_string(),
    )
  }
  Ok(())
}

///|
fn cell_number(
  cells : Array[String],
  idx : Int32,
  label : String,
) -> Result[Double, String] {
  let text = cells[idx]
  let x = @string.parse_double(text) catch {
    _ => return Err(label + ": '" + text + "' is not a number")
  }
  Ok(x)
}

///|
fn cell_optional_number(
  cells : Array[String],
  idx : Int32,
  label : String,
) -> Result[Double?, String] {
  let text = cells[idx].trim().to_owned()
  if text.is_empty() {
    return Ok(None)
  }
  match cell_number(cells, idx, label) {
    Ok(x) => Ok(Some(x))
    Err(e) => Err(e)
  }
}

///|
fn cell_bool(
  cells : Array[String],
  idx : Int32,
  label : String,
  default : Bool,
) -> Result[Bool, String] {
  let text = cells[idx].trim().to_owned()
  if text.is_empty() {
    return Ok(default)
  }
  match text {
    "true" | "1" => Ok(true)
    "false" | "0" => Ok(false)
    _ => Err(label + ": '" + text + "' is not a boolean (true/false)")
  }
}

// ---------- 各分节构造 ----------

///|
priv struct Meta {
  root_id : Int32
  mag : Double
  angle : Double
}

///|
fn parse_meta(rows : Array[Array[String]]) -> Result[Meta, String] {
  match check_header(rows, meta_header(), "meta") {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  if rows.length() < 2 {
    return Err("csv: [meta] missing data row")
  }
  let cells = rows[1]
  match check_row_width(cells, meta_header().length(), "meta", 1) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let root_id = match cell_number(cells, 0, "meta.root_id") {
    Ok(x) => {
      if x != x.trunc() {
        return Err("meta.root_id must be an integer node id")
      }
      x.to_int()
    }
    Err(e) => return Err(e)
  }
  let mag = match cell_number(cells, 1, "meta.vroot_mag") {
    Ok(x) => x
    Err(e) => return Err(e)
  }
  let angle = match cell_number(cells, 2, "meta.vroot_angle") {
    Ok(x) => x
    Err(e) => return Err(e)
  }
  Ok({ root_id, mag, angle, })
}

///|
fn parse_node_rows(
  rows : Array[Array[String]],
) -> Result[Array[@json.Json], String] {
  match check_header(rows, node_header(), "nodes") {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let out : Array[@json.Json] = []
  for r in 1..<rows.length() {
    let cells = rows[r]
    let label = "nodes[" + r.to_string() + "]"
    match check_row_width(cells, node_header().length(), "nodes", r) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
    let id = match cell_number(cells, 0, label + ".id") {
      Ok(x) => {
        if x != x.trunc() {
          return Err(label + ".id must be an integer node id")
        }
        x.to_int()
      }
      Err(e) => return Err(e)
    }
    let pa = match cell_number(cells, 1, label + ".pa") {
      Ok(x) => x
      Err(e) => return Err(e)
    }
    let pb = match cell_number(cells, 2, label + ".pb") {
      Ok(x) => x
      Err(e) => return Err(e)
    }
    let pc = match cell_number(cells, 3, label + ".pc") {
      Ok(x) => x
      Err(e) => return Err(e)
    }
    let qa = match cell_number(cells, 4, label + ".qa") {
      Ok(x) => x
      Err(e) => return Err(e)
    }
    let qb = match cell_number(cells, 5, label + ".qb") {
      Ok(x) => x
      Err(e) => return Err(e)
    }
    let qc = match cell_number(cells, 6, label + ".qc") {
      Ok(x) => x
      Err(e) => return Err(e)
    }
    let load = @json.Json::object(
      jmap([
        ("a", power_json(pa, qa)),
        ("b", power_json(pb, qb)),
        ("c", power_json(pc, qc)),
      ]),
    )
    let obj : Map[String, @json.Json] = Map([])
    obj["id"] = @json.Json::number(id.to_double())
    obj["load"] = load
    out.push(@json.Json::object(obj))
  }
  Ok(out)
}

///|
fn parse_edge_rows(
  rows : Array[Array[String]],
) -> Result[Array[@json.Json], String] {
  match check_header(rows, edge_header(), "edges") {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let out : Array[@json.Json] = []
  for r in 1..<rows.length() {
    let cells = rows[r]
    let label = "edges[" + r.to_string() + "]"
    match check_row_width(cells, edge_header().length(), "edges", r) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
    let from = match cell_number(cells, 0, label + ".from") {
      Ok(x) => {
        if x != x.trunc() {
          return Err(label + ".from must be an integer node id")
        }
        x.to_int()
      }
      Err(e) => return Err(e)
    }
    let to = match cell_number(cells, 1, label + ".to") {
      Ok(x) => {
        if x != x.trunc() {
          return Err(label + ".to must be an integer node id")
        }
        x.to_int()
      }
      Err(e) => return Err(e)
    }
    let z = match parse_row_z3(cells, label) {
      Ok(z) => z
      Err(e) => return Err(e)
    }
    let tx_ratio = match cell_optional_number(cells, 14, label + ".tx_ratio") {
      Ok(x) => x
      Err(e) => return Err(e)
    }
    let shift = match cell_optional_number(cells, 15, label + ".shift_deg") {
      Ok(x) => x
      Err(e) => return Err(e)
    }
    let sw_a = match cell_bool(cells, 16, label + ".sw_a", true) {
      Ok(b) => b
      Err(e) => return Err(e)
    }
    let sw_b = match cell_bool(cells, 17, label + ".sw_b", true) {
      Ok(b) => b
      Err(e) => return Err(e)
    }
    let sw_c = match cell_bool(cells, 18, label + ".sw_c", true) {
      Ok(b) => b
      Err(e) => return Err(e)
    }

    let obj : Map[String, @json.Json] = Map([])
    obj["from"] = @json.Json::number(from.to_double())
    obj["to"] = @json.Json::number(to.to_double())
    obj["z"] = z
    match tx_ratio {
      Some(ratio) => {
        let tx_obj : Map[String, @json.Json] = Map([])
        tx_obj["ratio"] = @json.Json::number(ratio)
        match shift {
          Some(deg) => tx_obj["shift_deg"] = @json.Json::number(deg)
          None => ()
        }
        tx_obj["z"] = z
        obj["tx"] = @json.Json::object(tx_obj)
      }
      None => obj["tx"] = @json.Json::null()
    }
    obj["switch"] = @json.Json::object(
      jmap([
        ("a", @json.Json::boolean(sw_a)),
        ("b", @json.Json::boolean(sw_b)),
        ("c", @json.Json::boolean(sw_c)),
      ]),
    )
    out.push(@json.Json::object(obj))
  }
  Ok(out)
}

///|
fn parse_row_z3(
  cells : Array[String],
  label : String,
) -> Result[@json.Json, String] {
  let aa = match impedance_json(cells, 2, 3, label + ".aa") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let bb = match impedance_json(cells, 4, 5, label + ".bb") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let cc = match impedance_json(cells, 6, 7, label + ".cc") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let ab = match impedance_json(cells, 8, 9, label + ".ab") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let ac = match impedance_json(cells, 10, 11, label + ".ac") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let bc = match impedance_json(cells, 12, 13, label + ".bc") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  Ok(
    @json.Json::object(
      jmap([
        ("aa", aa),
        ("bb", bb),
        ("cc", cc),
        ("ab", ab),
        ("ac", ac),
        ("bc", bc),
      ]),
    ),
  )
}

// ---------- 文档组装 ----------

///|
fn assemble_doc(
  meta : Meta,
  nodes : Array[@json.Json],
  edges : Array[@json.Json],
) -> @json.Json {
  let pi = 3.141592653589793
  let v_root = @json.Json::object(
    jmap([
      ("a", mag_angle_json(meta.mag, meta.angle)),
      ("b", mag_angle_json(meta.mag, meta.angle - 2.0 * pi / 3.0)),
      ("c", mag_angle_json(meta.mag, meta.angle + 2.0 * pi / 3.0)),
    ]),
  )
  let units : Map[String, @json.Json] = Map([])
  units["power"] = @json.Json::string("pu")
  units["voltage"] = @json.Json::string("pu")

  let root : Map[String, @json.Json] = Map([])
  root["schema"] = @json.Json::string("moon-power-flow/dist-net/1")
  root["units"] = @json.Json::object(units)
  root["root_id"] = @json.Json::number(meta.root_id.to_double())
  root["v_root"] = v_root
  root["nodes"] = @json.Json::array(nodes)
  root["edges"] = @json.Json::array(edges)
  @json.Json::object(root)
}

// ---------- 小辅助 ----------

///|
fn jmap(kv : Array[(String, @json.Json)]) -> Map[String, @json.Json] {
  let m : Map[String, @json.Json] = Map([])
  for pair in kv {
    m[pair.0] = pair.1
  }
  m
}

///|
fn power_json(p : Double, q : Double) -> @json.Json {
  @json.Json::object(
    jmap([("p", @json.Json::number(p)), ("q", @json.Json::number(q))]),
  )
}

///|
fn mag_angle_json(mag : Double, angle : Double) -> @json.Json {
  @json.Json::object(
    jmap([
      ("mag", @json.Json::number(mag)),
      ("angle", @json.Json::number(angle)),
    ]),
  )
}

///|
fn impedance_json(
  cells : Array[String],
  r_idx : Int32,
  x_idx : Int32,
  label : String,
) -> Result[@json.Json, String] {
  let r = match cell_number(cells, r_idx, label + ".r") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let x = match cell_number(cells, x_idx, label + ".x") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  Ok(
    @json.Json::object(
      jmap([("r", @json.Json::number(r)), ("x", @json.Json::number(x))]),
    ),
  )
}
