// dist/case33_test.mbt — IEEE 33 节点（Baran & Wu）标准算例的自洽性。
//
// 数据来自 `cases/ieee33/case33bw.json`（pandapower 3.5.6 `networks.case33bw()` 导出），
// `dist/case33.mbt` 由它按固定公式生成。这里锁的是「跑通 + 自洽」：
// 拓扑辐射、总负荷等于数据表、功率平衡残差、最低电压与网损与 pandapower 解一致到
// 该算例应有的量级。跨工具逐母线比对在 `scripts/check_ieee33_pandapower.py`。

///|
fn expect_near(
  tag : String,
  want : Double,
  got : Double,
  tol : Double,
) -> Unit raise {
  if (want - got).abs() > tol {
    fail(
      tag +
      ": expected " +
      want.to_string() +
      ", got " +
      got.to_string() +
      " (tol " +
      tol.to_string() +
      ")",
    )
  }
}

///|
/// 33 母线 / 32 支路 / 辐射状；总负荷 3.715 MW + j2.3 Mvar。
test "ieee33 case builds a radial 33-bus feeder" {
  let net = @dist.case_ieee33()
  assert_eq(net.node_count(), 33)
  assert_eq(net.edge_count(), 32)
  match @dist.build_topology(net) {
    Ok(_) => ()
    Err(e) => fail("ieee33 topology must be radial: " + e.describe())
  }
  // 每相基准 10/3 MVA：三相合计乘回去要等于数据表总负荷
  let demand_mw = @dist.load_demand_active(net) * (10.0 / 3.0)
  expect_near("total demand MW", 3.715, demand_mw, 1.0e-12)
  let mut reactive = 0.0
  for i in 0..<net.node_count() {
    reactive += net.node_at(i).s().a().im()
  }
  expect_near("total reactive Mvar", 2.3, reactive * 10.0, 1.0e-12)
}

///|
/// 潮流收敛且功率平衡：最低电压 0.91309 p.u.、网损 0.202677 MW、根注入 3.917677 MW，
/// 三者都与 pandapower 的平衡解一致（本文件只用到 1e-6 / 1e-5 的核对精度）。
test "ieee33 power flow converges and is self consistent" {
  let net = @dist.case_ieee33()
  let solved = solve_or_fail(net)
  assert_true(solved.iter() > 0)
  assert_true(solved.max_dv() < 1.0e-9)
  let s_phase = 10.0 / 3.0
  let demand = @dist.load_demand_active(net) * s_phase
  let loss = @dist.total_loss_active(net, solved) * s_phase
  let injection = @dist.root_injection_active(net, solved) * s_phase
  expect_near("demand MW", 3.715, demand, 1.0e-9)
  expect_near("loss MW", 0.202677126, loss, 1.0e-6)
  expect_near("root injection MW", 3.917677126, injection, 1.0e-6)
  expect_near("balance residual MW", 0.0, injection - demand - loss, 1.0e-9)
  let mut min_v = 1.0e9
  for i in 0..<net.node_count() {
    let v = @model.cx_abs(solved.voltages()[i].a())
    if v < min_v {
      min_v = v
    }
  }
  // pandapower 的 vm 范围 0.91309 .. 1.0
  expect_near("min |V| p.u.", 0.913090479, min_v, 1.0e-6)
  // 平衡算例：三相模长一致（根母线由平衡相量构造，允许 1 ulp 的差异）
  for i in 0..<net.node_count() {
    let p = solved.voltages()[i]
    let a = @model.cx_abs(p.a())
    let b = @model.cx_abs(p.b())
    let c = @model.cx_abs(p.c())
    assert_true((a - b).abs() <= 1.0e-12)
    assert_true((b - c).abs() <= 1.0e-12)
  }
}
