///|
/// 网络模型 JSON 读写与严格校验的端到端覆盖。
///
/// 覆盖：import → solve → export → re-import 往返一致；未知节点引用、重复编号、
/// 负/零阻抗、非法相编号、缺字段、单位不符、非有限值、非法 JSON 等失败路径；
/// 结果 JSON 的指标字段与功率平衡残差。所有数值口径为标幺值（p.u.）。
fn solve_or_fail(net : @dist.DistNet) -> @dist.SweepOk raise {
  match @dist.solve_validated(net, 1.0e-12, 100) {
    Ok(r) => r
    Err(e) => fail("valid network should solve: " + e.describe())
  }
}

///|
fn voltage_max_diff(a : Array[@dist.Phasor], b : Array[@dist.Phasor]) -> Double {
  let mut worst = 0.0
  for i in 0..<a.length() {
    worst = worst.max((@model.cx_abs(a[i].a()) - @model.cx_abs(b[i].a())).abs())
    worst = worst.max((@model.cx_abs(a[i].b()) - @model.cx_abs(b[i].b())).abs())
    worst = worst.max((@model.cx_abs(a[i].c()) - @model.cx_abs(b[i].c())).abs())
  }
  worst
}

// ---------- 测试用 JSON 构造辅助 ----------

///|
fn result_metrics(text : String) -> Map[String, @json.Json] raise {
  let doc = @json.parse(text) catch {
    e => fail("result json must parse: " + e.to_string())
  }
  let obj = match doc {
    @json.Json::Object(o) => o
    _ => fail("result must be an object")
  }
  match obj.get("metrics") {
    Some(@json.Json::Object(m)) => m
    _ => fail("metrics object missing")
  }
}

///|
fn metric(m : Map[String, @json.Json], key : String) -> Double raise {
  match m.get(key) {
    Some(@json.Json::Number(x, ..)) => x
    _ => fail("metric missing: " + key)
  }
}

///|
fn jmap(kv : Array[(String, @json.Json)]) -> Map[String, @json.Json] {
  let m : Map[String, @json.Json] = Map([])
  for pair in kv {
    m[pair.0] = pair.1
  }
  m
}

///|
fn power(p : Double, q : Double) -> @json.Json {
  @json.Json::object(
    jmap([("p", @json.Json::number(p)), ("q", @json.Json::number(q))]),
  )
}

///|
fn impedance(r : Double, x : Double) -> @json.Json {
  @json.Json::object(
    jmap([("r", @json.Json::number(r)), ("x", @json.Json::number(x))]),
  )
}

///|
fn diagonal_z(r : Double, x : Double) -> @json.Json {
  @json.Json::object(
    jmap([
      ("aa", impedance(r, x)),
      ("bb", impedance(r, x)),
      ("cc", impedance(r, x)),
      ("ab", impedance(0.0, 0.0)),
      ("ac", impedance(0.0, 0.0)),
      ("bc", impedance(0.0, 0.0)),
    ]),
  )
}

///|
fn node_json(id : Int32, load : @json.Json) -> @json.Json {
  @json.Json::object(
    jmap([("id", @json.Json::number(id.to_double())), ("load", load)]),
  )
}

///|
fn edge_json(from : Int32, to : Int32, z : @json.Json) -> @json.Json {
  @json.Json::object(
    jmap([
      ("from", @json.Json::number(from.to_double())),
      ("to", @json.Json::number(to.to_double())),
      ("z", z),
    ]),
  )
}

///|
fn balanced_load(a : @json.Json, b : @json.Json, c : @json.Json) -> @json.Json {
  @json.Json::object(jmap([("a", a), ("b", b), ("c", c)]))
}

///|
fn assemble(
  nodes : Array[@json.Json],
  edges : Array[@json.Json],
  root_id : Int32,
  units : @json.Json?,
) -> String {
  let root : Map[String, @json.Json] = Map([])
  root["root_id"] = @json.Json::number(root_id.to_double())
  root["nodes"] = @json.Json::array(nodes)
  root["edges"] = @json.Json::array(edges)
  match units {
    Some(u) => root["units"] = u
    None => ()
  }
  @json.Json::object(root).stringify()
}

// ---------- 往返一致性 ----------

///|
/// 两份 JSON 文档做语义比较：键集合、字符串、布尔值完全一致；数值在 `tol` 内一致。
///
/// 不能用序列化字符串做字节级相等：极坐标（mag, angle）重构相量时，模长会在
/// 浮点末位（1 ULP，例如 0.9999999999999999 与 0.9999999999999998）上产生
/// 跨平台/工具链差异（Windows 与 Linux 的 libm 舍入方向不同），拓扑与求解结果
/// 不受影响。功能正确性由节点/边计数、电压模长差与指标容差断言覆盖。
fn json_doc_close(a : @json.Json, b : @json.Json, tol : Double) -> Bool {
  match a {
    @json.Json::Number(x, ..) =>
      match b {
        @json.Json::Number(y, ..) => (x - y).abs() <= tol
        _ => false
      }
    @json.Json::String(x) =>
      match b {
        @json.Json::String(y) => x == y
        _ => false
      }
    @json.Json::True =>
      match b {
        @json.Json::True => true
        _ => false
      }
    @json.Json::False =>
      match b {
        @json.Json::False => true
        _ => false
      }
    @json.Json::Null =>
      match b {
        @json.Json::Null => true
        _ => false
      }
    @json.Json::Array(aa) =>
      match b {
        @json.Json::Array(bb) =>
          if aa.length() != bb.length() {
            false
          } else {
            let mut ok = true
            for i in 0..<aa.length() {
              if !json_doc_close(aa[i], bb[i], tol) {
                ok = false
              }
            }
            ok
          }
        _ => false
      }
    @json.Json::Object(oa) =>
      match b {
        @json.Json::Object(ob) =>
          if oa.length() != ob.length() {
            false
          } else {
            let mut ok = true
            for k in oa.keys() {
              match ob.get(k) {
                Some(v) => if !json_doc_close(oa[k], v, tol) { ok = false }
                None => ok = false
              }
            }
            ok
          }
        _ => false
      }
  }
}

///|
/// 网络导出 → 读入 → 再次导出往返一致；两次求解的电压模长差不超过 1e-9 p.u.。
test "json round trip preserves topology, determinism and solved voltages" {
  for
    net in [
      @dist.case_balanced(),
      @dist.case_with_transformer(),
      @dist.case_tx_oltc_open(),
    ] {
    let json1 = @dist.dist_net_to_json(net)
    let reimport = match @dist.dist_net_from_json(json1) {
      Ok(n) => n
      Err(e) => fail("round-trip network must parse: " + e)
    }
    assert_true(reimport.node_count() == net.node_count())
    assert_true(reimport.edge_count() == net.edge_count())

    let r1 = solve_or_fail(net)
    let r2 = solve_or_fail(reimport)
    assert_true(voltage_max_diff(r1.voltages(), r2.voltages()) <= 1.0e-9)

    let json2 = @dist.dist_net_to_json(reimport)
    // 文本字节相等不跨平台成立（见 json_doc_close 注释的 1 ULP 说明），按语义在
    // 1e-12 p.u. 容差内比较两份文档。
    let doc1 = @json.parse(json1) catch {
      e => fail("exported json must parse: " + e.to_string())
    }
    let doc2 = @json.parse(json2) catch {
      e => fail("re-exported json must parse: " + e.to_string())
    }
    assert_true(json_doc_close(doc1, doc2, 1.0e-12))

    let res1 = @dist.power_flow_result_to_json(net, r1)
    let res2 = @dist.power_flow_result_to_json(reimport, r2)
    // 结果指标在 1e-12 p.u. 内一致；逐相电压模长差已由 voltage_max_diff 覆盖。
    let m1 = result_metrics(res1)
    let m2 = result_metrics(res2)
    for
      key in [
        "demand_active_pu", "loss_active_pu", "root_injection_active_pu", "balance_residual_active_pu",
      ] {
      assert_true((metric(m1, key) - metric(m2, key)).abs() <= 1.0e-12)
    }
  }
}

// ---------- 失败路径 ----------

///|
fn expect_reject(input : String, tag : String) -> Unit raise {
  match @dist.dist_net_from_json(input) {
    Ok(_) => fail("invalid input should be rejected: " + tag)
    Err(_) => ()
  }
}

///|
/// 基准样例本身必须能通过校验读入并收敛。
test "valid two-node feeder parses and solves" {
  let nodes = [
    node_json(
      1,
      balanced_load(power(0.0, 0.0), power(0.0, 0.0), power(0.0, 0.0)),
    ),
    node_json(
      2,
      balanced_load(power(0.05, 0.01), power(0.05, 0.01), power(0.05, 0.01)),
    ),
  ]
  let edges = [edge_json(1, 2, diagonal_z(0.01, 0.02))]
  let net = match @dist.dist_net_from_json(assemble(nodes, edges, 1, None)) {
    Ok(n) => n
    Err(e) => fail("base valid sample must parse: " + e)
  }
  let r = solve_or_fail(net)
  assert_true(r.iter() > 0)
  assert_true(r.max_dv() <= 1.0e-9)
}

///|
/// 各类非法输入必须走 Err 失败路径，而不是 abort 或被静默接受。
test "invalid inputs are rejected with structured errors" {
  let zero_load = balanced_load(
    power(0.0, 0.0),
    power(0.0, 0.0),
    power(0.0, 0.0),
  )
  let load2 = balanced_load(
    power(0.05, 0.01),
    power(0.05, 0.01),
    power(0.05, 0.01),
  )

  // 未知节点引用：支路端点 99 不存在。
  expect_reject(
    assemble(
      [node_json(1, zero_load), node_json(2, load2)],
      [edge_json(1, 99, diagonal_z(0.01, 0.02))],
      1,
      None,
    ),
    "unknown endpoint",
  )

  // 重复节点编号。
  expect_reject(
    assemble(
      [node_json(1, zero_load), node_json(1, load2)],
      [edge_json(1, 1, diagonal_z(0.01, 0.02))],
      1,
      None,
    ),
    "duplicate node id",
  )

  // 负电阻。
  let neg_z = @json.Json::object(
    jmap([
      ("aa", impedance(-0.01, 0.02)),
      ("bb", impedance(0.01, 0.02)),
      ("cc", impedance(0.01, 0.02)),
      ("ab", impedance(0.0, 0.0)),
      ("ac", impedance(0.0, 0.0)),
      ("bc", impedance(0.0, 0.0)),
    ]),
  )
  expect_reject(
    assemble(
      [node_json(1, zero_load), node_json(2, load2)],
      [edge_json(1, 2, neg_z)],
      1,
      None,
    ),
    "negative resistance",
  )

  // 全零自阻抗。
  let zero_z = @json.Json::object(
    jmap([
      ("aa", impedance(0.0, 0.0)),
      ("bb", impedance(0.0, 0.0)),
      ("cc", impedance(0.0, 0.0)),
    ]),
  )
  expect_reject(
    assemble(
      [node_json(1, zero_load), node_json(2, load2)],
      [edge_json(1, 2, zero_z)],
      1,
      None,
    ),
    "zero self impedance",
  )

  // 非法相编号 d。
  let illegal_load = @json.Json::object(jmap([("d", power(0.05, 0.01))]))
  expect_reject(
    assemble(
      [node_json(1, zero_load), node_json(2, illegal_load)],
      [edge_json(1, 2, diagonal_z(0.01, 0.02))],
      1,
      None,
    ),
    "illegal phase key",
  )

  // 缺字段：没有 root_id（assemble 去掉 root 键）。
  let no_root : Map[String, @json.Json] = Map([])
  no_root["nodes"] = @json.Json::array([
    node_json(1, zero_load),
    node_json(2, load2),
  ])
  no_root["edges"] = @json.Json::array([edge_json(1, 2, diagonal_z(0.01, 0.02))])
  expect_reject(@json.Json::object(no_root).stringify(), "missing root_id")

  // 单位不符：功率声明为 kW，本模块不做单位换算。
  let units = @json.Json::object(
    jmap([
      ("power", @json.Json::string("kW")),
      ("voltage", @json.Json::string("pu")),
    ]),
  )
  expect_reject(
    assemble(
      [node_json(1, zero_load), node_json(2, load2)],
      [edge_json(1, 2, diagonal_z(0.01, 0.02))],
      1,
      Some(units),
    ),
    "non-pu unit",
  )

  // 非有限数：超出 Double 有限范围的指数（解析成 Inf 或解析失败，两种都必须是 Err）。
  let inf_z = @json.Json::object(
    jmap([
      ("aa", impedance(1.0e400, 0.02)),
      ("bb", impedance(0.01, 0.02)),
      ("cc", impedance(0.01, 0.02)),
    ]),
  )
  expect_reject(
    assemble(
      [node_json(1, zero_load), node_json(2, load2)],
      [edge_json(1, 2, inf_z)],
      1,
      None,
    ),
    "non-finite impedance",
  )

  // 非法 JSON 语法。
  expect_reject("{ this is not json", "malformed json")
}

///|
/// 结果 JSON 包含迭代数、最大偏差与四项功率指标；平衡残差不超过 1e-9 p.u.。
test "result json exports metrics with small power balance residual" {
  let net = @dist.case_balanced()
  let r = solve_or_fail(net)
  let text = @dist.power_flow_result_to_json(net, r)
  let doc = @json.parse(text) catch {
    e => fail("result json must parse: " + e.to_string())
  }
  let obj = match doc {
    @json.Json::Object(o) => o
    _ => fail("result must be an object")
  }
  let metrics = match obj.get("metrics") {
    Some(@json.Json::Object(m)) => m
    _ => fail("metrics object missing")
  }
  let residual = match metrics.get("balance_residual_active_pu") {
    Some(@json.Json::Number(x, ..)) => x
    _ => fail("balance residual missing")
  }
  assert_true(residual.abs() <= 1.0e-9)
  match metrics.get("demand_active_pu") {
    Some(@json.Json::Number(_, ..)) => ()
    _ => fail("demand metric missing")
  }
  match metrics.get("loss_active_pu") {
    Some(@json.Json::Number(_, ..)) => ()
    _ => fail("loss metric missing")
  }
  match metrics.get("root_injection_active_pu") {
    Some(@json.Json::Number(_, ..)) => ()
    _ => fail("injection metric missing")
  }
}

///|
fn admittance(g : Double, b : Double) -> @json.Json {
  @json.Json::object(
    jmap([("g", @json.Json::number(g)), ("b", @json.Json::number(b))]),
  )
}

///|
/// 3x3 相间并联导纳矩阵（含互导纳非零项）经 JSON 写出→读回逐项相等，
/// 再次导出语义一致、求解电压不变；无充电变体不写 `shunt_matrix` 键。
test "json round trip preserves 3x3 shunt admittance matrix with mutual terms" {
  let z = @model.cx(0.01, 0.02)
  let z3 = @dist.z3_diag(z, z, z)
  let y_diag = @dist.phasor(
    @model.cx(0.001, 0.004),
    @model.cx(0.0, 0.0),
    @model.cx(0.0, 0.0),
  )
  let load = @dist.phasor(
    @model.cx(0.05, 0.01),
    @model.cx(0.04, 0.02),
    @model.cx(0.03, 0.005),
  )
  let ymat = @dist.y3_symmetric(
    @model.cx(0.0, 0.002),
    @model.cx(0.0, 0.003),
    @model.cx(0.0, 0.004),
    @model.cx(0.0, -0.0005),
    @model.cx(0.0, 0.0002),
    @model.cx(0.0, 0.0007),
  )
  let net = @dist.DistNet::make(
    [
      @dist.DistNode::make(1, @dist.Phasor::zero()),
      @dist.DistNode::make_with_shunt_matrix(2, load, y_diag, ymat),
    ],
    [@dist.DistEdge::make(1, 2, z3)],
    1,
    @dist.Phasor::balanced(1.0, 0.0),
  )
  let json1 = @dist.dist_net_to_json(net)
  assert_true(json1.contains("\"shunt_matrix\""))
  let re = match @dist.dist_net_from_json(json1) {
    Ok(n) => n
    Err(e) => fail("network with shunt_matrix must parse: " + e)
  }
  // 根节点没有矩阵：读回为零矩阵，且旧字段（shunt 相量、load_delta）不受影响。
  assert_true(re.node_at(0).shunt_admittance_matrix().is_zero())
  let m = re.node_at(1).shunt_admittance_matrix()
  let check = fn(
    tag : String,
    want : @model.Cx,
    got : @model.Cx,
  ) -> Unit raise {
    if @model.cx_abs(@model.cx_sub(want, got)) > 1.0e-15 {
      fail(tag + ": matrix entry changed across JSON round trip")
    }
  }
  check("aa", ymat.aa(), m.aa())
  check("bb", ymat.bb(), m.bb())
  check("cc", ymat.cc(), m.cc())
  check("ab", ymat.ab(), m.ab())
  check("ac", ymat.ac(), m.ac())
  check("bc", ymat.bc(), m.bc())
  // 互导纳项确实非零（不是只往返了对角线）。
  assert_true(@model.cx_abs(m.ab()) > 1.0e-7)
  assert_true(m.ab().im() < 0.0)
  // 逐相 shunt 与负荷也保持不变。
  let yd = re.node_at(1).shunt_admittance()
  assert_true(@model.cx_abs(@model.cx_sub(yd.a(), y_diag.a())) <= 1.0e-15)
  let s = re.node_at(1).s()
  assert_true(@model.cx_abs(@model.cx_sub(s.a(), load.a())) <= 1.0e-15)
  // 求解结果一致，再次导出语义一致。
  let r1 = solve_or_fail(net)
  let r2 = solve_or_fail(re)
  assert_true(voltage_max_diff(r1.voltages(), r2.voltages()) <= 1.0e-9)
  let json2 = @dist.dist_net_to_json(re)
  let doc1 = @json.parse(json1) catch { e => fail(e.to_string()) }
  let doc2 = @json.parse(json2) catch { e => fail(e.to_string()) }
  assert_true(json_doc_close(doc1, doc2, 1.0e-12))

  // 生成算例的 l115 充电矩阵（含互容负虚部）同样往返保真。
  let subset = @dist.case_ieee123_subset()
  let subset_re = match
    @dist.dist_net_from_json(@dist.dist_net_to_json(subset)) {
    Ok(n) => n
    Err(e) => fail("ieee123 subset json must parse: " + e)
  }
  let ms = subset.node_at(2).shunt_admittance_matrix()
  let mr = subset_re.node_at(2).shunt_admittance_matrix()
  for
    pair in [
      ("subset.aa", ms.aa(), mr.aa()),
      ("subset.bb", ms.bb(), mr.bb()),
      ("subset.cc", ms.cc(), mr.cc()),
      ("subset.ab", ms.ab(), mr.ab()),
      ("subset.ac", ms.ac(), mr.ac()),
      ("subset.bc", ms.bc(), mr.bc()),
    ] {
    assert_true(@model.cx_abs(@model.cx_sub(pair.1, pair.2)) <= 1.0e-15)
  }
  // 无充电变体的矩阵为零：导出时不写 `shunt_matrix` 键，旧档形状不变。
  let plain_json = @dist.dist_net_to_json(
    @dist.case_ieee123_subset_no_charging(),
  )
  assert_true(!plain_json.contains("\"shunt_matrix\""))
}

///|
/// 旧 JSON（没有 `shunt_matrix` 键）继续可读且缺省零矩阵、行为不变；
/// 非法矩阵（未知键 / 非数字 / 非有限值）走 Err。
test "legacy json without shunt_matrix reads zero matrix and bad matrix is rejected" {
  let zero_load = balanced_load(
    power(0.0, 0.0),
    power(0.0, 0.0),
    power(0.0, 0.0),
  )
  let load2 = balanced_load(
    power(0.05, 0.01),
    power(0.05, 0.01),
    power(0.05, 0.01),
  )
  let legacy = assemble(
    [node_json(1, zero_load), node_json(2, load2)],
    [edge_json(1, 2, diagonal_z(0.01, 0.02))],
    1,
    None,
  )
  let net = match @dist.dist_net_from_json(legacy) {
    Ok(n) => n
    Err(e) => fail("legacy json must parse: " + e)
  }
  assert_true(net.node_at(0).shunt_admittance_matrix().is_zero())
  assert_true(net.node_at(1).shunt_admittance_matrix().is_zero())
  let r = solve_or_fail(net)
  assert_true(r.iter() > 0)
  assert_true(r.max_dv() <= 1.0e-9)

  // 非法的 shunt_matrix：未知键、缺 g/b 的相量、非有限数都必须拒绝。
  let bad_key = @json.Json::object(
    jmap([("aa", admittance(0.0, 0.001)), ("zz", admittance(0.0, 0.0))]),
  )
  let bad_shape = @json.Json::object(jmap([("a", admittance(0.0, 0.001))]))
  let bad_number = @json.Json::object(jmap([("aa", impedance(0.0, 1.0))]))
  let inf_matrix = @json.Json::object(jmap([("ab", admittance(1.0e400, 0.0))]))
  for
    pair in [
      ("unknown matrix key", bad_key),
      ("wrong element key", bad_shape),
      ("non g/b subkey", bad_number),
      ("non-finite matrix entry", inf_matrix),
    ] {
    let node_bad = @json.Json::object(
      jmap([
        ("id", @json.Json::number(2.0)),
        ("load", load2),
        ("shunt_matrix", pair.1),
      ]),
    )
    expect_reject(
      assemble(
        [node_json(1, zero_load), node_bad],
        [edge_json(1, 2, diagonal_z(0.01, 0.02))],
        1,
        None,
      ),
      pair.0,
    )
  }
}
