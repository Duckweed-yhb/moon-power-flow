///|
/// 权威算例与内置基准的数值自检。
///
/// 这里验证的是「本库模型在这些公开/原创算例上自洽且收敛」：
///   - 全部带电相电压有限、落在工程界内；
///   - 有功功率平衡残差 |根注入 − 负荷需求 − 网损| 在容差内；
///   - 收敛偏差与迭代次数有界。
/// 与外部求解器（OpenDSS / pandapower）的对照在 CI 环境执行，本机缺对应
/// Python 依赖，未填入外部参考数值；数据来源、许可证与对照容差见
/// `docs/VERIFICATION.md`。
///
/// 容差口径：
///   - 求解收敛判据 tol = 1e-12 p.u.（相电压）；
///   - 有功平衡残差容差 1e-9 p.u.，与 `loss_test` / `open_test` 一致；
///     量级约 1 p.u.，双精度下恒功率电流 conj(S/V) 的算术误差远小于此；
///   - 收敛后最大逐相电压差 `max_dv` 放宽到 1e-9 p.u.，覆盖跨后端浮点末位差异。
fn verification_solve(net : @dist.DistNet) -> @dist.SweepOk raise {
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
/// 公开 IEEE 算例剖面与原创平衡/耦合算例：收敛、有限值、有功平衡成立。
test "reference-built cases converge and hold active power balance" {
  let cases = [
    @dist.case_four_node(),
    @dist.case_balanced(),
    @dist.case_ieee4_yy_bal(),
    @dist.case_ieee4_yy_tap_105(),
    @dist.case_ieee13_series_profile(),
    @dist.case_ieee13_delta_profile(),
    @dist.case_ieee13_reg_profile(1.0),
    @dist.case_ieee13_delta_reg_profile(1.0),
    @dist.case_coupled(),
  ]
  for net in cases {
    let r = verification_solve(net)
    for p in r.voltages() {
      for
        m in [@model.cx_abs(p.a()), @model.cx_abs(p.b()), @model.cx_abs(p.c())] {
        if m > 0.0 {
          assert_true(m.is_nan() == false && m.is_inf() == false)
          assert_true(m > 0.0 && m < 10.0)
        }
      }
    }
    let demand = @dist.load_demand_active(net)
    let loss = @dist.total_loss_active(net, r)
    let inject = @dist.root_injection_active(net, r)
    assert_true(loss >= -1.0e-12)
    assert_true((inject - demand - loss).abs() <= 1.0e-9)
    assert_true(r.max_dv() <= 1.0e-9)
    assert_true(r.iter() > 0 && r.iter() <= 100)
  }
}

///|
/// IEEE 4 两种变比与 IEEE 13 剖面的带电相电压落在有界工程区间：
/// 下限 0.70 p.u.、上限 1.05 p.u.。这是粗粒度回归保护，替代外部对照时
/// 不能证明数值一致，只防止拓扑/阻抗被改错后电压跑到离谱范围。
test "IEEE series profiles keep voltages in a bounded engineering band" {
  let cases = [
    @dist.case_ieee4_yy_bal(),
    @dist.case_ieee4_yy_tap_105(),
    @dist.case_ieee13_series_profile(),
    @dist.case_ieee13_delta_profile(),
    @dist.case_ieee13_reg_profile(1.0),
    @dist.case_ieee13_delta_reg_profile(1.0),
  ]
  for net in cases {
    let r = verification_solve(net)
    let mut lo = 1.0e9
    let mut hi = 0.0
    for p in r.voltages() {
      for
        m in [@model.cx_abs(p.a()), @model.cx_abs(p.b()), @model.cx_abs(p.c())] {
        if m > 0.0 {
          if m < lo {
            lo = m
          }
          if m > hi {
            hi = m
          }
        }
      }
    }
    assert_true(lo > 0.70 && lo <= 1.0)
    assert_true(hi >= 1.0 && hi < 1.05)
  }
}

///|
/// 含基准缺相的组合馈线：平衡恒等式要按实际供电相（served）算，
/// 被断开相的需求不计入，残差仍在 1e-9 p.u. 内。
test "open-phase case balances against served demand" {
  let net = @dist.case_tx_oltc_open()
  let r = verification_solve(net)
  let served = @dist.served_load_demand_active(net, r)
  let loss = @dist.total_loss_active(net, r)
  let inject = @dist.root_injection_active(net, r)
  assert_true(loss >= 0.0)
  assert_true((inject - served - loss).abs() <= 1.0e-9)
}
