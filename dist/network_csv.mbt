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
  [
    "id", "pa", "pb", "pc", "qa", "qb", "qc", "ga", "gb", "gc", "ba", "bb", "bc",
    "dab_p", "dab_q", "dbc_p", "dbc_q", "dca_p", "dca_q",
  ]
}

///|
/// 旧版 7 列节点头（只有星形负荷）。读入端继续接受，缺的列按 0 补齐，
/// 这样 0.3.0 之前写出的 CSV 不会被并联导纳 / 三角负荷列打断。
fn legacy_node_header() -> Array[String] {
  ["id", "pa", "pb", "pc", "qa", "qb", "qc"]
}

///|
fn header_matches(header : Array[String], expected : Array[String]) -> Bool {
  if header.length() != expected.length() {
    return false
  }
  for i in 0..<expected.length() {
    if header[i] != expected[i] {
      return false
    }
  }
  true
}

///|
/// 取一格数值；列不存在时按 0（旧表头没有并联导纳 / 三角负荷列）。
/// 只有在 `[nodes]` 的行宽校验已经通过之后才允许出现「列不存在」，
/// 因此这里的 0 不是吞掉错误，而是旧格式的显式缺省。
fn row_number(
  cells : Array[String],
  idx : Int32,
  label : String,
) -> Result[Double, String] {
  if idx < cells.length() {
    cell_number(cells, idx, label)
  } else {
    Ok(0.0)
  }
}

///|
fn edge_header() -> Array[String] {
  [
    "from", "to", "ra", "xa", "rb", "xb", "rc", "xc", "rab", "xab", "rac", "xac",
    "rbc", "xbc", "tx_ratio", "shift_deg", "sw_a", "sw_b", "sw_c", "tx_ratio_b",
    "tx_ratio_c",
  ]
}

///|
/// 旧版 19 列支路头（只有单个 `tx_ratio`）。读入端继续接受，逐相变比按标量处理。
fn legacy_edge_header() -> Array[String] {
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

///|
fn parse_node_rows(
  rows : Array[Array[String]],
) -> Result[Array[@json.Json], String] {
  if rows.length() == 0 {
    return Err("csv: missing [nodes] section")
  }
  let header = rows[0]
  // 两种表头都接受：扩展 19 列（带并联导纳与三角负荷）与旧 7 列。
  let cols = if header_matches(header, node_header()) {
    node_header()
  } else if header_matches(header, legacy_node_header()) {
    legacy_node_header()
  } else {
    return Err(
      "csv: [nodes] header must be the 19-column form (" +
      node_header().join(",") +
      ") or the legacy 7-column form (" +
      legacy_node_header().join(",") +
      ")",
    )
  }
  let out : Array[@json.Json] = []
  for r in 1..<rows.length() {
    let cells = rows[r]
    let label = "nodes[" + r.to_string() + "]"
    match check_row_width(cells, cols.length(), "nodes", r) {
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
    let v : Array[Double] = []
    // 固定按扩展表头的列数收集：旧表头缺的列由 `row_number` 补 0，
    // 这样下面的下标布局在两种表头下都成立。
    for j in 1..<node_header().length() {
      let x = match row_number(cells, j, label + "." + node_header()[j]) {
        Ok(y) => y
        Err(e) => return Err(e)
      }
      v.push(x)
    }
    // v 的布局：0..5 为星形负荷 pa..qc，6..11 为并联导纳 ga..bc，
    // 12..17 为三角支路 dab_p..dca_q；旧表头没有后面两组，`row_number`
    // 已按 0 补齐。
    let load = @json.Json::object(
      jmap([
        ("a", power_json(v[0], v[3])),
        ("b", power_json(v[1], v[4])),
        ("c", power_json(v[2], v[5])),
      ]),
    )
    let obj : Map[String, @json.Json] = Map([])
    obj["id"] = @json.Json::number(id.to_double())
    obj["load"] = load
    obj["shunt"] = @json.Json::object(
      jmap([
        ("a", admittance_json(v[6], v[9])),
        ("b", admittance_json(v[7], v[10])),
        ("c", admittance_json(v[8], v[11])),
      ]),
    )
    obj["load_delta"] = @json.Json::object(
      jmap([
        ("a", power_json(v[12], v[13])),
        ("b", power_json(v[14], v[15])),
        ("c", power_json(v[16], v[17])),
      ]),
    )
    out.push(@json.Json::object(obj))
  }
  Ok(out)
}

///|
fn parse_edge_rows(
  rows : Array[Array[String]],
) -> Result[Array[@json.Json], String] {
  if rows.length() == 0 {
    return Err("csv: missing [edges] section")
  }
  let header = rows[0]
  let cols = if header_matches(header, edge_header()) {
    edge_header()
  } else if header_matches(header, legacy_edge_header()) {
    legacy_edge_header()
  } else {
    return Err(
      "csv: [edges] header must be the 21-column form (" +
      edge_header().join(",") +
      ") or the legacy 19-column form (" +
      legacy_edge_header().join(",") +
      ")",
    )
  }
  let out : Array[@json.Json] = []
  for r in 1..<rows.length() {
    let cells = rows[r]
    let label = "edges[" + r.to_string() + "]"
    match check_row_width(cells, cols.length(), "edges", r) {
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
    // 逐相变比（分相独立调压）：两列都存在且非空才启用；旧 19 列头没有这两列。
    let ratio_b = if 19 < cells.length() {
      match cell_optional_number(cells, 19, label + ".tx_ratio_b") {
        Ok(x) => x
        Err(e) => return Err(e)
      }
    } else {
      None
    }
    let ratio_c = if 20 < cells.length() {
      match cell_optional_number(cells, 20, label + ".tx_ratio_c") {
        Ok(x) => x
        Err(e) => return Err(e)
      }
    } else {
      None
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
        // 逐相变比写成 3 元数组；只有 b/c 也给了才写，否则保持标量口径。
        match (ratio_b, ratio_c) {
          (Some(rb), Some(rc)) =>
            tx_obj["ratio_phase"] = @json.Json::array([
              @json.Json::number(ratio),
              @json.Json::number(rb),
              @json.Json::number(rc),
            ])
          _ => ()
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

///|
/// 逐相并联导纳：键用 g/b（S = G + jB），与负荷的 p/q 区分开。
fn admittance_json(g : Double, b : Double) -> @json.Json {
  @json.Json::object(
    jmap([("g", @json.Json::number(g)), ("b", @json.Json::number(b))]),
  )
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

// ---------- 导出 ----------

///|
fn bool_cell(b : Bool) -> String {
  if b {
    "true"
  } else {
    "false"
  }
}

///|
/// 导出网络为分节式 CSV，与 `dist_net_from_csv` 互逆。
///
/// 节点节写满 19 列：星形负荷 p/q、三相对地并联导纳 g/b、三角支路 p/q。
/// 数值一律用 `Double::to_string()` 的最短往返表示，回读逐字段相等，不引入容差。
///
/// 两处口径写在明处，不做隐藏折算：
/// - 变压器支路的 14 个阻抗列写的是 `tx.z`（求解器实际使用的漏阻抗），因为 CSV
///   格式里只有一组阻抗列；`tx` 支路的 `DistEdge.z` 本身是全零占位，不携带信息。
/// - 根电压在 CSV 里只有 a 相模长与角度，回读按平衡三相重建。这是 CSV 输入格式
///   自有的语义（`[meta]` 三个字段），不是本轮新增的损失；不平衡根电压请走 JSON。
pub fn dist_net_to_csv(net : DistNet) -> String {
  let mut out = ""
  out = out + "[meta]\n"
  out = out + meta_header().join(",") + "\n"
  let va = net.v_root().a()
  out = out +
    net.root_id().to_string() +
    "," +
    @model.cx_abs(va).to_string() +
    "," +
    @model.cx_arg(va).to_string() +
    "\n"

  out = out + "[nodes]\n"
  out = out + node_header().join(",") + "\n"
  for i in 0..<net.node_count() {
    let node = net.node_at(i)
    let s = node.s()
    let y = node.shunt_admittance()
    let d = node.delta_branch_power()
    let cells : Array[String] = [
      node.id().to_string(),
      s.a().re().to_string(),
      s.b().re().to_string(),
      s.c().re().to_string(),
      s.a().im().to_string(),
      s.b().im().to_string(),
      s.c().im().to_string(),
      y.a().re().to_string(),
      y.b().re().to_string(),
      y.c().re().to_string(),
      y.a().im().to_string(),
      y.b().im().to_string(),
      y.c().im().to_string(),
      d.a().re().to_string(),
      d.a().im().to_string(),
      d.b().re().to_string(),
      d.b().im().to_string(),
      d.c().re().to_string(),
      d.c().im().to_string(),
    ]
    out = out + cells.join(",") + "\n"
  }

  out = out + "[edges]\n"
  out = out + edge_header().join(",") + "\n"
  for k in 0..<net.edge_count() {
    let edge = net.edge_at(k)
    let tx = edge.tx()
    let z = if tx.enabled() { tx.z() } else { edge.z() }
    let cells : Array[String] = [
      edge.from_id().to_string(),
      edge.to_id().to_string(),
      z.aa.re().to_string(),
      z.aa.im().to_string(),
      z.bb.re().to_string(),
      z.bb.im().to_string(),
      z.cc.re().to_string(),
      z.cc.im().to_string(),
      z.ab.re().to_string(),
      z.ab.im().to_string(),
      z.ac.re().to_string(),
      z.ac.im().to_string(),
      z.bc.re().to_string(),
      z.bc.im().to_string(),
      if tx.enabled() {
        // 逐相变比时，单个 tx_ratio 列写 a 相值（CSV 只有一列），b/c 另占两列；
        // 读回后三相实际生效值由 ratio_phase 决定，标量列只作回退值。
        tx.ratio_of(0).to_string()
      } else {
        ""
      },
      if tx.enabled() {
        tx.phase_shift_deg().to_string()
      } else {
        ""
      },
      bool_cell(edge.sw().a()),
      bool_cell(edge.sw().b()),
      bool_cell(edge.sw().c()),
      // 逐相变比：只有设了逐相值才写 b/c 两列，否则留空走标量口径。
      match tx.phase_ratio() {
        None => ""
        Some(r) => r.b().re().to_string()
      },
      match tx.phase_ratio() {
        None => ""
        Some(r) => r.c().re().to_string()
      },
    ]
    out = out + cells.join(",") + "\n"
  }
  out
}
