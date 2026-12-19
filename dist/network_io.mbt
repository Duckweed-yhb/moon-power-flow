// dist/network_io.mbt — 网络模型与潮流结果的 JSON 序列化 / 严格校验读入。
//
// 单位口径：本模块只认标幺值（p.u.）。负荷功率 S = P + jQ，取用为正；电压为
// 相对地相电压相量，角度用弧度。读入失败一律返回 Result::Err 并带定位说明，
// 不 abort；JSON 解析通过后再走 build_topology 做辐射状与连通性校验。
//
// 输入格式支持 JSON 与 CSV（见 network_csv.mbt）；CSV 读入先拼成与 JSON 相同
// 的文档形状，再走本模块的 net_from_json_doc，两套输入共用同一套语义校验与失败
// 路径。未经校验的拓扑直接交给 solver/flow.mbt、ybus/ybus.mbt 会以数组越界
// abort，那是调用方违约的前置条件，不是本模块的失败路径；本模块提供的
// solve_validated 是经过校验的单一入口。

///|
/// 导出网络模型为确定性 JSON：节点、支路按表内顺序，对象键序固定，便于重放比对。
pub fn dist_net_to_json(net : DistNet) -> String {
  let nodes : Array[@json.Json] = []
  for i in 0..<net.node_count() {
    let node = net.node_at(i)
    let obj : Map[String, @json.Json] = Map([])
    obj["id"] = @json.Json::number(node.id().to_double())
    obj["load"] = phasor_power_to_json(node.s())
    // 并联导纳与三角支路负荷：非零才写键，保持无这两类元件的旧档输出不变。
    if phasor_is_nonzero(node.shunt_admittance()) {
      obj["shunt"] = phasor_admittance_to_json(node.shunt_admittance())
    }
    if !node.shunt_admittance_matrix().is_zero() {
      obj["shunt_matrix"] = y3_admittance_to_json(
        node.shunt_admittance_matrix(),
      )
    }
    if phasor_is_nonzero(node.delta_branch_power()) {
      obj["load_delta"] = phasor_power_to_json(node.delta_branch_power())
    }
    nodes.push(@json.Json::object(obj))
  }

  let edges : Array[@json.Json] = []
  for k in 0..<net.edge_count() {
    let edge = net.edge_at(k)
    let obj : Map[String, @json.Json] = Map([])
    obj["from"] = @json.Json::number(edge.from_id().to_double())
    obj["to"] = @json.Json::number(edge.to_id().to_double())
    obj["z"] = z3_to_json(edge.z())
    if edge.tx().enabled() {
      let tx = edge.tx()
      let tx_obj : Map[String, @json.Json] = Map([])
      tx_obj["ratio"] = @json.Json::number(tx.ratio())
      tx_obj["shift_deg"] = @json.Json::number(tx.phase_shift_deg())
      tx_obj["z"] = z3_to_json(tx.z())
      // 逐相变比（分相独立调压）：只在三不相同（或显式设定）时写，旧档不增噪。
      match tx.phase_ratio() {
        None => ()
        Some(r) =>
          tx_obj["ratio_phase"] = @json.Json::array([
            @json.Json::number(r.a().re()),
            @json.Json::number(r.b().re()),
            @json.Json::number(r.c().re()),
          ])
      }
      // Δ-Δ / 零序阻断：仅开启时写键，旧档输出不变。
      if tx.zero_sequence_blocked() {
        tx_obj["zero_seq_blocked"] = @json.Json::boolean(true)
      }
      obj["tx"] = @json.Json::object(tx_obj)
    } else {
      obj["tx"] = @json.Json::null()
    }
    obj["switch"] = switch_to_json(edge.sw())
    edges.push(@json.Json::object(obj))
  }

  let root : Map[String, @json.Json] = Map([])
  root["schema"] = @json.Json::string("moon-power-flow/dist-net/1")
  let units : Map[String, @json.Json] = Map([])
  units["power"] = @json.Json::string("pu")
  units["voltage"] = @json.Json::string("pu")
  root["units"] = @json.Json::object(units)
  root["root_id"] = @json.Json::number(net.root_id().to_double())
  root["v_root"] = phasor_voltage_to_json(net.v_root())
  root["nodes"] = @json.Json::array(nodes)
  root["edges"] = @json.Json::array(edges)
  @json.Json::object(root).stringify()
}

///|
/// 从 JSON 严格校验并构造网络；非法输入返回 Err 并带定位说明。
pub fn dist_net_from_json(input : String) -> Result[DistNet, String] {
  let doc = @json.parse(input) catch {
    err => return Err("json parse: " + err.to_string())
  }
  net_from_json_doc(doc)
}

///|
/// 从已解析的 JSON 文档严格校验并构造网络；CSV 读入先拼成同一文档形状，
/// 再走这里，保证两套输入共用同一套语义校验与失败路径。
fn net_from_json_doc(doc : @json.Json) -> Result[DistNet, String] {
  let root = match doc {
    @json.Json::Object(o) => o
    _ => return Err("document must be an object")
  }

  let root_id = match require_id(root, "root_id", "root_id") {
    Ok(id) => id
    Err(e) => return Err(e)
  }

  match check_units(root.get("units")) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }

  let v_root = match parse_voltage_phasor(root.get("v_root"), "v_root") {
    Ok(v) => v
    Err(e) => return Err(e)
  }

  let nodes = match parse_nodes(root.get("nodes")) {
    Ok(n) => n
    Err(e) => return Err(e)
  }

  let id_set : Map[Int32, Unit] = Map([])
  for node in nodes {
    if id_set.contains(node.id()) {
      return Err("duplicate node id " + node.id().to_string())
    }
    id_set[node.id()] = ()
  }

  let edges = match parse_edges(root.get("edges"), id_set) {
    Ok(e) => e
    Err(e) => return Err(e)
  }

  let net = DistNet::make(nodes, edges, root_id, v_root)
  match build_topology(net) {
    Ok(_) => Ok(net)
    Err(e) => Err(e.describe())
  }
}

///|
/// 把一次潮流求解结果导出为 JSON：逐相电压 / 电流模角、迭代数、最大偏差与功率平衡残差。
///
/// 指标口径（p.u.）：`demand_active` 为母线负荷总有功；`loss_active` 为支路有功损耗；
/// `root_injection_active` 为根节点注入有功；`balance_residual_active` 为
/// 根注入 − 负荷 − 损耗，正常收敛工况下应接近 0。
pub fn power_flow_result_to_json(net : DistNet, solved : SweepOk) -> String {
  let voltages = solved.voltages()
  let currents = solved.branch_currents()

  let nodes : Array[@json.Json] = []
  for i in 0..<net.node_count() {
    let obj : Map[String, @json.Json] = Map([])
    obj["id"] = @json.Json::number(net.node_at(i).id().to_double())
    obj["voltage"] = phasor_voltage_to_json(voltages[i])
    nodes.push(@json.Json::object(obj))
  }

  let branches : Array[@json.Json] = []
  for k in 0..<net.edge_count() {
    let edge = net.edge_at(k)
    let obj : Map[String, @json.Json] = Map([])
    obj["from"] = @json.Json::number(edge.from_id().to_double())
    obj["to"] = @json.Json::number(edge.to_id().to_double())
    obj["current"] = phasor_voltage_to_json(currents[k])
    branches.push(@json.Json::object(obj))
  }

  let demand = load_demand_active(net)
  let loss = total_loss_active(net, solved)
  let injection = root_injection_active(net, solved)
  let metrics : Map[String, @json.Json] = Map([])
  metrics["demand_active_pu"] = @json.Json::number(demand)
  metrics["loss_active_pu"] = @json.Json::number(loss)
  metrics["root_injection_active_pu"] = @json.Json::number(injection)
  metrics["balance_residual_active_pu"] = @json.Json::number(
    injection - demand - loss,
  )

  let out : Map[String, @json.Json] = Map([])
  out["schema"] = @json.Json::string("moon-power-flow/result/1")
  out["iterations"] = @json.Json::number(solved.iter().to_double())
  out["max_dv_pu"] = @json.Json::number(solved.max_dv())
  out["metrics"] = @json.Json::object(metrics)
  out["nodes"] = @json.Json::array(nodes)
  out["branches"] = @json.Json::array(branches)
  @json.Json::object(out).stringify()
}

///|
/// 经校验的求解入口：先 build_topology 再 sweep；拓扑错误包成 SweepErr::Topology。
///
/// 与直接调用 sweep 的区别：这里不会把未校验 / 异网拓扑交给求解内核，避免
/// flow.mbt、ybus.mbt 上的数组越界 abort。
pub fn solve_validated(
  net : DistNet,
  tol : Double,
  max_iter : Int32,
) -> Result[SweepOk, SweepErr] {
  match build_topology(net) {
    Ok(topo) => sweep(net, topo, tol, max_iter)
    Err(e) => Err(Topology(e))
  }
}

// ---------- 导出辅助 ----------

///|
/// 三相量是否含非零分量：用于决定是否写出可选键，避免给无该元件的母线加噪声。
fn phasor_is_nonzero(v : Phasor) -> Bool {
  let nz = fn(z : @model.Cx) -> Bool { z.re() != 0.0 || z.im() != 0.0 }
  nz(v.a()) || nz(v.b()) || nz(v.c())
}

///|
/// 3x3 并联导纳矩阵导出：六个对称元素各用 g/b（S = G + jB）表示。
fn y3_admittance_to_json(y : Y3) -> @json.Json {
  let o : Map[String, @json.Json] = Map([])
  o["aa"] = complex_admittance_to_json(y.aa())
  o["bb"] = complex_admittance_to_json(y.bb())
  o["cc"] = complex_admittance_to_json(y.cc())
  o["ab"] = complex_admittance_to_json(y.ab())
  o["ac"] = complex_admittance_to_json(y.ac())
  o["bc"] = complex_admittance_to_json(y.bc())
  @json.Json::object(o)
}

///|
/// 并联导纳相量导出：键用 g/b（S = G + jB），与负荷的 p/q 区分开。
fn phasor_admittance_to_json(y : Phasor) -> @json.Json {
  let o : Map[String, @json.Json] = Map([])
  o["a"] = complex_admittance_to_json(y.a())
  o["b"] = complex_admittance_to_json(y.b())
  o["c"] = complex_admittance_to_json(y.c())
  @json.Json::object(o)
}

///|
fn complex_admittance_to_json(z : @model.Cx) -> @json.Json {
  let o : Map[String, @json.Json] = Map([])
  o["g"] = @json.Json::number(z.re())
  o["b"] = @json.Json::number(z.im())
  @json.Json::object(o)
}

///|
fn phasor_power_to_json(s : Phasor) -> @json.Json {
  let o : Map[String, @json.Json] = Map([])
  o["a"] = complex_power_to_json(s.a())
  o["b"] = complex_power_to_json(s.b())
  o["c"] = complex_power_to_json(s.c())
  @json.Json::object(o)
}

///|
fn complex_power_to_json(z : @model.Cx) -> @json.Json {
  let o : Map[String, @json.Json] = Map([])
  o["p"] = @json.Json::number(z.re())
  o["q"] = @json.Json::number(z.im())
  @json.Json::object(o)
}

///|
fn phasor_voltage_to_json(v : Phasor) -> @json.Json {
  let o : Map[String, @json.Json] = Map([])
  o["a"] = mag_angle_to_json(v.a())
  o["b"] = mag_angle_to_json(v.b())
  o["c"] = mag_angle_to_json(v.c())
  @json.Json::object(o)
}

///|
fn mag_angle_to_json(z : @model.Cx) -> @json.Json {
  let o : Map[String, @json.Json] = Map([])
  o["mag"] = @json.Json::number(@model.cx_abs(z))
  o["angle"] = @json.Json::number(@model.cx_arg(z))
  @json.Json::object(o)
}

///|
fn z3_to_json(z : Z3) -> @json.Json {
  let o : Map[String, @json.Json] = Map([])
  o["aa"] = complex_impedance_to_json(z.aa)
  o["bb"] = complex_impedance_to_json(z.bb)
  o["cc"] = complex_impedance_to_json(z.cc)
  o["ab"] = complex_impedance_to_json(z.ab)
  o["ac"] = complex_impedance_to_json(z.ac)
  o["bc"] = complex_impedance_to_json(z.bc)
  @json.Json::object(o)
}

///|
fn complex_impedance_to_json(z : @model.Cx) -> @json.Json {
  let o : Map[String, @json.Json] = Map([])
  o["r"] = @json.Json::number(z.re())
  o["x"] = @json.Json::number(z.im())
  @json.Json::object(o)
}

///|
fn switch_to_json(sw : Switch) -> @json.Json {
  let o : Map[String, @json.Json] = Map([])
  o["a"] = @json.Json::boolean(sw.a())
  o["b"] = @json.Json::boolean(sw.b())
  o["c"] = @json.Json::boolean(sw.c())
  @json.Json::object(o)
}

// ---------- 解析辅助 ----------

///|
fn check_units(units : @json.Json?) -> Result[Unit, String] {
  match units {
    None => Ok(())
    Some(v) =>
      match v {
        @json.Json::Object(o) => {
          match o.get("power") {
            Some(p) =>
              match p {
                @json.Json::String("pu") => ()
                _ =>
                  return Err(
                    "units.power must be \"pu\" (other units are not converted here)",
                  )
              }
            None => ()
          }
          match o.get("voltage") {
            Some(v) =>
              match v {
                @json.Json::String("pu") => ()
                _ =>
                  return Err(
                    "units.voltage must be \"pu\" (other units are not converted here)",
                  )
              }
            None => ()
          }
          Ok(())
        }
        _ => Err("units must be an object")
      }
  }
}

///|
fn require_object(
  j : @json.Json?,
  label : String,
) -> Result[Map[String, @json.Json], String] {
  match j {
    None => Err("missing " + label)
    Some(v) =>
      match v {
        @json.Json::Object(o) => Ok(o)
        _ => Err(label + " must be an object")
      }
  }
}

///|
fn require_number(
  o : Map[String, @json.Json],
  key : String,
  label : String,
) -> Result[Double, String] {
  match o.get(key) {
    Some(v) =>
      match v {
        @json.Json::Number(x, ..) => {
          if x.is_nan() || x.is_inf() {
            return Err(label + "." + key + " must be a finite number")
          }
          Ok(x)
        }
        _ => Err(label + "." + key + " must be a number")
      }
    None => Err("missing " + label + "." + key)
  }
}

///|
fn require_id(
  o : Map[String, @json.Json],
  key : String,
  label : String,
) -> Result[Int32, String] {
  match require_number(o, key, label) {
    Ok(x) => {
      if x != x.trunc() {
        return Err(label + "." + key + " must be an integer node id")
      }
      Ok(x.to_int())
    }
    Err(e) => Err(e)
  }
}

///|
fn require_bool(
  o : Map[String, @json.Json],
  key : String,
  label : String,
) -> Result[Bool, String] {
  match o.get(key) {
    Some(v) =>
      match v {
        @json.Json::True => Ok(true)
        @json.Json::False => Ok(false)
        _ => Err(label + "." + key + " must be a boolean")
      }
    None => Err("missing " + label + "." + key)
  }
}

///|
fn parse_nodes(j : @json.Json?) -> Result[Array[DistNode], String] {
  let arr = match j {
    Some(v) =>
      match v {
        @json.Json::Array(a) => a
        _ => return Err("nodes must be an array")
      }
    None => return Err("missing nodes")
  }
  let nodes : Array[DistNode] = []
  for i in 0..<arr.length() {
    let label = "nodes[" + i.to_string() + "]"
    let o = match require_object(Some(arr[i]), label) {
      Ok(o) => o
      Err(e) => return Err(e)
    }
    let id = match require_id(o, "id", label) {
      Ok(id) => id
      Err(e) => return Err(e)
    }
    let load = match parse_power_phasor(o.get("load"), label + ".load") {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    // 可选键：缺省即全零，旧档（只有 id/load）继续按原语义读入。
    let shunt = match o.get("shunt") {
      None => Phasor::zero()
      Some(_) =>
        match parse_admittance_phasor(o.get("shunt"), label + ".shunt") {
          Ok(y) => y
          Err(e) => return Err(e)
        }
    }
    let delta = match o.get("load_delta") {
      None => Phasor::zero()
      Some(_) =>
        match parse_power_phasor(o.get("load_delta"), label + ".load_delta") {
          Ok(s) => s
          Err(e) => return Err(e)
        }
    }
    let matrix = match o.get("shunt_matrix") {
      None => y3_zero()
      Some(_) =>
        match
          parse_y3_admittance(o.get("shunt_matrix"), label + ".shunt_matrix") {
          Ok(y) => y
          Err(e) => return Err(e)
        }
    }
    let node = DistNode::make_with_shunt_delta(id, load, shunt, delta)
    nodes.push(node.with_shunt_matrix(shunt, matrix))
  }
  Ok(nodes)
}

///|
fn parse_power_phasor(
  j : @json.Json?,
  label : String,
) -> Result[Phasor, String] {
  let o = match require_object(j, label) {
    Ok(o) => o
    Err(e) => return Err(e)
  }
  let known = (if o.contains("a") { 1 } else { 0 }) +
    (if o.contains("b") { 1 } else { 0 }) +
    (if o.contains("c") { 1 } else { 0 })
  if o.length() != known {
    return Err(label + ": unknown phase key (expected a/b/c)")
  }
  let a = match parse_complex_power(o.get("a"), label + ".a") {
    Ok(z) => z
    Err(e) => return Err(e)
  }
  let b = match parse_complex_power(o.get("b"), label + ".b") {
    Ok(z) => z
    Err(e) => return Err(e)
  }
  let c = match parse_complex_power(o.get("c"), label + ".c") {
    Ok(z) => z
    Err(e) => return Err(e)
  }
  Ok(Phasor::{ a, b, c, })
}

///|
fn parse_complex_power(
  j : @json.Json?,
  label : String,
) -> Result[@model.Cx, String] {
  match j {
    None => Ok(@model.cx(0.0, 0.0))
    Some(v) => {
      let o = match v {
        @json.Json::Object(o) => o
        _ => return Err(label + " must be an object with p and q")
      }
      let p = match require_number(o, "p", label) {
        Ok(x) => x
        Err(e) => return Err(e)
      }
      let q = match require_number(o, "q", label) {
        Ok(x) => x
        Err(e) => return Err(e)
      }
      Ok(@model.cx(p, q))
    }
  }
}

///|
/// 并联导纳相量解析：每相是 {g, b}，缺相按 0；出现 a/b/c 以外的键直接报错。
fn parse_admittance_phasor(
  j : @json.Json?,
  label : String,
) -> Result[Phasor, String] {
  let o = match require_object(j, label) {
    Ok(o) => o
    Err(e) => return Err(e)
  }
  let known = (if o.contains("a") { 1 } else { 0 }) +
    (if o.contains("b") { 1 } else { 0 }) +
    (if o.contains("c") { 1 } else { 0 })
  if o.length() != known {
    return Err(label + ": unknown phase key (expected a/b/c)")
  }
  let a = match parse_complex_admittance(o.get("a"), label + ".a") {
    Ok(z) => z
    Err(e) => return Err(e)
  }
  let b = match parse_complex_admittance(o.get("b"), label + ".b") {
    Ok(z) => z
    Err(e) => return Err(e)
  }
  let c = match parse_complex_admittance(o.get("c"), label + ".c") {
    Ok(z) => z
    Err(e) => return Err(e)
  }
  Ok(Phasor::{ a, b, c, })
}

///|
fn parse_complex_admittance(
  j : @json.Json?,
  label : String,
) -> Result[@model.Cx, String] {
  match j {
    None => Ok(@model.cx(0.0, 0.0))
    Some(v) => {
      let o = match v {
        @json.Json::Object(o) => o
        _ => return Err(label + " must be an object with g and b")
      }
      let g = match require_number(o, "g", label) {
        Ok(x) => x
        Err(e) => return Err(e)
      }
      let b = match require_number(o, "b", label) {
        Ok(x) => x
        Err(e) => return Err(e)
      }
      Ok(@model.cx(g, b))
    }
  }
}

///|
/// 3x3 并联导纳矩阵解析：六个对称元素各为 {g, b}，缺元素按 0；
/// 出现 aa/bb/cc/ab/ac/bc 以外的键直接报错。
fn parse_y3_admittance(j : @json.Json?, label : String) -> Result[Y3, String] {
  let o = match require_object(j, label) {
    Ok(o) => o
    Err(e) => return Err(e)
  }
  for k in o.keys() {
    if !(k == "aa" ||
      k == "bb" ||
      k == "cc" ||
      k == "ab" ||
      k == "ac" ||
      k == "bc") {
      return Err(label + ": unknown matrix key (expected aa/bb/cc/ab/ac/bc)")
    }
  }
  let aa = match parse_complex_admittance(o.get("aa"), label + ".aa") {
    Ok(z) => z
    Err(e) => return Err(e)
  }
  let bb = match parse_complex_admittance(o.get("bb"), label + ".bb") {
    Ok(z) => z
    Err(e) => return Err(e)
  }
  let cc = match parse_complex_admittance(o.get("cc"), label + ".cc") {
    Ok(z) => z
    Err(e) => return Err(e)
  }
  let ab = match parse_complex_admittance(o.get("ab"), label + ".ab") {
    Ok(z) => z
    Err(e) => return Err(e)
  }
  let ac = match parse_complex_admittance(o.get("ac"), label + ".ac") {
    Ok(z) => z
    Err(e) => return Err(e)
  }
  let bc = match parse_complex_admittance(o.get("bc"), label + ".bc") {
    Ok(z) => z
    Err(e) => return Err(e)
  }
  Ok(y3_symmetric(aa, bb, cc, ab, ac, bc))
}

///|
fn parse_voltage_phasor(
  j : @json.Json?,
  label : String,
) -> Result[Phasor, String] {
  match j {
    None => Ok(Phasor::balanced(1.0, 0.0))
    Some(v) => {
      let o = match v {
        @json.Json::Object(o) => o
        _ => return Err(label + " must be an object")
      }
      let known = (if o.contains("a") { 1 } else { 0 }) +
        (if o.contains("b") { 1 } else { 0 }) +
        (if o.contains("c") { 1 } else { 0 })
      if o.length() != known {
        return Err(label + ": unknown phase key (expected a/b/c)")
      }
      let a = match parse_mag_angle(o.get("a"), label + ".a") {
        Ok(z) => z
        Err(e) => return Err(e)
      }
      let b = match parse_mag_angle(o.get("b"), label + ".b") {
        Ok(z) => z
        Err(e) => return Err(e)
      }
      let c = match parse_mag_angle(o.get("c"), label + ".c") {
        Ok(z) => z
        Err(e) => return Err(e)
      }
      Ok(Phasor::{ a, b, c, })
    }
  }
}

///|
fn parse_mag_angle(
  j : @json.Json?,
  label : String,
) -> Result[@model.Cx, String] {
  match j {
    None => Ok(@model.cx(0.0, 0.0))
    Some(v) => {
      let o = match v {
        @json.Json::Object(o) => o
        _ => return Err(label + " must be an object with mag and angle")
      }
      let mag = match require_number(o, "mag", label) {
        Ok(x) => x
        Err(e) => return Err(e)
      }
      let angle = match require_number(o, "angle", label) {
        Ok(x) => x
        Err(e) => return Err(e)
      }
      Ok(@model.cx_polar(mag, angle))
    }
  }
}

///|
fn parse_edges(
  j : @json.Json?,
  id_set : Map[Int32, Unit],
) -> Result[Array[DistEdge], String] {
  let arr = match j {
    Some(v) =>
      match v {
        @json.Json::Array(a) => a
        _ => return Err("edges must be an array")
      }
    None => return Err("missing edges")
  }
  let edges : Array[DistEdge] = []
  for k in 0..<arr.length() {
    let label = "edges[" + k.to_string() + "]"
    let o = match require_object(Some(arr[k]), label) {
      Ok(o) => o
      Err(e) => return Err(e)
    }
    let from = match require_id(o, "from", label) {
      Ok(id) => id
      Err(e) => return Err(e)
    }
    let to = match require_id(o, "to", label) {
      Ok(id) => id
      Err(e) => return Err(e)
    }
    if !id_set.contains(from) {
      return Err(label + ": unknown from node " + from.to_string())
    }
    if !id_set.contains(to) {
      return Err(label + ": unknown to node " + to.to_string())
    }

    let edge = match o.get("tx") {
      Some(@json.Json::Null) | None => {
        let z = match parse_z3(o.get("z"), label + ".z") {
          Ok(z) => z
          Err(e) => return Err(e)
        }
        DistEdge::make(from, to, z)
      }
      Some(_) => {
        let tx = match parse_tx(o.get("tx"), label + ".tx") {
          Ok(tx) => tx
          Err(e) => return Err(e)
        }
        DistEdge::make_tx(from, to, tx)
      }
    }

    let sw = match parse_switch(o.get("switch"), label + ".switch") {
      Ok(sw) => sw
      Err(e) => return Err(e)
    }
    edges.push(edge.with_switch(sw))
  }
  Ok(edges)
}

///|
fn parse_z3(j : @json.Json?, label : String) -> Result[Z3, String] {
  let o = match require_object(j, label) {
    Ok(o) => o
    Err(e) => return Err(e)
  }
  let aa = match parse_complex_impedance(o.get("aa"), label + ".aa") {
    Ok(z) => z
    Err(e) => return Err(e)
  }
  let bb = match parse_complex_impedance(o.get("bb"), label + ".bb") {
    Ok(z) => z
    Err(e) => return Err(e)
  }
  let cc = match parse_complex_impedance(o.get("cc"), label + ".cc") {
    Ok(z) => z
    Err(e) => return Err(e)
  }
  let ab = match parse_complex_impedance(o.get("ab"), label + ".ab") {
    Ok(z) => z
    Err(e) => return Err(e)
  }
  let ac = match parse_complex_impedance(o.get("ac"), label + ".ac") {
    Ok(z) => z
    Err(e) => return Err(e)
  }
  let bc = match parse_complex_impedance(o.get("bc"), label + ".bc") {
    Ok(z) => z
    Err(e) => return Err(e)
  }
  if aa.re() < 0.0 || bb.re() < 0.0 || cc.re() < 0.0 {
    return Err(label + ": negative series resistance on a self phase")
  }
  let all_zero = aa.re() == 0.0 &&
    aa.im() == 0.0 &&
    bb.re() == 0.0 &&
    bb.im() == 0.0 &&
    cc.re() == 0.0 &&
    cc.im() == 0.0
  if all_zero {
    return Err(label + ": self impedance must not be all zero")
  }
  Ok(z3_symmetric(aa, bb, cc, ab, ac, bc))
}

///|
fn parse_complex_impedance(
  j : @json.Json?,
  label : String,
) -> Result[@model.Cx, String] {
  match j {
    None => Ok(@model.cx(0.0, 0.0))
    Some(v) => {
      let o = match v {
        @json.Json::Object(o) => o
        _ => return Err(label + " must be an object with r and x")
      }
      let r = match require_number(o, "r", label) {
        Ok(x) => x
        Err(e) => return Err(e)
      }
      let x = match require_number(o, "x", label) {
        Ok(x) => x
        Err(e) => return Err(e)
      }
      Ok(@model.cx(r, x))
    }
  }
}

///|
fn parse_tx(j : @json.Json?, label : String) -> Result[TxSpec, String] {
  let o = match require_object(j, label) {
    Ok(o) => o
    Err(e) => return Err(e)
  }
  let ratio = match require_number(o, "ratio", label) {
    Ok(x) => x
    Err(e) => return Err(e)
  }
  let z = match parse_z3(o.get("z"), label + ".z") {
    Ok(z) => z
    Err(e) => return Err(e)
  }
  let tx = match TxSpec::new(ratio, z) {
    Ok(tx) => tx
    Err(e) => return Err(label + ": " + e)
  }
  match o.get("shift_deg") {
    Some(v) =>
      match v {
        @json.Json::Number(deg, ..) => {
          if deg.is_nan() || deg.is_inf() {
            return Err(label + ".shift_deg must be a finite number")
          }
          apply_tx_flags(tx.with_phase_shift(deg), o, label)
        }
        _ => Err(label + ".shift_deg must be a number")
      }
    None => apply_tx_flags(tx, o, label)
  }
}

///|
/// 读逐相变比与 Δ-Δ 零序阻断可选键。
fn apply_tx_flags(
  tx : TxSpec,
  o : Map[String, @json.Json],
  label : String,
) -> Result[TxSpec, String] {
  let tx1 = match apply_phase_ratio(tx, o, label) {
    Ok(t) => t
    Err(e) => return Err(e)
  }
  match o.get("zero_seq_blocked") {
    None => Ok(tx1)
    Some(@json.Json::True) => Ok(tx1.with_zero_sequence_blocked(true))
    Some(@json.Json::False) => Ok(tx1.with_zero_sequence_blocked(false))
    _ => Err(label + ".zero_seq_blocked must be a boolean")
  }
}

///|
/// 读可选的逐相变比 `ratio_phase: [a, b, c]`。缺键保留标量口径。
fn apply_phase_ratio(
  tx : TxSpec,
  o : Map[String, @json.Json],
  label : String,
) -> Result[TxSpec, String] {
  match o.get("ratio_phase") {
    None => Ok(tx)
    Some(v) =>
      match v {
        @json.Json::Array(a) => {
          if a.length() != 3 {
            return Err(label + ".ratio_phase must have exactly 3 entries")
          }
          let vals : Array[Double] = []
          for i in 0..<3 {
            match a[i] {
              @json.Json::Number(x, ..) => {
                if x.is_nan() || x.is_inf() || x <= 0.0 {
                  return Err(
                    label + ".ratio_phase must be positive finite numbers",
                  )
                }
                vals.push(x)
              }
              _ => return Err(label + ".ratio_phase entries must be numbers")
            }
          }
          Ok(
            tx.with_phase_ratios(
              phasor(
                @model.cx(vals[0], 0.0),
                @model.cx(vals[1], 0.0),
                @model.cx(vals[2], 0.0),
              ),
            ),
          )
        }
        _ => Err(label + ".ratio_phase must be an array")
      }
  }
}

///|
fn parse_switch(j : @json.Json?, label : String) -> Result[Switch, String] {
  match j {
    None => Ok(Switch::closed())
    Some(v) => {
      let o = match v {
        @json.Json::Object(o) => o
        _ => return Err(label + " must be an object")
      }
      let a = match require_bool(o, "a", label) {
        Ok(b) => b
        Err(e) => return Err(e)
      }
      let b = match require_bool(o, "b", label) {
        Ok(b) => b
        Err(e) => return Err(e)
      }
      let c = match require_bool(o, "c", label) {
        Ok(b) => b
        Err(e) => return Err(e)
      }
      Ok(Switch::{ a, b, c, })
    }
  }
}
