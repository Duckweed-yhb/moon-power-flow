///|
/// 批量负荷工况的单步摘要。
pub struct ProfilePoint {
  step : Int32
  load_scale : Double
  min_voltage : Double
  max_voltage : Double
  total_loss_active : Double
  root_injection_active : Double
  violation_count : Int32
  iterations : Int32
}

///|
pub fn ProfilePoint::step(self : ProfilePoint) -> Int32 {
  self.step
}

///|
pub fn ProfilePoint::load_scale(self : ProfilePoint) -> Double {
  self.load_scale
}

///|
pub fn ProfilePoint::min_voltage(self : ProfilePoint) -> Double {
  self.min_voltage
}

///|
pub fn ProfilePoint::max_voltage(self : ProfilePoint) -> Double {
  self.max_voltage
}

///|
pub fn ProfilePoint::total_loss_active(self : ProfilePoint) -> Double {
  self.total_loss_active
}

///|
pub fn ProfilePoint::root_injection_active(self : ProfilePoint) -> Double {
  self.root_injection_active
}

///|
pub fn ProfilePoint::violation_count(self : ProfilePoint) -> Int32 {
  self.violation_count
}

///|
pub fn ProfilePoint::iterations(self : ProfilePoint) -> Int32 {
  self.iterations
}

///|
/// 批量工况失败原因。错误保留工况下标，便于定位长时间序列中的坏点。
pub enum ProfileErr {
  InvalidLimits(Double, Double)
  InvalidScale(Int32, Double)
  InvalidSolverOptions(Double, Int32)
  Topology(String)
  Solve(Int32, String)
  NoSuppliedVoltage(Int32)
}

///|
pub fn ProfileErr::describe(self : ProfileErr) -> String {
  match self {
    InvalidLimits(lo, hi) =>
      "voltage limits must be finite and satisfy 0 <= min <= max, got " +
      lo.to_string() +
      ".." +
      hi.to_string()
    InvalidScale(step, scale) =>
      "load scale at step " +
      step.to_string() +
      " must be finite and non-negative, got " +
      scale.to_string()
    InvalidSolverOptions(tol, max_iter) =>
      "solver options require finite positive tolerance and max_iter > 0, got tol=" +
      tol.to_string() +
      ", max_iter=" +
      max_iter.to_string()
    Topology(message) => "topology: " + message
    Solve(step, message) => "step " + step.to_string() + ": " + message
    NoSuppliedVoltage(step) =>
      "step " + step.to_string() + " has no supplied phase voltage"
  }
}

///|
fn profile_finite(value : Double) -> Bool {
  value == value && value.abs() <= 1.0e308
}

///|
/// 复制馈线并统一缩放所有母线负荷。线路、变压器、开关和根电压保持不变。
pub fn scale_loads(net : DistNet, factor : Double) -> Result[DistNet, String] {
  if !profile_finite(factor) || factor < 0.0 {
    return Err("load scale must be finite and non-negative")
  }
  let nodes : Array[DistNode] = []
  for node in net.nodes() {
    nodes.push(DistNode::make(node.id(), node.s().scale(factor)))
  }
  let edges : Array[DistEdge] = []
  let mut i = 0
  while i < net.edge_count() {
    edges.push(net.edge_at(i))
    i += 1
  }
  Ok(DistNet::make(nodes, edges, net.root_id(), net.v_root()))
}

///|
/// 对同一馈线按负荷倍率序列执行批量前推回代，并生成逐步工程摘要。
/// 拓扑只校验一次；每一步从同一基准网络缩放，避免倍率累计应用。
pub fn run_load_profile(
  net : DistNet,
  load_scales : Array[Double],
  voltage_min : Double,
  voltage_max : Double,
  tolerance : Double,
  max_iter : Int32,
) -> Result[Array[ProfilePoint], ProfileErr] {
  if !profile_finite(voltage_min) ||
    !profile_finite(voltage_max) ||
    voltage_min < 0.0 ||
    voltage_min > voltage_max {
    return Err(InvalidLimits(voltage_min, voltage_max))
  }
  if !profile_finite(tolerance) || tolerance <= 0.0 || max_iter <= 0 {
    return Err(InvalidSolverOptions(tolerance, max_iter))
  }
  let topo = match build_topology(net) {
    Ok(value) => value
    Err(error) => return Err(Topology(error.describe()))
  }
  let points : Array[ProfilePoint] = []
  let mut step = 0
  while step < load_scales.length() {
    let factor = load_scales[step]
    if !profile_finite(factor) || factor < 0.0 {
      return Err(InvalidScale(step, factor))
    }
    let scenario = scale_loads(net, factor).unwrap()
    let solved = match sweep(scenario, topo, tolerance, max_iter) {
      Ok(value) => value
      Err(error) => return Err(Solve(step, error.describe()))
    }
    let (lo, hi) = match voltage_extremes(solved) {
      Some(value) => value
      None => return Err(NoSuppliedVoltage(step))
    }
    points.push({
      step,
      load_scale: factor,
      min_voltage: lo,
      max_voltage: hi,
      total_loss_active: total_loss_active(scenario, solved),
      root_injection_active: root_injection_active(scenario, solved),
      violation_count: voltage_violations(
        solved, scenario, voltage_min, voltage_max,
      ).length(),
      iterations: solved.iter(),
    })
    step += 1
  }
  Ok(points)
}

///|
/// 将摘要序列化为 RFC 4180 兼容的简单 CSV（字段均为数值，无需转义）。
pub fn profile_to_csv(points : Array[ProfilePoint]) -> String {
  let mut out = "step,load_scale,min_voltage_pu,max_voltage_pu,total_loss_active_pu,root_injection_active_pu,violation_count,iterations\n"
  for point in points {
    out = out +
      point.step.to_string() +
      "," +
      point.load_scale.to_string() +
      "," +
      point.min_voltage.to_string() +
      "," +
      point.max_voltage.to_string() +
      "," +
      point.total_loss_active.to_string() +
      "," +
      point.root_injection_active.to_string() +
      "," +
      point.violation_count.to_string() +
      "," +
      point.iterations.to_string() +
      "\n"
  }
  out
}

///|
/// 单个母线在某一快照中的负荷倍率。
pub struct NodeLoadFactor {
  node_id : Int32
  factor : Double
}

///|
pub fn NodeLoadFactor::new(node_id : Int32, factor : Double) -> NodeLoadFactor {
  { node_id, factor, }
}

///|
pub fn NodeLoadFactor::node_id(self : NodeLoadFactor) -> Int32 {
  self.node_id
}

///|
pub fn NodeLoadFactor::factor(self : NodeLoadFactor) -> Double {
  self.factor
}

///|
/// 带时间标签的节点级负荷快照。未列出的母线保持基准负荷。
pub struct LoadSnapshot {
  timestamp : String
  factors : Array[NodeLoadFactor]
}

///|
pub fn LoadSnapshot::new(
  timestamp : String,
  factors : Array[NodeLoadFactor],
) -> LoadSnapshot {
  { timestamp, factors, }
}

///|
pub fn LoadSnapshot::timestamp(self : LoadSnapshot) -> String {
  self.timestamp
}

///|
pub fn LoadSnapshot::factors(self : LoadSnapshot) -> Array[NodeLoadFactor] {
  self.factors
}

///|
/// 节点级快照的求解摘要。
pub struct TimedProfilePoint {
  timestamp : String
  point : ProfilePoint
}

///|
pub fn TimedProfilePoint::timestamp(self : TimedProfilePoint) -> String {
  self.timestamp
}

///|
pub fn TimedProfilePoint::point(self : TimedProfilePoint) -> ProfilePoint {
  self.point
}

///|
fn scale_snapshot(
  net : DistNet,
  snapshot : LoadSnapshot,
  step : Int32,
) -> Result[DistNet, ProfileErr] {
  let factors = snapshot.factors()
  let mut i = 0
  while i < factors.length() {
    let item = factors[i]
    if !profile_finite(item.factor()) || item.factor() < 0.0 {
      return Err(InvalidScale(step, item.factor()))
    }
    if net.find_index(item.node_id()) is None {
      return Err(
        Solve(
          step,
          "unknown node id " + item.node_id().to_string() + " in load snapshot",
        ),
      )
    }
    let mut j = 0
    while j < i {
      if factors[j].node_id() == item.node_id() {
        return Err(
          Solve(
            step,
            "duplicate node id " +
            item.node_id().to_string() +
            " in load snapshot",
          ),
        )
      }
      j += 1
    }
    i += 1
  }
  let nodes : Array[DistNode] = []
  for node in net.nodes() {
    let mut factor = 1.0
    for item in factors {
      if item.node_id() == node.id() {
        factor = item.factor()
      }
    }
    nodes.push(DistNode::make(node.id(), node.s().scale(factor)))
  }
  let edges : Array[DistEdge] = []
  let mut edge = 0
  while edge < net.edge_count() {
    edges.push(net.edge_at(edge))
    edge += 1
  }
  Ok(DistNet::make(nodes, edges, net.root_id(), net.v_root()))
}

///|
/// 执行带时间标签的节点级负荷快照序列。
///
/// 每个快照均从基准网络独立生成；未列出的节点保持 1.0 倍基准负荷。
pub fn run_node_load_profile(
  net : DistNet,
  snapshots : Array[LoadSnapshot],
  voltage_min : Double,
  voltage_max : Double,
  tolerance : Double,
  max_iter : Int32,
) -> Result[Array[TimedProfilePoint], ProfileErr] {
  if !profile_finite(voltage_min) ||
    !profile_finite(voltage_max) ||
    voltage_min < 0.0 ||
    voltage_min > voltage_max {
    return Err(InvalidLimits(voltage_min, voltage_max))
  }
  if !profile_finite(tolerance) || tolerance <= 0.0 || max_iter <= 0 {
    return Err(InvalidSolverOptions(tolerance, max_iter))
  }
  let topo = match build_topology(net) {
    Ok(value) => value
    Err(error) => return Err(Topology(error.describe()))
  }
  let result : Array[TimedProfilePoint] = []
  let mut step = 0
  while step < snapshots.length() {
    let snapshot = snapshots[step]
    let scenario = match scale_snapshot(net, snapshot, step) {
      Ok(value) => value
      Err(error) => return Err(error)
    }
    let solved = match sweep(scenario, topo, tolerance, max_iter) {
      Ok(value) => value
      Err(error) => return Err(Solve(step, error.describe()))
    }
    let (lo, hi) = match voltage_extremes(solved) {
      Some(value) => value
      None => return Err(NoSuppliedVoltage(step))
    }
    let point = {
      step,
      load_scale: 1.0,
      min_voltage: lo,
      max_voltage: hi,
      total_loss_active: total_loss_active(scenario, solved),
      root_injection_active: root_injection_active(scenario, solved),
      violation_count: voltage_violations(
        solved, scenario, voltage_min, voltage_max,
      ).length(),
      iterations: solved.iter(),
    }
    result.push({ timestamp: snapshot.timestamp(), point, })
    step += 1
  }
  Ok(result)
}

///|
/// 导出带时间标签的节点级批量结果。时间标签中的双引号按 CSV 规则转义。
pub fn timed_profile_to_csv(points : Array[TimedProfilePoint]) -> String {
  let mut out = "timestamp,step,min_voltage_pu,max_voltage_pu,total_loss_active_pu,root_injection_active_pu,violation_count,iterations\n"
  for timed in points {
    let point = timed.point()
    let timestamp = timed.timestamp().replace_all(old="\"", new="\"\"")
    out = out +
      "\"" +
      timestamp +
      "\"," +
      point.step().to_string() +
      "," +
      point.min_voltage().to_string() +
      "," +
      point.max_voltage().to_string() +
      "," +
      point.total_loss_active().to_string() +
      "," +
      point.root_injection_active().to_string() +
      "," +
      point.violation_count().to_string() +
      "," +
      point.iterations().to_string() +
      "\n"
  }
  out
}

///|
/// 等间隔批量工况的运行风险汇总。
///
/// `violation_steps` 与 `longest_violation_run` 的单位均为采样间隔；调用方可乘以
/// 实际采样周期，得到越限持续时间。`total_violations` 是所有节点/相的越限记录总数。
pub struct ProfileRiskSummary {
  sample_count : Int32
  violation_steps : Int32
  total_violations : Int32
  longest_violation_run : Int32
  worst_voltage_step : Int32
  worst_min_voltage : Double
  peak_loss_step : Int32
  peak_loss_active : Double
}

///|
pub fn ProfileRiskSummary::sample_count(self : ProfileRiskSummary) -> Int32 {
  self.sample_count
}

///|
pub fn ProfileRiskSummary::violation_steps(self : ProfileRiskSummary) -> Int32 {
  self.violation_steps
}

///|
pub fn ProfileRiskSummary::total_violations(self : ProfileRiskSummary) -> Int32 {
  self.total_violations
}

///|
pub fn ProfileRiskSummary::longest_violation_run(
  self : ProfileRiskSummary,
) -> Int32 {
  self.longest_violation_run
}

///|
pub fn ProfileRiskSummary::worst_voltage_step(
  self : ProfileRiskSummary,
) -> Int32 {
  self.worst_voltage_step
}

///|
pub fn ProfileRiskSummary::worst_min_voltage(
  self : ProfileRiskSummary,
) -> Double {
  self.worst_min_voltage
}

///|
pub fn ProfileRiskSummary::peak_loss_step(self : ProfileRiskSummary) -> Int32 {
  self.peak_loss_step
}

///|
pub fn ProfileRiskSummary::peak_loss_active(
  self : ProfileRiskSummary,
) -> Double {
  self.peak_loss_active
}

///|
/// 汇总等间隔批量工况中的电压越限持续性、最低电压和峰值损耗。
pub fn summarize_profile(
  points : Array[ProfilePoint],
) -> Result[ProfileRiskSummary, String] {
  if points.length() == 0 {
    return Err("cannot summarize an empty profile")
  }
  let mut violation_steps = 0
  let mut total_violations = 0
  let mut current_run = 0
  let mut longest_run = 0
  let mut worst_voltage_step = points[0].step()
  let mut worst_min_voltage = points[0].min_voltage()
  let mut peak_loss_step = points[0].step()
  let mut peak_loss_active = points[0].total_loss_active()
  for point in points {
    if point.violation_count() > 0 {
      violation_steps += 1
      total_violations += point.violation_count()
      current_run += 1
      if current_run > longest_run {
        longest_run = current_run
      }
    } else {
      current_run = 0
    }
    if point.min_voltage() < worst_min_voltage {
      worst_min_voltage = point.min_voltage()
      worst_voltage_step = point.step()
    }
    if point.total_loss_active() > peak_loss_active {
      peak_loss_active = point.total_loss_active()
      peak_loss_step = point.step()
    }
  }
  Ok({
    sample_count: points.length(),
    violation_steps,
    total_violations,
    longest_violation_run: longest_run,
    worst_voltage_step,
    worst_min_voltage,
    peak_loss_step,
    peak_loss_active,
  })
}

///|
/// 汇总带时间标签的节点级快照；步号仍可用于回查对应时间标签。
pub fn summarize_timed_profile(
  points : Array[TimedProfilePoint],
) -> Result[ProfileRiskSummary, String] {
  let plain : Array[ProfilePoint] = []
  for timed in points {
    plain.push(timed.point())
  }
  summarize_profile(plain)
}

///|
/// 带时间标签的运行风险摘要。数值指标沿用 `ProfileRiskSummary`，并把最低
/// 电压与峰值损耗工况映射回原始时间标签，供告警、报表和事件回放直接使用。
pub struct TimedProfileRiskSummary {
  summary : ProfileRiskSummary
  worst_voltage_timestamp : String
  peak_loss_timestamp : String
}

///|
pub fn TimedProfileRiskSummary::summary(
  self : TimedProfileRiskSummary,
) -> ProfileRiskSummary {
  self.summary
}

///|
pub fn TimedProfileRiskSummary::worst_voltage_timestamp(
  self : TimedProfileRiskSummary,
) -> String {
  self.worst_voltage_timestamp
}

///|
pub fn TimedProfileRiskSummary::peak_loss_timestamp(
  self : TimedProfileRiskSummary,
) -> String {
  self.peak_loss_timestamp
}

///|
/// 汇总带时间标签的快照，并保留最低电压与峰值损耗发生时间。
pub fn summarize_timed_profile_with_labels(
  points : Array[TimedProfilePoint],
) -> Result[TimedProfileRiskSummary, String] {
  let summary = match summarize_timed_profile(points) {
    Err(e) => return Err(e)
    Ok(value) => value
  }
  let mut worst_label = ""
  let mut peak_label = ""
  for timed in points {
    let step = timed.point().step()
    if step == summary.worst_voltage_step() {
      worst_label = timed.timestamp()
    }
    if step == summary.peak_loss_step() {
      peak_label = timed.timestamp()
    }
  }
  Ok({
    summary,
    worst_voltage_timestamp: worst_label,
    peak_loss_timestamp: peak_label,
  })
}

///|
/// 将风险摘要导出为单行 CSV。
pub fn profile_risk_to_csv(summary : ProfileRiskSummary) -> String {
  "sample_count,violation_steps,total_violations,longest_violation_run,worst_voltage_step,worst_min_voltage_pu,peak_loss_step,peak_loss_active_pu\n" +
  summary.sample_count().to_string() +
  "," +
  summary.violation_steps().to_string() +
  "," +
  summary.total_violations().to_string() +
  "," +
  summary.longest_violation_run().to_string() +
  "," +
  summary.worst_voltage_step().to_string() +
  "," +
  summary.worst_min_voltage().to_string() +
  "," +
  summary.peak_loss_step().to_string() +
  "," +
  summary.peak_loss_active().to_string() +
  "\n"
}

///|
/// 导出带时间标签的关键风险工况。标签按 CSV 规则转义。
pub fn timed_profile_risk_to_csv(summary : TimedProfileRiskSummary) -> String {
  let base = summary.summary()
  let worst = summary
    .worst_voltage_timestamp()
    .replace_all(old="\"", new="\"\"")
  let peak = summary.peak_loss_timestamp().replace_all(old="\"", new="\"\"")
  "sample_count,violation_steps,total_violations,longest_violation_run,worst_voltage_timestamp,worst_min_voltage_pu,peak_loss_timestamp,peak_loss_active_pu\n" +
  base.sample_count().to_string() +
  "," +
  base.violation_steps().to_string() +
  "," +
  base.total_violations().to_string() +
  "," +
  base.longest_violation_run().to_string() +
  ",\"" +
  worst +
  "\"," +
  base.worst_min_voltage().to_string() +
  ",\"" +
  peak +
  "\"," +
  base.peak_loss_active().to_string() +
  "\n"
}

///|
/// 将等间隔采样的越限点数换算为累计越限时长（小时）。
///
/// `sample_interval_minutes` 必须为有限正数。该值反映“有任一相越限”的
/// 采样时长，不会把同一时刻多个节点/相重复计时。
pub fn violation_duration_hours(
  summary : ProfileRiskSummary,
  sample_interval_minutes : Double,
) -> Result[Double, String] {
  if !profile_finite(sample_interval_minutes) || sample_interval_minutes <= 0.0 {
    return Err("sample interval minutes must be finite and positive")
  }
  Ok(summary.violation_steps().to_double() * sample_interval_minutes / 60.0)
}

///|
/// 将最长连续越限采样段换算为小时，便于直接用于运行风险报告。
pub fn longest_violation_duration_hours(
  summary : ProfileRiskSummary,
  sample_interval_minutes : Double,
) -> Result[Double, String] {
  if !profile_finite(sample_interval_minutes) || sample_interval_minutes <= 0.0 {
    return Err("sample interval minutes must be finite and positive")
  }
  Ok(
    summary.longest_violation_run().to_double() * sample_interval_minutes / 60.0,
  )
}
