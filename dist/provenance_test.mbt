// dist/provenance_test.mbt — provenance 的正例与「缺了就报错」两条路径。
//
// 这一组测试锁定的是「结果可追溯」这件事本身：通过时文档里必须带着来源、
// 电压区基准与铭牌；不通过时必须是 `Err`，而不是悄悄少写一个键。

///|
fn zone_base(v_kv : Double, s_kva : Double) -> @dist.ZoneBase raise {
  match @dist.ZoneBase::new(v_kv, s_kva) {
    Ok(z) => z
    Err(e) => fail(e)
  }
}

///|
/// IEEE 13 xfm1 的基准声明：4.16 / 0.48 kV 两个电压区共用 5000 kVA。
fn xfm1_provenance() -> @dist.Provenance raise {
  let np = match
    @dist.TxNameplate::from_windings(4.16, 0.48, 500.0, 0.55, 0.55, 2.0, 1.0) {
    Ok(np) => np
    Err(e) => fail(e)
  }
  let prov = match
    @dist.Provenance::new(
      "EPRI OpenDSS IEEE13Nodeckt.dss (13Bus), transformer xfm1 nameplate line 40-42",
    ) {
    Ok(p) => p
    Err(e) => fail(e)
  }
  let prov = prov.with_zone("primary 4.16 kV", zone_base(4.16, 5000.0))
  let prov = prov.with_zone("secondary 0.48 kV", zone_base(0.48, 5000.0))
  prov.with_nameplate(
    "xfm1", np, "IEEE13-series-xfm1.dss: New Transformer.xfm1 XHL=2.0 %Rs=[0.55,0.55]",
  )
}

///|
test "provenance requires a non-blank source" {
  match @dist.Provenance::new("   ") {
    Ok(_) => fail("blank source must be rejected")
    Err(e) => assert_true(e.contains("must not be blank"))
  }
  match @dist.Provenance::new("official DSS ledger") {
    Ok(_) => ()
    Err(e) => fail("non-blank source must be accepted: " + e)
  }
}

///|
/// 缺 provenance 时输出必须报错。这是本轮补的断言：以前结果 JSON 里既没有
/// 来源也没有电压区基准，读的人无法判断用的是哪套基准。
test "traced result json rejects missing provenance" {
  let net = @dist.case_ieee13_xfm1_profile()
  let solved = solve_or_fail(net)
  match @dist.power_flow_result_to_json_traced(net, solved, None) {
    Ok(_) => fail("missing provenance must not produce a result document")
    Err(e) => assert_true(e.contains("provenance is required"))
  }
  // 只给了来源、没声明电压区基准同样不行。
  let bare = match @dist.Provenance::new("official DSS ledger") {
    Ok(p) => p
    Err(e) => fail(e)
  }
  match @dist.power_flow_result_to_json_traced(net, solved, Some(bare)) {
    Ok(_) => fail("provenance without any zone base must be rejected")
    Err(e) => assert_true(e.contains("at least one voltage-zone base"))
  }
}

///|
/// 正例：文档里带 source / zones / nameplates，数值与声明一致；结果原有字段
/// （迭代数、四项指标、逐节点电压）一个不少。
test "traced result json carries zones and nameplate provenance" {
  let net = @dist.case_ieee13_xfm1_profile()
  let solved = solve_or_fail(net)
  let prov = xfm1_provenance()
  assert_true(prov.zone_count() == 2)
  assert_true(prov.nameplate_count() == 1)
  let text = match
    @dist.power_flow_result_to_json_traced(net, solved, Some(prov)) {
    Ok(t) => t
    Err(e) => fail("traced export should succeed: " + e)
  }
  assert_true(text.contains("\"provenance\""))
  assert_true(text.contains("moon-power-flow/provenance/1"))
  assert_true(text.contains("EPRI OpenDSS IEEE13Nodeckt.dss"))
  // 原有字段仍在。
  assert_true(text.contains("\"iterations\""))
  assert_true(text.contains("\"balance_residual_active_pu\""))

  let doc = @json.parse(text) catch {
    e => fail("traced json must parse: " + e.to_string())
  }
  let prov_json = match doc {
    Json::Object(o) =>
      match o.get("provenance") {
        Some(v) => v
        None => fail("provenance key missing")
      }
    _ => fail("result document must be an object")
  }
  match prov_json {
    Json::Object(p) => {
      assert_true(p.get("source") is Some(Json::String(_)))
      let zones = match p.get("zones") {
        Some(Json::Array(a)) => a
        _ => fail("zones must be an array")
      }
      assert_true(zones.length() == 2)
      match zones[0] {
        Json::Object(z) => {
          match z.get("voltage_kv") {
            Some(Json::Number(v, ..)) => assert_true(v == 4.16)
            _ => fail("zone voltage base missing")
          }
          // 派生量随基准一起写出：4.16 kV / 5000 kVA 的阻抗基准是 3.46112 Ω。
          match z.get("impedance_base_ohm") {
            Some(Json::Number(v, ..)) =>
              assert_true((v - 3.46112).abs() < 1.0e-5)
            _ => fail("derived impedance base missing")
          }
        }
        _ => fail("zone entry must be an object")
      }
      let txs = match p.get("nameplates") {
        Some(Json::Array(a)) => a
        _ => fail("nameplates must be an array")
      }
      assert_true(txs.length() == 1)
      match txs[0] {
        Json::Object(t) => {
          // 逐绕组 %Rs=[0.55,0.55] 求和后是总电阻 1.1%，provenance 记的是总量。
          match t.get("r_pct_total") {
            Some(Json::Number(v, ..)) => assert_true((v - 1.1).abs() < 1.0e-12)
            _ => fail("nameplate total r_pct missing")
          }
          match t.get("source") {
            Some(Json::String(s)) => assert_true(s.contains("%Rs=[0.55,0.55]"))
            _ => fail("nameplate source missing")
          }
        }
        _ => fail("nameplate entry must be an object")
      }
    }
    _ => fail("provenance must be an object")
  }
}
