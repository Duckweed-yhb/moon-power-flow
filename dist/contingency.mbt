///|
/// N-1 场景归类。先区分「求解失败」与「求解成功」，成功场景再按供电状态细分；
/// 分类只描述场景结果，用于报表分组，严重度排序见 `PhaseContingency::severity`。
pub enum ContingencyStatus {
  /// 场景被配置或拓扑校验拒绝（非法参数、拓扑不匹配等），没有可比较的计算结果。
  Rejected
  /// 求解器执行了迭代，但未在给定次数内收敛，或过程中出现非有限值。
  NonConverged
  /// 求解成功：无电压越限，也没有基准工况本带电的相失电。
  Nominal
  /// 求解成功，但存在电压越限。
  VoltageViolation
  /// 求解成功，但出现基准工况本带电的相在该场景下失电（含整节点断电）。
  DeEnergized
}

///|
pub fn ContingencyStatus::describe(self : ContingencyStatus) -> String {
  match self {
    Rejected => "rejected"
    NonConverged => "non_converged"
    Nominal => "nominal"
    VoltageViolation => "voltage_violation"
    DeEnergized => "de_energized"
  }
}

///|
/// One single-phase branch-outage result in an N-1 scan.
pub struct PhaseContingency {
  edge_index : Int32
  from_id : Int32
  to_id : Int32
  phase : Int32
  status : ContingencyStatus
  converged : Bool
  min_voltage : Double?
  max_voltage : Double?
  violation_count : Int32?
  affected_nodes : Int32?
  deenergized_phases : Int32?
  isolated_nodes : Int32?
  unserved_active : Double?
  total_loss_active : Double?
  iterations : Int32?
  severity : Double
  error : String?
}

///|
pub fn PhaseContingency::edge_index(self : PhaseContingency) -> Int32 {
  self.edge_index
}

///|
pub fn PhaseContingency::from_id(self : PhaseContingency) -> Int32 {
  self.from_id
}

///|
pub fn PhaseContingency::to_id(self : PhaseContingency) -> Int32 {
  self.to_id
}

///|
pub fn PhaseContingency::phase(self : PhaseContingency) -> Int32 {
  self.phase
}

///|
/// 场景归类，见 `ContingencyStatus`。
pub fn PhaseContingency::status(self : PhaseContingency) -> ContingencyStatus {
  self.status
}

///|
pub fn PhaseContingency::converged(self : PhaseContingency) -> Bool {
  self.converged
}

///|
pub fn PhaseContingency::min_voltage(self : PhaseContingency) -> Double? {
  self.min_voltage
}

///|
pub fn PhaseContingency::max_voltage(self : PhaseContingency) -> Double? {
  self.max_voltage
}

///|
pub fn PhaseContingency::violation_count(self : PhaseContingency) -> Int32? {
  self.violation_count
}

///|
/// 相对基准工况至少失去一相供电的非根节点数（含整节点断电）。
pub fn PhaseContingency::affected_nodes(self : PhaseContingency) -> Int32? {
  self.affected_nodes
}

///|
/// 基准工况本带电、该场景下失电的相数。
pub fn PhaseContingency::deenergized_phases(self : PhaseContingency) -> Int32? {
  self.deenergized_phases
}

///|
/// 三相全部失电的非根节点数（辐射网单相开相下游整段断电的情形）。
pub fn PhaseContingency::isolated_nodes(self : PhaseContingency) -> Int32? {
  self.isolated_nodes
}

///|
/// 因失电相减少供电的有功负荷（标幺），按基准负荷的有功分量统计。
pub fn PhaseContingency::unserved_active(self : PhaseContingency) -> Double? {
  self.unserved_active
}

///|
pub fn PhaseContingency::total_loss_active(self : PhaseContingency) -> Double? {
  self.total_loss_active
}

///|
pub fn PhaseContingency::iterations(self : PhaseContingency) -> Int32? {
  self.iterations
}

///|
/// 严重度排序评分（纯排序用，不是物理量）。分值越大越严重；
/// 同分按 `(edge_index, phase)` 升序回退，保证四个后端与重复运行结果一致。
pub fn PhaseContingency::severity(self : PhaseContingency) -> Double {
  self.severity
}

///|
pub fn PhaseContingency::error(self : PhaseContingency) -> String? {
  self.error
}

///|
/// Compact N-1 screening summary for dashboards and acceptance reports.
pub struct ContingencySummary {
  scenarios : Int32
  rejected : Int32
  non_converged : Int32
  nominal : Int32
  voltage_violation : Int32
  de_energized : Int32
  scenarios_with_violations : Int32
  total_violations : Int32
  affected_nodes : Int32
  deenergized_phases : Int32
  isolated_nodes : Int32
  unserved_active : Double
}

///|
pub fn ContingencySummary::scenarios(self : ContingencySummary) -> Int32 {
  self.scenarios
}

///|
/// 被配置/拓扑校验拒绝的场景数。
pub fn ContingencySummary::rejected(self : ContingencySummary) -> Int32 {
  self.rejected
}

///|
/// 求解失败（未收敛或出现非有限值）的场景数。
pub fn ContingencySummary::non_converged(self : ContingencySummary) -> Int32 {
  self.non_converged
}

///|
/// 求解成功且无越限、无失电的场景数。
pub fn ContingencySummary::nominal(self : ContingencySummary) -> Int32 {
  self.nominal
}

///|
/// 求解成功但存在电压越限的场景数。
pub fn ContingencySummary::voltage_violation(
  self : ContingencySummary,
) -> Int32 {
  self.voltage_violation
}

///|
/// 求解成功但出现失电相的场景数。
pub fn ContingencySummary::de_energized(self : ContingencySummary) -> Int32 {
  self.de_energized
}

///|
pub fn ContingencySummary::scenarios_with_violations(
  self : ContingencySummary,
) -> Int32 {
  self.scenarios_with_violations
}

///|
pub fn ContingencySummary::total_violations(self : ContingencySummary) -> Int32 {
  self.total_violations
}

///|
/// 全部场景受影响节点数之和。
pub fn ContingencySummary::affected_nodes(self : ContingencySummary) -> Int32 {
  self.affected_nodes
}

///|
/// 全部场景失电相数之和。
pub fn ContingencySummary::deenergized_phases(
  self : ContingencySummary,
) -> Int32 {
  self.deenergized_phases
}

///|
/// 全部场景整节点断电数之和。
pub fn ContingencySummary::isolated_nodes(self : ContingencySummary) -> Int32 {
  self.isolated_nodes
}

///|
/// 全部场景失供有功之和（标幺）。
pub fn ContingencySummary::unserved_active(self : ContingencySummary) -> Double {
  self.unserved_active
}

///|
pub fn summarize_phase_contingencies(
  rows : Array[PhaseContingency],
) -> ContingencySummary {
  let mut rejected = 0
  let mut non_converged = 0
  let mut nominal = 0
  let mut voltage_violation = 0
  let mut de_energized = 0
  let mut scenarios_with_violations = 0
  let mut total_violations = 0
  let mut affected_nodes = 0
  let mut deenergized_phases = 0
  let mut isolated_nodes = 0
  let mut unserved_active = 0.0
  for row in rows {
    match row.status() {
      Rejected => rejected += 1
      NonConverged => non_converged += 1
      Nominal => nominal += 1
      VoltageViolation => voltage_violation += 1
      DeEnergized => de_energized += 1
    }
    match row.violation_count() {
      Some(count) => {
        total_violations += count
        if count > 0 {
          scenarios_with_violations += 1
        }
      }
      None => ()
    }
    match row.affected_nodes() {
      Some(value) => affected_nodes += value
      None => ()
    }
    match row.deenergized_phases() {
      Some(value) => deenergized_phases += value
      None => ()
    }
    match row.isolated_nodes() {
      Some(value) => isolated_nodes += value
      None => ()
    }
    match row.unserved_active() {
      Some(value) => unserved_active += value
      None => ()
    }
  }
  {
    scenarios: rows.length(),
    rejected,
    non_converged,
    nominal,
    voltage_violation,
    de_energized,
    scenarios_with_violations,
    total_violations,
    affected_nodes,
    deenergized_phases,
    isolated_nodes,
    unserved_active,
  }
}

///|
/// Keep scenarios that either fail to converge or contain at least one voltage
/// violation. Original scan order is preserved for deterministic reports.
pub fn critical_phase_contingencies(
  rows : Array[PhaseContingency],
) -> Array[PhaseContingency] {
  let out : Array[PhaseContingency] = []
  for row in rows {
    let has_violation = match row.violation_count() {
      Some(count) => count > 0
      None => false
    }
    if !row.converged() || has_violation {
      out.push(row)
    }
  }
  out
}

///|
/// 按严重度从高到低排序；同分回退到 `(edge_index, phase)` 升序。
/// 比较器是全序，因此排序结果与后端、重复运行无关。返回新数组，不改输入。
pub fn rank_phase_contingencies(
  rows : Array[PhaseContingency],
) -> Array[PhaseContingency] {
  let out : Array[PhaseContingency] = []
  for row in rows {
    out.push(row)
  }
  out.sort_by(fn(a : PhaseContingency, b : PhaseContingency) {
    let by_score = cmp_double(b.severity(), a.severity())
    if by_score != 0 {
      return by_score
    }
    let by_edge = cmp_int(a.edge_index(), b.edge_index())
    if by_edge != 0 {
      return by_edge
    }
    cmp_int(a.phase(), b.phase())
  })
  out
}

///|
/// Scan every branch and phase with that phase opened while the other phases
/// remain in their original switch state. Each scenario is independent and
/// starts from the same base network.
pub fn scan_single_phase_outages(
  net : DistNet,
  voltage_min : Double,
  voltage_max : Double,
  tolerance : Double,
  max_iter : Int32,
) -> Result[Array[PhaseContingency], String] {
  if voltage_min.is_nan() ||
    voltage_max.is_nan() ||
    voltage_min.is_inf() ||
    voltage_max.is_inf() ||
    voltage_min < 0.0 ||
    voltage_min > voltage_max {
    return Err("invalid contingency voltage limits")
  }
  if !(tolerance > 0.0) || tolerance > 1.0e308 || max_iter <= 0 {
    return Err("invalid contingency solver options")
  }
  let topo = match build_topology(net) {
    Err(e) => return Err("topology: " + e.describe())
    Ok(value) => value
  }
  // 基准工况必须先可解：N-1 影响范围（受影响节点、失电相、失供负荷）都要
  // 与基准带电状态比较，基准不收敛时没有可比口径，直接拒绝整个扫描。
  let base_solved = match sweep(net, topo, tolerance, max_iter) {
    Err(e) => return Err("base case: " + e.describe())
    Ok(value) => value
  }
  let base_supplied : Array[Switch] = []
  for i in 0..<net.node_count() {
    base_supplied.push(base_solved.supplied_phases(i).unwrap())
  }
  let out : Array[PhaseContingency] = []
  for edge_index in 0..<net.edge_count() {
    let base_edge = net.edge_at(edge_index)
    for phase in 0..<3 {
      let phase_closed = match phase {
        0 => base_edge.sw().a()
        1 => base_edge.sw().b()
        _ => base_edge.sw().c()
      }
      // An already-open phase is part of the base operating state, not a new
      // N-1 contingency. Emitting it would duplicate the base case and skew
      // scenario counts and severity summaries.
      if !phase_closed {
        continue
      }
      let edges : Array[DistEdge] = []
      for i in 0..<net.edge_count() {
        let edge = net.edge_at(i)
        edges.push(
          if i == edge_index {
            edge.with_switch(edge.sw().open_phase(phase))
          } else {
            edge
          },
        )
      }
      let scenario = DistNet::make(
        net.nodes(),
        edges,
        net.root_id(),
        net.v_root(),
      )
      match sweep(scenario, topo, tolerance, max_iter) {
        Err(e) =>
          out.push(
            contingency_failed(
              edge_index,
              base_edge.from_id(),
              base_edge.to_id(),
              phase,
              e,
            ),
          )
        Ok(solved) => {
          let limits = match
            voltage_violations_checked(
              solved, scenario, voltage_min, voltage_max,
            ) {
            Err(e) => return Err(e)
            Ok(value) => value
          }
          let extremes = voltage_extremes(solved)
          let (affected, lost_phases, isolated, unserved) = scenario_impact(
            scenario, base_supplied, solved,
          )
          let violation_count = limits.length()
          let min_v = extremes.map(value => value.0)
          let max_v = extremes.map(value => value.1)
          let status = if isolated > 0 || lost_phases > 0 {
            DeEnergized
          } else if violation_count > 0 {
            VoltageViolation
          } else {
            Nominal
          }
          let severity = energized_severity(
            isolated, unserved, affected, violation_count, min_v, max_v, voltage_min,
            voltage_max,
          )
          out.push({
            edge_index,
            from_id: base_edge.from_id(),
            to_id: base_edge.to_id(),
            phase,
            status,
            converged: true,
            min_voltage: min_v,
            max_voltage: max_v,
            violation_count: Some(violation_count),
            affected_nodes: Some(affected),
            deenergized_phases: Some(lost_phases),
            isolated_nodes: Some(isolated),
            unserved_active: Some(unserved),
            total_loss_active: Some(total_loss_active(scenario, solved)),
            iterations: Some(solved.iter()),
            severity,
            error: None,
          })
        }
      }
    }
  }
  Ok(out)
}

///|
/// 把公开的求解器错误映射到场景分级：拓扑/拓扑不匹配/配置非法归为 `Rejected`，
/// 未收敛或出现非有限值归为 `NonConverged`。两个枚举均为公开类型，不暴露内部状态。
pub fn ContingencyStatus::from_sweep_error(e : SweepErr) -> ContingencyStatus {
  match e {
    SweepErr::Topology(_)
    | SweepErr::TopologyMismatch
    | SweepErr::InvalidConfig => Rejected
    SweepErr::NonFinite(_) | SweepErr::NotConverged(_, _) => NonConverged
  }
}

///|
/// 求解失败场景的公开构造入口：外部自有的情景筛查循环（例如读入外部场景表后
/// 逐个求解）可以用同一套行结构记录失败工况，字段口径与内置扫描保持一致。
/// 失败行的数值结果字段全部为 `None`，严重度按失败类型取失败档，错误信息取自
/// `SweepErr::describe`。
pub fn contingency_failed(
  edge_index : Int32,
  from_id : Int32,
  to_id : Int32,
  phase : Int32,
  err : SweepErr,
) -> PhaseContingency {
  let status = ContingencyStatus::from_sweep_error(err)
  {
    edge_index,
    from_id,
    to_id,
    phase,
    status,
    converged: false,
    min_voltage: None,
    max_voltage: None,
    violation_count: None,
    affected_nodes: None,
    deenergized_phases: None,
    isolated_nodes: None,
    unserved_active: None,
    total_loss_active: None,
    iterations: None,
    severity: failure_severity(status),
    error: Some(err.describe()),
  }
}

///|
/// 统计场景相对基准工况的供电损失：受影响节点、失电相、整节点断电与失供有功。
/// 只比较基准本带电的相；基准已断开的相不计入本次 N-1 影响。
fn scenario_impact(
  net : DistNet,
  base_supplied : Array[Switch],
  solved : SweepOk,
) -> (Int32, Int32, Int32, Double) {
  let mut affected = 0
  let mut lost_phases = 0
  let mut isolated = 0
  let mut unserved = 0.0
  for i in 0..<net.node_count() {
    let node = net.node_at(i)
    if node.id() == net.root_id() {
      continue
    }
    let base = base_supplied[i]
    let scenario = solved.supplied_phases(i).unwrap()
    let base_on = [base.a(), base.b(), base.c()]
    let sc_on = [scenario.a(), scenario.b(), scenario.c()]
    let demand = [node.s().a().re, node.s().b().re, node.s().c().re]
    let mut node_lost = 0
    let mut base_has_phase = false
    let mut sc_has_phase = false
    for p in 0..<3 {
      if base_on[p] {
        base_has_phase = true
      }
      if sc_on[p] {
        sc_has_phase = true
      }
      if base_on[p] && !sc_on[p] {
        node_lost += 1
        unserved += demand[p]
      }
    }
    if node_lost > 0 {
      affected += 1
      lost_phases += node_lost
    }
    if base_has_phase && !sc_has_phase {
      isolated += 1
    }
  }
  (affected, lost_phases, isolated, unserved)
}

///|
/// 失败场景评分：未收敛高于被拒绝；两者都压在任何成功场景评分之上。
fn failure_severity(status : ContingencyStatus) -> Double {
  match status {
    NonConverged => 1.0e12
    Rejected => 1.0e11
    _ => 0.0
  }
}

///|
/// 成功场景评分。权重是显式排序阈值，不是物理量：
/// 整节点断电 > 失供负荷 > 受影响节点 > 越限相数 > 电压越限幅度（p.u.）。
fn energized_severity(
  isolated : Int32,
  unserved : Double,
  affected : Int32,
  violation_count : Int32,
  min_v : Double?,
  max_v : Double?,
  voltage_min : Double,
  voltage_max : Double,
) -> Double {
  let mut margin = 0.0
  match min_v {
    Some(v) => if v < voltage_min { margin = margin + (voltage_min - v) }
    None => ()
  }
  match max_v {
    Some(v) => if v > voltage_max { margin = margin + (v - voltage_max) }
    None => ()
  }
  1.0e8 * isolated.to_double() +
  1.0e6 * unserved +
  1.0e4 * affected.to_double() +
  1.0e3 * violation_count.to_double() +
  margin
}

///|
/// Stable CSV export for contingency review and risk sorting.
pub fn phase_contingencies_to_csv(rows : Array[PhaseContingency]) -> String {
  let mut out = "edge_index,from_id,to_id,phase,converged,min_voltage_pu,max_voltage_pu,violation_count,affected_nodes,deenergized_phases,isolated_nodes,unserved_active_pu,total_loss_active_pu,iterations,severity,status,error\n"
  for row in rows {
    let error = row.error().unwrap_or("").replace_all(old="\"", new="\"\"")
    out = out +
      row.edge_index().to_string() +
      "," +
      row.from_id().to_string() +
      "," +
      row.to_id().to_string() +
      "," +
      row.phase().to_string() +
      "," +
      row.converged().to_string() +
      "," +
      contingency_double(row.min_voltage()) +
      "," +
      contingency_double(row.max_voltage()) +
      "," +
      contingency_int(row.violation_count()) +
      "," +
      contingency_int(row.affected_nodes()) +
      "," +
      contingency_int(row.deenergized_phases()) +
      "," +
      contingency_int(row.isolated_nodes()) +
      "," +
      contingency_double(row.unserved_active()) +
      "," +
      contingency_double(row.total_loss_active()) +
      "," +
      contingency_int(row.iterations()) +
      "," +
      row.severity().to_string() +
      "," +
      row.status().describe() +
      ",\"" +
      error +
      "\"\n"
  }
  out
}

///|
/// Deterministic JSON export: object keys in fixed order, `null` for unavailable
/// numeric fields. Error strings escape backslashes and double quotes.
pub fn phase_contingencies_to_json(rows : Array[PhaseContingency]) -> String {
  let mut out = "[\n"
  let mut first = true
  for row in rows {
    if !first {
      out = out + ",\n"
    }
    first = false
    let error = row.error().unwrap_or("")
    out = out +
      "  {\n" +
      "    \"edge_index\": " +
      row.edge_index().to_string() +
      ",\n" +
      "    \"from_id\": " +
      row.from_id().to_string() +
      ",\n" +
      "    \"to_id\": " +
      row.to_id().to_string() +
      ",\n" +
      "    \"phase\": " +
      row.phase().to_string() +
      ",\n" +
      "    \"status\": \"" +
      row.status().describe() +
      "\",\n" +
      "    \"converged\": " +
      row.converged().to_string() +
      ",\n" +
      "    \"min_voltage_pu\": " +
      contingency_json_double(row.min_voltage()) +
      ",\n" +
      "    \"max_voltage_pu\": " +
      contingency_json_double(row.max_voltage()) +
      ",\n" +
      "    \"violation_count\": " +
      contingency_json_int(row.violation_count()) +
      ",\n" +
      "    \"affected_nodes\": " +
      contingency_json_int(row.affected_nodes()) +
      ",\n" +
      "    \"deenergized_phases\": " +
      contingency_json_int(row.deenergized_phases()) +
      ",\n" +
      "    \"isolated_nodes\": " +
      contingency_json_int(row.isolated_nodes()) +
      ",\n" +
      "    \"unserved_active_pu\": " +
      contingency_json_double(row.unserved_active()) +
      ",\n" +
      "    \"total_loss_active_pu\": " +
      contingency_json_double(row.total_loss_active()) +
      ",\n" +
      "    \"iterations\": " +
      contingency_json_int(row.iterations()) +
      ",\n" +
      "    \"severity\": " +
      row.severity().to_string() +
      ",\n" +
      "    \"error\": \"" +
      json_escape(error) +
      "\"\n" +
      "  }"
  }
  out + "\n]\n"
}

///|
fn contingency_double(value : Double?) -> String {
  match value {
    None => ""
    Some(value) => value.to_string()
  }
}

///|
fn contingency_int(value : Int32?) -> String {
  match value {
    None => ""
    Some(value) => value.to_string()
  }
}

///|
fn contingency_json_double(value : Double?) -> String {
  match value {
    None => "null"
    Some(value) => value.to_string()
  }
}

///|
fn contingency_json_int(value : Int32?) -> String {
  match value {
    None => "null"
    Some(value) => value.to_string()
  }
}

///|
fn json_escape(s : String) -> String {
  s.replace_all(old="\\", new="\\\\").replace_all(old="\"", new="\\\"")
}

///|
fn cmp_double(a : Double, b : Double) -> Int32 {
  if a > b {
    1
  } else if a < b {
    -1
  } else {
    0
  }
}

///|
fn cmp_int(a : Int32, b : Int32) -> Int32 {
  if a > b {
    1
  } else if a < b {
    -1
  } else {
    0
  }
}
