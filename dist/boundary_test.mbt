///|
/// 基准工况边界测试：单节点、空负荷、极端阻抗、多跳断相传播、多开关预置，
/// 以及变压器 / OLTC 下游的 N-1 扫描。数值均为标幺值；功率平衡容差 1e-9 p.u.，
/// 与既有 `open_test` 一致；空载电压幅值与 1.0 p.u. 的差取 1e-12 p.u. 浮点容差。
fn boundary_solve(net : @dist.DistNet) -> @dist.SweepOk raise {
  let topo = match @dist.build_topology(net) {
    Ok(t) => t
    Err(e) => fail(e.describe())
  }
  match @dist.sweep(net, topo, 1.0e-12, 100) {
    Ok(r) => r
    Err(e) => fail(e.describe())
  }
}

///|
/// 单节点（只有根母线、零支路）：拓扑通过，求解在根电压处收敛，根注入与
/// 损耗均为零。这是网络规模的下边界，避免空网络在数组回代处越界。
test "single-node feeder solves at root voltage with zero injection and loss" {
  let net = @dist.DistNet::make(
    [@dist.DistNode::make(1, @dist.Phasor::zero())],
    [],
    1,
    @dist.Phasor::balanced(1.0, 0.0),
  )
  let r = boundary_solve(net)
  assert_eq(net.node_count(), 1)
  assert_eq(net.edge_count(), 0)
  let v = r.voltages()[0]
  assert_true((@model.cx_abs(v.a()) - 1.0).abs() <= 1.0e-12)
  assert_true((@model.cx_abs(v.b()) - 1.0).abs() <= 1.0e-12)
  assert_true((@model.cx_abs(v.c()) - 1.0).abs() <= 1.0e-12)
  assert_true(@dist.root_injection_active(net, r).abs() <= 1.0e-12)
  assert_true(@dist.total_loss_active(net, r).abs() <= 1.0e-12)
  assert_true(@dist.load_demand_active(net).abs() <= 1.0e-12)
}

///|
/// 空负荷链式馈线：支路连通但所有母线需求为零，没有负荷电流，全线电压保持
/// 额定、损耗与注入为零。
test "empty-load feeder keeps nominal voltage and zero losses" {
  let z = @model.cx(0.01, 0.02)
  let z3 = @dist.z3_diag(z, z, z)
  let zero = @dist.Phasor::zero()
  let net = @dist.DistNet::make(
    [
      @dist.DistNode::make(1, zero),
      @dist.DistNode::make(2, zero),
      @dist.DistNode::make(3, zero),
    ],
    [@dist.DistEdge::make(1, 2, z3), @dist.DistEdge::make(2, 3, z3)],
    1,
    @dist.Phasor::balanced(1.0, 0.0),
  )
  let r = boundary_solve(net)
  for node in r.voltages() {
    assert_true((@model.cx_abs(node.a()) - 1.0).abs() <= 1.0e-12)
    assert_true((@model.cx_abs(node.b()) - 1.0).abs() <= 1.0e-12)
    assert_true((@model.cx_abs(node.c()) - 1.0).abs() <= 1.0e-12)
  }
  assert_true(@dist.root_injection_active(net, r).abs() <= 1.0e-12)
  assert_true(@dist.total_loss_active(net, r).abs() <= 1.0e-12)
  let inject = @dist.root_injection_active(net, r)
  let balance = @dist.load_demand_active(net) + @dist.total_loss_active(net, r)
  assert_true((inject - balance).abs() <= 1.0e-9)
}

///|
/// 极端阻抗两侧：高阻抗馈线仍收敛，电压有限且低于额定；近零阻抗馈线电压
/// 几乎平直、损耗可忽略。两个方向都不应出现 NaN / 非有限值。
test "high impedance converges with a bounded drop; near-zero impedance stays flat" {
  let load = @model.cx(0.05, 0.01)
  let v_root = @dist.Phasor::balanced(1.0, 0.0)

  let zh = @model.cx(1.0, 1.0)
  let high = @dist.DistNet::make(
    [
      @dist.DistNode::make(1, @dist.Phasor::zero()),
      @dist.DistNode::make(2, @dist.Phasor::uniform(load)),
    ],
    [@dist.DistEdge::make(1, 2, @dist.z3_diag(zh, zh, zh))],
    1,
    v_root,
  )
  let rh = boundary_solve(high)
  let vh = rh.voltages()[1]
  let ha = @model.cx_abs(vh.a())
  let hb = @model.cx_abs(vh.b())
  let hc = @model.cx_abs(vh.c())
  assert_true(ha.is_nan() == false && ha.is_inf() == false)
  assert_true(hb.is_nan() == false && hb.is_inf() == false)
  assert_true(hc.is_nan() == false && hc.is_inf() == false)
  assert_true(ha > 0.8 && ha < 1.0)
  assert_true(@dist.total_loss_active(high, rh) >= 0.0)
  let balance_h = @dist.load_demand_active(high) +
    @dist.total_loss_active(high, rh)
  assert_true(
    (@dist.root_injection_active(high, rh) - balance_h).abs() <= 1.0e-9,
  )

  let zl = @model.cx(1.0e-6, 1.0e-6)
  let low = @dist.DistNet::make(
    [
      @dist.DistNode::make(1, @dist.Phasor::zero()),
      @dist.DistNode::make(2, @dist.Phasor::uniform(load)),
    ],
    [@dist.DistEdge::make(1, 2, @dist.z3_diag(zl, zl, zl))],
    1,
    v_root,
  )
  let rl = boundary_solve(low)
  let vl = rl.voltages()[1]
  assert_true((@model.cx_abs(vl.a()) - 1.0).abs() <= 1.0e-6)
  assert_true((@model.cx_abs(vl.b()) - 1.0).abs() <= 1.0e-6)
  assert_true((@model.cx_abs(vl.c()) - 1.0).abs() <= 1.0e-6)
  assert_true(@dist.total_loss_active(low, rl) < 1.0e-6)
}

///|
/// 多跳上游断相：根后第一条支路 a 相断开，下游 2/3/4 号节点的 a 相全部失电，
/// b/c 两相沿馈线正常供电；功率平衡只按导通两相成立。
test "upstream open phase propagates to every downstream node on that phase" {
  let z = @model.cx(0.01, 0.02)
  let z3 = @dist.z3_diag(z, z, z)
  let chain_load = @model.cx(0.05, 0.01)
  let edges : Array[@dist.DistEdge] = []
  edges.push(
    @dist.DistEdge::make(1, 2, z3).with_switch(
      @dist.Switch::closed().open_phase(0),
    ),
  )
  edges.push(@dist.DistEdge::make(2, 3, z3))
  edges.push(@dist.DistEdge::make(3, 4, z3))
  let net = @dist.DistNet::make(
    [
      @dist.DistNode::make(1, @dist.Phasor::zero()),
      @dist.DistNode::make(2, @dist.Phasor::uniform(chain_load)),
      @dist.DistNode::make(3, @dist.Phasor::uniform(chain_load)),
      @dist.DistNode::make(4, @dist.Phasor::uniform(chain_load)),
    ],
    edges,
    1,
    @dist.Phasor::balanced(1.0, 0.0),
  )
  let r = boundary_solve(net)
  for i in 1..<net.node_count() {
    assert_true(@model.cx_abs(r.voltages()[i].a()) == 0.0)
    assert_true(@model.cx_abs(r.voltages()[i].b()) > 0.9)
    assert_true(@model.cx_abs(r.voltages()[i].c()) > 0.9)
  }
  let loss = @dist.total_loss_active(net, r)
  let served = @dist.served_load_demand_active(net, r)
  assert_true(loss >= 0.0)
  assert_true(
    (@dist.root_injection_active(net, r) - served - loss).abs() <= 1.0e-9,
  )
}

///|
/// 基准工况预置两处开相（edge0 a 相、edge1 b 相）：扫描只对合闸相生成新场景，
/// 已断开的两相不重复出现；其余场景全部求解成功，且同时覆盖越限与失电两类。
test "multiple pre-open switches are skipped by the contingency scan" {
  let base = @dist.case_balanced()
  let edges : Array[@dist.DistEdge] = []
  for i in 0..<base.edge_count() {
    let e = base.edge_at(i)
    let sw = if i == 0 {
      e.sw().open_phase(0)
    } else if i == 1 {
      e.sw().open_phase(1)
    } else {
      e.sw()
    }
    edges.push(e.with_switch(sw))
  }
  let net = @dist.DistNet::make(
    base.nodes(),
    edges,
    base.root_id(),
    base.v_root(),
  )
  let rows = @dist.scan_single_phase_outages(net, 0.95, 1.05, 1.0e-10, 100).unwrap()
  // 3 条支路 × 3 相 − 2 个基准已断开相。
  assert_eq(rows.length(), base.edge_count() * 3 - 2)
  for row in rows {
    assert_false(row.edge_index() == 0 && row.phase() == 0)
    assert_false(row.edge_index() == 1 && row.phase() == 1)
    assert_true(row.converged())
    assert_true(row.error() is None)
  }
  let summary = @dist.summarize_phase_contingencies(rows)
  assert_eq(summary.rejected(), 0)
  assert_eq(summary.non_converged(), 0)
  assert_true(summary.de_energized() > 0)
  assert_true(summary.voltage_violation() > 0)
  assert_true(summary.unserved_active() >= 0.0)
}

///|
/// 变压器支路缺相算例：基准 b 相已断开，扫描只对 a/c 两相出场景；两条下游
/// 失电场景都被分级为失电，失供有功一致。
test "contingency scan behind an open-phase transformer skips the base open phase" {
  let net = @dist.case_tx_open_phase()
  let rows = @dist.scan_single_phase_outages(net, 0.95, 1.05, 1.0e-10, 100).unwrap()
  assert_eq(rows.length(), 2)
  for row in rows {
    assert_true(row.converged())
    assert_true(row.status() is @dist.DeEnergized)
    assert_eq(row.edge_index(), 0)
    assert_true(row.phase() != 1)
    assert_true((row.unserved_active().unwrap() - 0.08).abs() <= 1.0e-9)
  }
}

///|
/// 变压器 + OLTC + 缺相组合网：扫描覆盖线路、变压器支路与下游缺相支路；
/// 基准已断开的 edge2 b 相不重复出场景，全部场景求解成功。
test "contingency scan runs over the transformer OLTC open-phase feeder" {
  let net = @dist.case_tx_oltc_open()
  let rows = @dist.scan_single_phase_outages(net, 0.95, 1.05, 1.0e-10, 100).unwrap()
  assert_eq(rows.length(), net.edge_count() * 3 - 1)
  for row in rows {
    assert_true(row.converged())
    assert_true(row.error() is None)
    assert_false(row.edge_index() == 2 && row.phase() == 1)
  }
  let summary = @dist.summarize_phase_contingencies(rows)
  assert_eq(summary.rejected(), 0)
  assert_eq(summary.non_converged(), 0)
  assert_true(summary.de_energized() > 0)
}
