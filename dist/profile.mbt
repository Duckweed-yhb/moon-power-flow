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
