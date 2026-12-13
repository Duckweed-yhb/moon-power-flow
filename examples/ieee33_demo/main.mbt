///|
/// IEEE 33 节点（Baran & Wu）平衡馈线：逐母线 p.u. 电压、网损与功率平衡。
///
/// 数据来源与换算见 `dist/case33.mbt`（由 pandapower `networks.case33bw()` 导出的
/// fixture 生成）。输出分两类：
///   `v <bus> <|Va|> <|Vb|> <|Vc|>`  逐相电压，三相相同（平衡算例）
///   `metric <key> <value>`          迭代数、max|dV|、需求 / 网损 / 根注入 / 平衡残差
///
/// 本算例只有自洽检查（功率平衡）与 pandapower 平衡解的交叉对照（见
/// `scripts/check_ieee33_pandapower.py`）；它不覆盖不平衡工况。
fn main {
  let net = @dist.case_ieee33()
  let topo = @dist.build_topology(net).unwrap()
  let tol = 1.0e-12
  let result = @dist.sweep(net, topo, tol, 2000).unwrap()
  for i, voltage in result.voltages() {
    println(
      (i + 1).to_string() +
      " " +
      @model.cx_abs(voltage.a()).to_string() +
      " " +
      @model.cx_abs(voltage.b()).to_string() +
      " " +
      @model.cx_abs(voltage.c()).to_string(),
    )
  }
  println("metric iterations " + result.iter().to_string())
  println("metric max_dv " + result.max_dv().to_string())
  // 本库的 p.u. 功率是**每相**基准（10/3 MVA）：换成三相 MW 要乘 s_base / 3。
  let s_base_per_phase = 10.0 / 3.0
  let demand = @dist.load_demand_active(net) * s_base_per_phase
  let loss = @dist.total_loss_active(net, result) * s_base_per_phase
  let injection = @dist.root_injection_active(net, result) * s_base_per_phase
  println("metric demand_mw " + demand.to_string())
  println("metric loss_mw " + loss.to_string())
  println("metric root_injection_mw " + injection.to_string())
  println(
    "metric balance_residual_mw " + (injection - demand - loss).to_string(),
  )
  let mut worst = 1.0e9
  let mut worst_id = 0
  for i, voltage in result.voltages() {
    let m = @model.cx_abs(voltage.a())
    if m < worst {
      worst = m
      worst_id = i + 1
    }
  }
  println("metric min_vm_pu " + worst.to_string())
  println("metric min_vm_bus " + worst_id.to_string())
}
