///|
test "single-phase outage scan covers every edge and phase" {
  let net = @dist.case_four_node()
  let rows = @dist.scan_single_phase_outages(net, 0.95, 1.05, 1.0e-10, 100).unwrap()
  assert_eq(rows.length(), net.edge_count() * 3)
  for row in rows {
    assert_true(row.phase() >= 0 && row.phase() < 3)
    assert_true(row.converged())
    assert_true(row.min_voltage() is Some(_))
    assert_true(row.violation_count() is Some(_))
  }
}

///|
test "outage scenarios are independent and identify the opened phase" {
  let rows = @dist.scan_single_phase_outages(
    @dist.case_balanced(),
    0.95,
    1.05,
    1.0e-10,
    100,
  ).unwrap()
  assert_eq(rows.length(), 9)
  assert_eq(rows[0].edge_index(), 0)
  assert_eq(rows[0].phase(), 0)
  assert_eq(rows[1].phase(), 1)
  assert_eq(rows[2].phase(), 2)
  assert_eq(rows[0].min_voltage(), Some(0.0))
  assert_eq(rows[1].min_voltage(), Some(0.0))
  assert_eq(rows[2].min_voltage(), Some(0.0))
}

///|
test "contingency CSV is stable and invalid options are rejected" {
  let rows = @dist.scan_single_phase_outages(
    @dist.case_balanced(),
    0.95,
    1.05,
    1.0e-10,
    100,
  ).unwrap()
  let csv = @dist.phase_contingencies_to_csv(rows)
  assert_true(csv.has_prefix("edge_index,from_id,to_id,phase,converged"))
  assert_true(csv.contains("0,1,2,0,true,0,"))
  assert_true(
    @dist.scan_single_phase_outages(
      @dist.case_balanced(),
      1.1,
      0.9,
      1.0e-10,
      100,
    )
    is Err(_),
  )
}

///|
test "contingency summary separates solver failures from limit violations" {
  let rows = @dist.scan_single_phase_outages(
    @dist.case_balanced(),
    0.95,
    1.05,
    1.0e-10,
    100,
  ).unwrap()
  let summary = @dist.summarize_phase_contingencies(rows)
  assert_eq(summary.scenarios(), 9)
  assert_eq(summary.non_converged(), 0)
  assert_true(summary.scenarios_with_violations() > 0)
  assert_true(summary.total_violations() >= summary.scenarios_with_violations())
  let critical = @dist.critical_phase_contingencies(rows)
  assert_eq(critical.length(), summary.scenarios_with_violations())
  for row in critical {
    assert_true(!row.converged() || row.violation_count().unwrap_or(0) > 0)
  }
}

///|
test "contingency scan skips phases already open in the base network" {
  let base = @dist.case_balanced()
  let edges : Array[@dist.DistEdge] = []
  for index in 0..<base.edge_count() {
    let edge = base.edge_at(index)
    edges.push(
      if index == 0 {
        edge.with_switch(edge.sw().open_phase(0))
      } else {
        edge
      },
    )
  }
  let net = @dist.DistNet::make(
    base.nodes(),
    edges,
    base.root_id(),
    base.v_root(),
  )
  let rows = @dist.scan_single_phase_outages(net, 0.95, 1.05, 1.0e-10, 100).unwrap()
  assert_eq(rows.length(), base.edge_count() * 3 - 1)
  for row in rows {
    assert_false(row.edge_index() == 0 && row.phase() == 0)
  }
}
