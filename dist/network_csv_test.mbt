///|
/// CSV 网络输入的端到端覆盖：与 JSON 共用同一套校验与失败路径。
///
/// 覆盖：合法馈线解析并收敛；CSV → 求解 → 结果 JSON；CSV 导出 JSON 后再次
/// 读入的拓扑 / 电压一致；未知节点、重复编号、负电阻、全零自阻抗、缺分节、
/// 列数不符、非数值、非有限值、非法布尔等失败路径一律返回 Err。数值口径
/// 为标幺值（p.u.）。

///|
fn csv_text(lines : Array[String]) -> String {
  lines.join("\n")
}

///|
fn base_lines() -> Array[String] {
  [
    "[meta]", "root_id,vroot_mag,vroot_angle", "1,1.0,0.0", "[nodes]", "id,pa,pb,pc,qa,qb,qc",
    "1,0,0,0,0,0,0", "2,0.05,0.05,0.05,0.01,0.01,0.01", "[edges]", "from,to,ra,xa,rb,xb,rc,xc,rab,xab,rac,xac,rbc,xbc,tx_ratio,shift_deg,sw_a,sw_b,sw_c",
    "1,2,0.01,0.02,0.01,0.02,0.01,0.02,0,0,0,0,0,0,,,true,true,true",
  ]
}

///|
fn expect_csv_reject(input : String, tag : String) -> Unit raise {
  match @dist.dist_net_from_csv(input) {
    Ok(_) => fail("invalid csv should be rejected: " + tag)
    Err(_) => ()
  }
}

// ---------- 合法输入与往返 ----------

///|
/// 合法两节点馈线经 CSV 读入并收敛；迭代数为正，收敛偏差不超过 1e-9 p.u.。
test "csv valid feeder parses and solves" {
  let net = match @dist.dist_net_from_csv(csv_text(base_lines())) {
    Ok(n) => n
    Err(e) => fail("base csv feeder must parse: " + e)
  }
  let r = solve_or_fail(net)
  assert_true(r.iter() > 0)
  assert_true(r.max_dv() <= 1.0e-9)
}

///|
/// CSV 读入 → 导出 JSON → 再次读入：节点 / 支路数一致，两次求解电压模长差
/// 不超过 1e-9 p.u.；结果 JSON 的功率指标在 1e-12 p.u. 内一致。
test "csv to json reimport round trip preserves topology and voltages" {
  let csv_net = match @dist.dist_net_from_csv(csv_text(base_lines())) {
    Ok(n) => n
    Err(e) => fail("base csv feeder must parse: " + e)
  }
  let json_text = @dist.dist_net_to_json(csv_net)
  let reimport = match @dist.dist_net_from_json(json_text) {
    Ok(n) => n
    Err(e) => fail("json reimport must parse: " + e)
  }
  assert_true(reimport.node_count() == csv_net.node_count())
  assert_true(reimport.edge_count() == csv_net.edge_count())

  let r1 = solve_or_fail(csv_net)
  let r2 = solve_or_fail(reimport)
  assert_true(voltage_max_diff(r1.voltages(), r2.voltages()) <= 1.0e-9)

  let res1 = @dist.power_flow_result_to_json(csv_net, r1)
  let res2 = @dist.power_flow_result_to_json(reimport, r2)
  let m1 = result_metrics(res1)
  let m2 = result_metrics(res2)
  for
    key in [
      "demand_active_pu", "loss_active_pu", "root_injection_active_pu", "balance_residual_active_pu",
    ] {
    assert_true((metric(m1, key) - metric(m2, key)).abs() <= 1.0e-12)
  }
}

///|
/// 带变压器变比的支路经 CSV 读入：tx_ratio 非空即构造变压器支路并收敛。
test "csv transformer edge parses and solves" {
  let lines = [
    "[meta]", "root_id,vroot_mag,vroot_angle", "1,1.0,0.0", "[nodes]", "id,pa,pb,pc,qa,qb,qc",
    "1,0,0,0,0,0,0", "2,0.05,0.05,0.05,0.01,0.01,0.01", "[edges]", "from,to,ra,xa,rb,xb,rc,xc,rab,xab,rac,xac,rbc,xbc,tx_ratio,shift_deg,sw_a,sw_b,sw_c",
    "1,2,0.01,0.02,0.01,0.02,0.01,0.02,0,0,0,0,0,0,1.05,0,true,true,true",
  ]
  let net = match @dist.dist_net_from_csv(csv_text(lines)) {
    Ok(n) => n
    Err(e) => fail("csv transformer feeder must parse: " + e)
  }
  let edge = net.edge_at(0)
  assert_true(edge.tx().enabled())
  assert_true((edge.tx().ratio() - 1.05).abs() <= 1.0e-12)
  let _ = solve_or_fail(net)
}

// ---------- 失败路径 ----------

///|
/// 各类非法 CSV 必须走 Err 失败路径，与 JSON 输入共用同一套语义校验。
test "csv invalid inputs are rejected with structured errors" {
  // 未知节点引用：支路端点 99 不存在。
  let unknown = csv_text(base_lines()).replace_all(
    old="1,2,0.01",
    new="1,99,0.01",
  )
  expect_csv_reject(unknown, "unknown endpoint")

  // 重复节点编号。
  let dup = csv_text(base_lines()).replace_all(
    old="2,0.05,0.05,0.05,0.01,0.01,0.01",
    new="1,0.05,0.05,0.05,0.01,0.01,0.01",
  )
  expect_csv_reject(dup, "duplicate node id")

  // 负电阻。
  let neg = csv_text(base_lines()).replace_all(
    old="1,2,0.01,0.02",
    new="1,2,-0.01,0.02",
  )
  expect_csv_reject(neg, "negative resistance")

  // 全零自阻抗。
  let zero_z = [
    "[meta]", "root_id,vroot_mag,vroot_angle", "1,1.0,0.0", "[nodes]", "id,pa,pb,pc,qa,qb,qc",
    "1,0,0,0,0,0,0", "2,0.05,0.05,0.05,0.01,0.01,0.01", "[edges]", "from,to,ra,xa,rb,xb,rc,xc,rab,xab,rac,xac,rbc,xbc,tx_ratio,shift_deg,sw_a,sw_b,sw_c",
    "1,2,0,0,0,0,0,0,0,0,0,0,0,0,,,true,true,true",
  ]
  expect_csv_reject(csv_text(zero_z), "zero self impedance")

  // 缺 edges 分节。
  let no_edges = [
    "[meta]", "root_id,vroot_mag,vroot_angle", "1,1.0,0.0", "[nodes]", "id,pa,pb,pc,qa,qb,qc",
    "1,0,0,0,0,0,0", "2,0.05,0.05,0.05,0.01,0.01,0.01",
  ]
  expect_csv_reject(csv_text(no_edges), "missing edges section")

  // 列数不符：支路行少一列。
  let short_row = csv_text(base_lines()).replace_all(
    old="1,2,0.01,0.02,0.01,0.02,0.01,0.02,0,0,0,0,0,0,,,true,true,true",
    new="1,2,0.01,0.02,0.01,0.02,0.01,0.02,0,0,0,0,0,0,,,true,true",
  )
  expect_csv_reject(short_row, "column count mismatch")

  // 非数值单元格。
  let nonnum = csv_text(base_lines()).replace_all(
    old="2,0.05,0.05,0.05,0.01,0.01,0.01",
    new="2,abc,0.05,0.05,0.01,0.01,0.01",
  )
  expect_csv_reject(nonnum, "non-numeric cell")

  // 非有限值：超出 Double 有限范围的指数（Inf 或解析失败，两种都必须是 Err）。
  let inf = csv_text(base_lines()).replace_all(
    old="1,2,0.01,0.02",
    new="1,2,1.0e400,0.02",
  )
  expect_csv_reject(inf, "non-finite impedance")

  // 非法布尔值。
  let bad_bool = csv_text(base_lines()).replace_all(
    old="true,true,true",
    new="maybe,true,true",
  )
  expect_csv_reject(bad_bool, "illegal boolean")

  // 表头列名不符。
  let bad_header = csv_text(base_lines()).replace_all(
    old="id,pa,pb,pc,qa,qb,qc",
    new="id,p1,p2,p3,q1,q2,q3",
  )
  expect_csv_reject(bad_header, "header mismatch")
}

// ---------- 并联导纳 / 三角负荷的 CSV 往返（逐字段相等，不给容差） ----------

///|
fn expect_cx_exact(
  tag : String,
  want : @model.Cx,
  got : @model.Cx,
) -> Unit raise {
  if want.re() != got.re() || want.im() != got.im() {
    fail(
      tag +
      ": expected re=" +
      want.re().to_string() +
      " im=" +
      want.im().to_string() +
      ", got re=" +
      got.re().to_string() +
      " im=" +
      got.im().to_string(),
    )
  }
}

///|
fn expect_phasor_exact(
  tag : String,
  want : @dist.Phasor,
  got : @dist.Phasor,
) -> Unit raise {
  expect_cx_exact(tag + ".a", want.a(), got.a())
  expect_cx_exact(tag + ".b", want.b(), got.b())
  expect_cx_exact(tag + ".c", want.c(), got.c())
}

///|
fn expect_z3_exact(tag : String, want : @dist.Z3, got : @dist.Z3) -> Unit raise {
  expect_cx_exact(tag + ".aa", want.aa, got.aa)
  expect_cx_exact(tag + ".bb", want.bb, got.bb)
  expect_cx_exact(tag + ".cc", want.cc, got.cc)
  expect_cx_exact(tag + ".ab", want.ab, got.ab)
  expect_cx_exact(tag + ".ac", want.ac, got.ac)
  expect_cx_exact(tag + ".bc", want.bc, got.bc)
}

///|
/// CSV 往返零损失：xm1 跨基准三角剖面同时带并联电容（`y_shunt`）、三角支路
/// 功率（`s_delta`）与变压器支路，导出再导入后逐字段断言相等——不是「近似
/// 相等」，是 `==`。这是本轮补上的缺口：导出端此前没有 `[nodes]` 的并联导纳
/// 与三角负荷列，往返会把它们静默丢成零。
test "csv round trip preserves shunt, delta and transformer fields exactly" {
  let net = @dist.case_ieee13_xfm1_delta_profile()
  let csv = @dist.dist_net_to_csv(net)
  // 新列确实写出来了，否则下面的逐字段相等可能只是「两边都是零」。
  assert_true(csv.contains("id,pa,pb,pc,qa,qb,qc,ga,gb,gc,ba,bb,bc"))
  assert_true(csv.contains("dab_p,dab_q,dbc_p,dbc_q,dca_p,dca_q"))

  let back = match @dist.dist_net_from_csv(csv) {
    Ok(n) => n
    Err(e) => fail("exported csv must parse back: " + e)
  }
  assert_true(back.root_id() == net.root_id())
  assert_true(back.node_count() == net.node_count())
  assert_true(back.edge_count() == net.edge_count())
  expect_cx_exact("v_root.a", net.v_root().a(), back.v_root().a())

  let mut shunt_phases = 0
  let mut delta_branches = 0
  for i in 0..<net.node_count() {
    let a = net.node_at(i)
    let b = back.node_at(i)
    assert_true(a.id() == b.id())
    expect_phasor_exact("node " + a.id().to_string() + ".load", a.s(), b.s())
    expect_phasor_exact(
      "node " + a.id().to_string() + ".shunt",
      a.shunt_admittance(),
      b.shunt_admittance(),
    )
    expect_phasor_exact(
      "node " + a.id().to_string() + ".delta",
      a.delta_branch_power(),
      b.delta_branch_power(),
    )
    for
      z in [
        a.shunt_admittance().a(),
        a.shunt_admittance().b(),
        a.shunt_admittance().c(),
      ] {
      if z.re() != 0.0 || z.im() != 0.0 {
        shunt_phases += 1
      }
    }
    for z in [a.delta_branch_power().a(), a.delta_branch_power().b()] {
      if z.re() != 0.0 || z.im() != 0.0 {
        delta_branches += 1
      }
    }
  }
  // 断言这条剖面真的带这两类元件，否则上面的相等没有意义。
  assert_true(shunt_phases >= 3)
  assert_true(delta_branches >= 2)

  for k in 0..<net.edge_count() {
    let a = net.edge_at(k)
    let b = back.edge_at(k)
    assert_true(a.from_id() == b.from_id())
    assert_true(a.to_id() == b.to_id())
    assert_true(a.sw().a() == b.sw().a())
    assert_true(a.sw().b() == b.sw().b())
    assert_true(a.sw().c() == b.sw().c())
    assert_true(a.tx().enabled() == b.tx().enabled())
    if a.tx().enabled() {
      assert_true(a.tx().ratio() == b.tx().ratio())
      assert_true(a.tx().phase_shift_deg() == b.tx().phase_shift_deg())
      expect_z3_exact("edge " + k.to_string() + ".tx.z", a.tx().z(), b.tx().z())
    } else {
      expect_z3_exact("edge " + k.to_string() + ".z", a.z(), b.z())
    }
  }

  // 端到端：同一份输入解两次，电压逐位相等（零损失的直接证据）。
  let r1 = solve_or_fail(net)
  let r2 = solve_or_fail(back)
  for i in 0..<net.node_count() {
    expect_phasor_exact(
      "solved node " + i.to_string(),
      r1.voltages()[i],
      r2.voltages()[i],
    )
  }
}

///|
/// 旧 7 列 `[nodes]` 表头继续可用：并联导纳与三角负荷按零读入。
test "legacy seven column node header still parses" {
  let net = match @dist.dist_net_from_csv(csv_text(base_lines())) {
    Ok(n) => n
    Err(e) => fail("legacy node header must still parse: " + e)
  }
  for i in 0..<net.node_count() {
    let y = net.node_at(i).shunt_admittance()
    assert_true(y.a().re() == 0.0 && y.a().im() == 0.0)
    assert_true(y.c().re() == 0.0 && y.c().im() == 0.0)
    let d = net.node_at(i).delta_branch_power()
    assert_true(d.a().re() == 0.0 && d.a().im() == 0.0)
  }
}

///|
/// 逐相变比的 JSON / CSV 往返：分相独立调压后，变压器三相可能停在不同的变比上，
/// 导出再导入不能把它压回一个标量。两个通道都断言逐字段相等。
test "per-phase transformer ratios survive json and csv round trips" {
  let z = @model.cx(0.01, 0.02)
  let z3 = @dist.z3_diag(z, z, z)
  let tx = match @dist.TxSpec::new(1.0, z3) {
    Ok(t) => t
    Err(e) => fail(e)
  }
  let ratios = @dist.phasor(
    @model.cx(1.02, 0.0),
    @model.cx(1.04, 0.0),
    @model.cx(1.01, 0.0),
  )
  let net = @dist.DistNet::make(
    [
      @dist.DistNode::make(1, @dist.Phasor::zero()),
      @dist.DistNode::make(2, @dist.Phasor::uniform(@model.cx(0.1, 0.03))),
    ],
    [@dist.DistEdge::make_tx(1, 2, tx).with_phase_ratios(ratios)],
    1,
    @dist.Phasor::balanced(1.0, 0.0),
  )

  let json = @dist.dist_net_to_json(net)
  assert_true(json.contains("ratio_phase"))
  let from_json = match @dist.dist_net_from_json(json) {
    Ok(n) => n
    Err(e) => fail("json with ratio_phase must parse: " + e)
  }
  let csv = @dist.dist_net_to_csv(net)
  assert_true(csv.contains("tx_ratio_b,tx_ratio_c"))
  let from_csv = match @dist.dist_net_from_csv(csv) {
    Ok(n) => n
    Err(e) => fail("csv with tx_ratio_b/c must parse: " + e)
  }
  for back in [from_json, from_csv] {
    match back.edge_at(0).tx().phase_ratio() {
      Some(r) => {
        assert_eq(r.a().re(), 1.02)
        assert_eq(r.b().re(), 1.04)
        assert_eq(r.c().re(), 1.01)
      }
      None => fail("per-phase ratios were dropped on the round trip")
    }
  }
  // 标量口径的旧档/旧 CSV 仍然只有 ratio，没有逐相键。
  let scalar = @dist.DistNet::make(
    [
      @dist.DistNode::make(1, @dist.Phasor::zero()),
      @dist.DistNode::make(2, @dist.Phasor::uniform(@model.cx(0.1, 0.03))),
    ],
    [@dist.DistEdge::make_tx(1, 2, tx)],
    1,
    @dist.Phasor::balanced(1.0, 0.0),
  )
  assert_true(!@dist.dist_net_to_json(scalar).contains("ratio_phase"))
}

///|
/// CSV 21 列的向后兼容：旧 19 列 `[edges]` 文件仍可读（逐相变比按标量处理），
/// 新导出的表头是 21 列，两者往返都逐字段相等。
test "csv edge header accepts legacy 19 columns and exports 21" {
  // 旧 19 列表头（0.3.0 之前写的文件）
  let legacy = [
    "[meta]", "root_id,vroot_mag,vroot_angle", "1,1.0,0.0", "[nodes]", "id,pa,pb,pc,qa,qb,qc",
    "1,0,0,0,0,0,0", "2,0.05,0.05,0.05,0.01,0.01,0.01", "[edges]", "from,to,ra,xa,rb,xb,rc,xc,rab,xab,rac,xac,rbc,xbc,tx_ratio,shift_deg,sw_a,sw_b,sw_c",
    "1,2,0.01,0.02,0.01,0.02,0.01,0.02,0,0,0,0,0,0,1.02,0,true,true,true",
  ].join("\n")
  let net = match @dist.dist_net_from_csv(legacy) {
    Ok(n) => n
    Err(e) => fail("legacy 19-column edge header must still parse: " + e)
  }
  // 只有标量变比，没有逐相值
  assert_eq(net.edge_at(0).tx().ratio(), 1.02)
  assert_true(net.edge_at(0).tx().phase_ratio() is None)

  // 新导出的表头是 21 列
  let modern = @dist.dist_net_to_csv(net)
  assert_true(modern.contains("sw_c,tx_ratio_b,tx_ratio_c"))
  // 标量口径不写 b/c，留空
  assert_true(modern.contains(",true,true,true,,\n"))
  let back = match @dist.dist_net_from_csv(modern) {
    Ok(n) => n
    Err(e) => fail("21-column csv must parse back: " + e)
  }
  assert_eq(back.edge_at(0).tx().ratio(), net.edge_at(0).tx().ratio())
  assert_true(back.edge_at(0).tx().phase_ratio() is None)
}
