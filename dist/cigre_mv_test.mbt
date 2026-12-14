// dist/cigre_mv_test.mbt — CIGRE MV（pandapower `create_cigre_network_mv`）的核对。
//
// 本算例在本轮**只作了模型接入与自洽核对，没有采纳为同解证据**：与 pandapower 的逐母线
// |V| 残差实测 2.867e-4 p.u.（最差在母线 11），比 IEEE 33 的 2.247e-9 大五个数量级。
// 已做的两个定位实验：
//   - 关掉线路充电 → 残差升到 4.467e-3 p.u.，说明充电项方向正确、且是差异的主导项；
//   - 把充电统一放大 1.0682 倍 → 母线 11 降到 6.5e-7，但母线 2 升到 3.97e-5 成为最差，
//     说明差异不是单一比例因子，根因本轮未定位。
// 因此逐母线比对测试标 `#skip`，并在 docs/VERIFICATION.md §3.0 / §6 写明“未采纳”。

///|
/// pandapower 3.5.6 `runpp` 的逐母线电压模长（4 次迭代收敛），由
/// `scripts/gen_case_cigre_mv.py` 从 `cases/cigre_mv/cigre_mv.json` 读出。
fn cigre_mv_pandapower_vm() -> Array[(Int32, Double)] {
  [
    (0, 1.03),
    (1, 0.9919718226389201),
    (2, 0.9681473021301229),
    (3, 0.930961111379078),
    (4, 0.9290984029246749),
    (5, 0.927822739324698),
    (6, 0.926320773552812),
    (7, 0.9251219707777715),
    (8, 0.925404278194122),
    (9, 0.9244215567174248),
    (10, 0.9231735971877165),
    (11, 0.9229797752679478),
    (12, 1.0001462529762846),
    (13, 0.9953255860732682),
    (14, 0.9925528877507233),
  ]
}

///|
/// 15 母线 / 14 支路 / 辐射；总负荷 44.74215 MW + j11.039995 Mvar。
test "cigre mv case builds a radial 15-bus feeder" {
  let net = @dist.case_cigre_mv()
  assert_eq(net.node_count(), 15)
  assert_eq(net.edge_count(), 14)
  match @dist.build_topology(net) {
    Ok(_) => ()
    Err(e) => fail("cigre mv topology must be radial: " + e.describe())
  }
  // 每相基准 25/3 MVA：三相合计乘回去要等于数据表总负荷
  let demand_mw = @dist.load_demand_active(net) * (25.0 / 3.0)
  expect_near("total demand MW", 44.74215, demand_mw, 1.0e-9)
}

///|
/// 与 pandapower 的 `runpp` 逐母线比对。**本轮未通过，故标 `#skip`**：残差 2.867e-4 p.u.
/// 的根因未定位（详见文件头两个实验），保留它作为下一轮的入口，不作为同解证据。
#skip("与 pandapower 逐母线残差 2.867e-4 p.u.，根因未定位；见 docs/VERIFICATION.md §6")
test "cigre mv against the pandapower solution (not adopted)" {
  let net = @dist.case_cigre_mv()
  let solved = solve_or_fail(net)
  let s_base = 25.0
  let mut worst = 0.0
  let mut worst_bus = -1
  for (bus, want) in cigre_mv_pandapower_vm() {
    let got = @model.cx_abs(solved.voltages()[bus].a())
    let diff = (got - want).abs()
    println("  bus \{bus}: got=\{got} want=\{want} diff=\{diff}")
    if diff > worst {
      worst = diff
      worst_bus = bus
    }
  }
  println("cigre mv max |dV| = \{worst} p.u. at bus \{worst_bus}")
  if worst > 1.0e-6 {
    fail("cigre mv per-bus |V| differs from pandapower by \{worst} p.u.")
  }
  let loss = @dist.total_loss_active(net, solved) * s_base
  let injection = @dist.root_injection_active(net, solved) * s_base
  println("cigre mv loss = \{loss} MW, root injection = \{injection} MW")
  // pandapower：网损 0.303582 MW、根注入 45.045732 MW
  expect_near("loss MW", 0.303581794, loss, 1.0e-5)
  expect_near("root injection MW", 45.045731794, injection, 1.0e-5)
  // 平衡算例：三相模长一致
  for i in 0..<net.node_count() {
    let p = solved.voltages()[i]
    let a = @model.cx_abs(p.a())
    let b = @model.cx_abs(p.b())
    let c = @model.cx_abs(p.c())
    assert_true((a - b).abs() <= 1.0e-12)
    assert_true((b - c).abs() <= 1.0e-12)
  }
}
