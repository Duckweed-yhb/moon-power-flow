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
