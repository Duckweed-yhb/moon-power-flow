///|
/// One single-phase branch-outage result in an N-1 scan.
pub struct PhaseContingency {
  edge_index : Int32
  from_id : Int32
  to_id : Int32
  phase : Int32
  converged : Bool
  min_voltage : Double?
  max_voltage : Double?
  violation_count : Int32?
  total_loss_active : Double?
  iterations : Int32?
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
pub fn PhaseContingency::total_loss_active(self : PhaseContingency) -> Double? {
  self.total_loss_active
}

///|
pub fn PhaseContingency::iterations(self : PhaseContingency) -> Int32? {
  self.iterations
}

///|
pub fn PhaseContingency::error(self : PhaseContingency) -> String? {
  self.error
}

///|
/// Compact N-1 screening summary for dashboards and acceptance reports.
pub struct ContingencySummary {
  scenarios : Int32
  non_converged : Int32
  scenarios_with_violations : Int32
  total_violations : Int32
}

///|
pub fn ContingencySummary::scenarios(self : ContingencySummary) -> Int32 {
  self.scenarios
}

///|
pub fn ContingencySummary::non_converged(self : ContingencySummary) -> Int32 {
  self.non_converged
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
pub fn summarize_phase_contingencies(
  rows : Array[PhaseContingency],
) -> ContingencySummary {
  let mut non_converged = 0
  let mut scenarios_with_violations = 0
  let mut total_violations = 0
  for row in rows {
    if !row.converged() {
      non_converged += 1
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
  }
  {
    scenarios: rows.length(),
    non_converged,
    scenarios_with_violations,
    total_violations,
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
          out.push({
            edge_index,
            from_id: base_edge.from_id(),
            to_id: base_edge.to_id(),
            phase,
            converged: false,
            min_voltage: None,
            max_voltage: None,
            violation_count: None,
            total_loss_active: None,
            iterations: None,
            error: Some(e.describe()),
          })
        Ok(solved) => {
          let limits = match
            voltage_violations_checked(
              solved, scenario, voltage_min, voltage_max,
            ) {
            Err(e) => return Err(e)
            Ok(value) => value
          }
          let extremes = voltage_extremes(solved)
          out.push({
            edge_index,
            from_id: base_edge.from_id(),
            to_id: base_edge.to_id(),
            phase,
            converged: true,
            min_voltage: extremes.map(value => value.0),
            max_voltage: extremes.map(value => value.1),
            violation_count: Some(limits.length()),
            total_loss_active: Some(total_loss_active(scenario, solved)),
            iterations: Some(solved.iter()),
            error: None,
          })
        }
      }
    }
  }
  Ok(out)
}

///|
/// Stable CSV export for contingency review and risk sorting.
pub fn phase_contingencies_to_csv(rows : Array[PhaseContingency]) -> String {
  let mut out = "edge_index,from_id,to_id,phase,converged,min_voltage_pu,max_voltage_pu,violation_count,total_loss_active_pu,iterations,error\n"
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
      contingency_double(row.total_loss_active()) +
      "," +
      contingency_int(row.iterations()) +
      ",\"" +
      error +
      "\"\n"
  }
  out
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
