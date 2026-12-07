///|
/// 结果 CSV 导出的往返覆盖：CSV 回读值与结果 JSON 逐字段在容差内一致；引号包裹
/// 的单元格必须被拒绝。数值口径为标幺值（p.u.），相角为弧度。

///|
fn result_doc(text : String) -> @json.Json raise {
  @json.parse(text) catch {
    e => fail("result json must parse: " + e.to_string())
  }
}

///|
fn doc_object(j : @json.Json) -> Map[String, @json.Json] raise {
  match j {
    @json.Json::Object(o) => o
    _ => fail("expected object")
  }
}

///|
fn doc_array(j : @json.Json) -> Array[@json.Json] raise {
  match j {
    @json.Json::Array(a) => a
    _ => fail("expected array")
  }
}

///|
fn doc_number(j : @json.Json) -> Double raise {
  match j {
    @json.Json::Number(x, ..) => x
    _ => fail("expected number")
  }
}

///|
/// 结果 CSV 导出 → 回读：迭代数、最大偏差、四项指标、逐相电压 / 电流模角与结果
/// JSON 在 1e-12 p.u.（相角 1e-12 rad）内一致；节点 / 支路顺序与编号对齐。
test "result csv round trip matches result json within tolerance" {
  let net = @dist.case_balanced()
  let solved = solve_or_fail(net)
  let json_text = @dist.power_flow_result_to_json(net, solved)
  let csv_text = @dist.power_flow_result_to_csv(net, solved)

  let parsed = match @dist.power_flow_result_from_csv(csv_text) {
    Ok(p) => p
    Err(e) => fail("result csv must parse: " + e)
  }

  let doc = result_doc(json_text)
  assert_true(parsed.schema() == "moon-power-flow/result/1")
  assert_true(parsed.iterations() == solved.iter())
  assert_true(
    (parsed.max_dv() - doc_number(doc_object(doc).get("max_dv_pu").unwrap())).abs() <=
    1.0e-12,
  )

  // 指标四项按名对齐。
  let json_metrics = doc_object(doc_object(doc).get("metrics").unwrap())
  for
    key in [
      "demand_active_pu", "loss_active_pu", "root_injection_active_pu", "balance_residual_active_pu",
    ] {
    let jv = doc_number(json_metrics.get(key).unwrap())
    let cv = parsed.metrics()[key]
    assert_true((jv - cv).abs() <= 1.0e-12)
  }

  // 节点电压：CSV 六列顺序 a_mag, a_angle, b_mag, b_angle, c_mag, c_angle。
  let json_nodes = doc_array(doc_object(doc).get("nodes").unwrap())
  assert_true(parsed.nodes().length() == json_nodes.length())
  for i in 0..<parsed.nodes().length() {
    let (id, cvals) = parsed.nodes()[i]
    let jnode = doc_object(json_nodes[i])
    assert_true(id == doc_number(jnode.get("id").unwrap()).to_int())
    let jvolt = doc_object(jnode.get("voltage").unwrap())
    let jvals = phasor_json_mag_angle(jvolt)
    for j in 0..<6 {
      assert_true((jvals[j] - cvals[j]).abs() <= 1.0e-12)
    }
  }

  // 支路电流：列顺序与节点电压一致。
  let json_branches = doc_array(doc_object(doc).get("branches").unwrap())
  assert_true(parsed.branches().length() == json_branches.length())
  for k in 0..<parsed.branches().length() {
    let (from, to, cvals) = parsed.branches()[k]
    let jbranch = doc_object(json_branches[k])
    assert_true(from == doc_number(jbranch.get("from").unwrap()).to_int())
    assert_true(to == doc_number(jbranch.get("to").unwrap()).to_int())
    let jcur = doc_object(jbranch.get("current").unwrap())
    let jvals = phasor_json_mag_angle(jcur)
    for j in 0..<6 {
      assert_true((jvals[j] - cvals[j]).abs() <= 1.0e-12)
    }
  }
}

///|
fn phasor_json_mag_angle(o : Map[String, @json.Json]) -> Array[Double] raise {
  let a = doc_object(o.get("a").unwrap())
  let b = doc_object(o.get("b").unwrap())
  let c = doc_object(o.get("c").unwrap())
  [
    doc_number(a.get("mag").unwrap()),
    doc_number(a.get("angle").unwrap()),
    doc_number(b.get("mag").unwrap()),
    doc_number(b.get("angle").unwrap()),
    doc_number(c.get("mag").unwrap()),
    doc_number(c.get("angle").unwrap()),
  ]
}

///|
/// 含双引号的单元格（手工编辑或外部拼接）必须走 Err，而不是被逗号拆错列。
test "result csv rejects quoted cells" {
  let bad = [
    "[meta]", "schema,iterations,max_dv_pu", "\"moon,test\",5,1.0e-12", "[metrics]",
    "demand_active_pu,loss_active_pu,root_injection_active_pu,balance_residual_active_pu",
    "0.1,0.0,0.1,0.0", "[nodes]", "id,v_a_mag,v_a_angle,v_b_mag,v_b_angle,v_c_mag,v_c_angle",
    "1,1,0,1,-2.094,1,2.094", "[branches]", "from,to,i_a_mag,i_a_angle,i_b_mag,i_b_angle,i_c_mag,i_c_angle",
    "1,2,0,0,0,0,0,0",
  ].join("\n")
  match @dist.power_flow_result_from_csv(bad) {
    Ok(_) => fail("quoted cell should be rejected")
    Err(_) => ()
  }
}
