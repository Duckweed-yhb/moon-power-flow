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

///|
test "contingency impact metrics compare each scenario against the base case" {
  let rows = @dist.scan_single_phase_outages(
    @dist.case_balanced(),
    0.95,
    1.05,
    1.0e-10,
    100,
  ).unwrap()
  assert_eq(rows.length(), 9)
  for row in rows {
    assert_true(row.converged())
    assert_true(row.error() is None)
    assert_true(row.status() is @dist.DeEnergized)
    match row.edge_index() {
      0 => {
        // 上游支路开相：下游 2/3/4 三个节点同时失去该相。
        assert_eq(row.affected_nodes().unwrap(), 3)
        assert_eq(row.deenergized_phases().unwrap(), 3)
        assert_eq(row.isolated_nodes().unwrap(), 0)
        assert_true((row.unserved_active().unwrap() - 0.30).abs() < 1.0e-9)
      }
      _ => {
        // 下游支路开相：只有末端节点失去该相。
        assert_eq(row.affected_nodes().unwrap(), 1)
        assert_eq(row.deenergized_phases().unwrap(), 1)
        assert_eq(row.isolated_nodes().unwrap(), 0)
        assert_true((row.unserved_active().unwrap() - 0.10).abs() < 1.0e-9)
      }
    }
  }
  let summary = @dist.summarize_phase_contingencies(rows)
  assert_eq(summary.de_energized(), 9)
  assert_eq(summary.rejected(), 0)
  assert_eq(summary.non_converged(), 0)
  assert_eq(summary.nominal(), 0)
  assert_eq(summary.voltage_violation(), 0)
  assert_eq(summary.affected_nodes(), 15)
  assert_eq(summary.deenergized_phases(), 15)
  assert_eq(summary.isolated_nodes(), 0)
  assert_true((summary.unserved_active() - 1.5).abs() < 1.0e-9)
}

///|
test "single-phase lateral outage isolates the downstream node" {
  let z = @model.cx(0.01, 0.02)
  let nodes = [
    @dist.DistNode::make(1, @dist.Phasor::zero()),
    @dist.DistNode::make(2, @dist.Phasor::uniform(@model.cx(0.05, 0.01))),
    @dist.DistNode::make(
      3,
      @dist.phasor(
        @model.cx(0.08, 0.02),
        @model.cx(0.0, 0.0),
        @model.cx(0.0, 0.0),
      ),
    ),
  ]
  // 3 号节点所在分支只送 a 相，b/c 在基准工况就是断开的。
  let only_a = @dist.Switch::closed().open_phase(1).open_phase(2)
  let edges = [
    @dist.DistEdge::make(1, 2, @dist.z3_diag(z, z, z)),
    @dist.DistEdge::make(2, 3, @dist.z3_diag(z, z, z)).with_switch(only_a),
  ]
  let net = @dist.DistNet::make(
    nodes,
    edges,
    1,
    @dist.Phasor::balanced(1.0, 0.0),
  )
  let rows = @dist.scan_single_phase_outages(net, 0.95, 1.05, 1.0e-10, 100).unwrap()
  // 主支路三相 + 单相分支的 a 相；分支 b/c 基准已断开，不重复出场景。
  assert_eq(rows.length(), 4)
  let isolated = rows.filter(fn(row) {
    row.edge_index() == 1 && row.phase() == 0
  })
  assert_eq(isolated.length(), 1)
  let row = isolated[0]
  assert_eq(row.affected_nodes().unwrap(), 1)
  assert_eq(row.deenergized_phases().unwrap(), 1)
  assert_eq(row.isolated_nodes().unwrap(), 1)
  assert_true((row.unserved_active().unwrap() - 0.08).abs() < 1.0e-9)
  assert_true(row.status() is @dist.DeEnergized)
}

///|
test "rank orders by severity with deterministic edge and phase tie-break" {
  let rows = @dist.scan_single_phase_outages(
    @dist.case_balanced(),
    0.95,
    1.05,
    1.0e-10,
    100,
  ).unwrap()
  let ranked = @dist.rank_phase_contingencies(rows)
  for i in 1..<ranked.length() {
    assert_true(ranked[i - 1].severity() >= ranked[i].severity())
  }
  // 上游开相最严重；同分按支路号、相号升序回退。
  let edge_order : Array[Int32] = []
  for row in ranked {
    edge_order.push(row.edge_index())
  }
  assert_eq(edge_order, [0, 0, 0, 1, 1, 1, 2, 2, 2])
  // 排序不改动原数组的扫描顺序。
  assert_eq(rows[0].edge_index(), 0)
  assert_eq(rows[0].phase(), 0)
}

///|
test "contingency CSV and JSON exports are deterministic and stable" {
  let rows = @dist.scan_single_phase_outages(
    @dist.case_balanced(),
    0.95,
    1.05,
    1.0e-10,
    100,
  ).unwrap()
  let csv = @dist.phase_contingencies_to_csv(rows)
  assert_true(
    csv.contains(
      "affected_nodes,deenergized_phases,isolated_nodes,unserved_active_pu",
    ),
  )
  let json = @dist.phase_contingencies_to_json(rows)
  assert_true(json.has_prefix("[\n"))
  assert_true(json.contains("\"status\": \"de_energized\""))
  assert_true(json.contains("\"severity\": "))
  assert_eq(json, @dist.phase_contingencies_to_json(rows))
}
