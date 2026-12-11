///|
/// LDC 闭环调压前后对照（IEEE 13 固定档位调压器剖面）。
///
/// 这不是外部对照：两侧都是本库自己解，做的是**受控前后比较**——同一拓扑、
/// 同一负荷，只让 LDC 闭环改分接头，看节点电压怎么动。
///
/// 两组参数各跑一次，说明「分接头动作本身」与「补偿量」是两件事：
///   `ledger`  台账参数 R=3 X=9 Ω（`IEEE13-official.dss` 第 44–46 行）
///   `no-comp` 同一组 PT/CT 与目标/死区，但补偿阻抗取 0（纯电压闭环）
///
/// 输出（供人读，也供脚本抓）：
///   `ldc <tag> step=<> final_tap=<> reached_band=<> sweeps=<> moves=<> stopped=<>`
///   `trace <tag> <tap> <补偿点电压 二次侧 V>`
///   `v <tag> <bus> <|Va|> <|Vb|> <|Vc|>`       该组停位后的电压
///   `delta <tag> <bus> <dVa> <dVb> <dVc>`     停位后减调档前（p.u.）
///   `delta_kv <tag> <bus> <dVa> <dVb> <dVc>`  同上，按 4.16/√3 kV 读成 kV LN
///
/// 每档变比增量 `step` 由调用方给出：台账 `RegControl` 行没有列步进（OpenDSS
/// 默认 32 档 ±10%），这里取 0.00625（5/8% 一档）并在输出里写明，不当成官方参数。
fn main {
  let step = 0.00625
  let net = @dist.case_ieee13_reg_profile(1.0)
  let topo = @dist.build_topology(net).unwrap()
  let before = @dist.sweep(net, topo, 1.0e-12, 200).unwrap()
  let names = [
    "650", "rg60", "632", "670", "671", "680", "633", "645", "646", "692", "675",
    "684", "611", "652",
  ]
  let zone = @dist.ieee13_primary_zone()
  let kv_ln = zone.phase_voltage_kv()
  for i, voltage in before.voltages() {
    println(
      "base " +
      names[i] +
      " " +
      @model.cx_abs(voltage.a()).to_string() +
      " " +
      @model.cx_abs(voltage.b()).to_string() +
      " " +
      @model.cx_abs(voltage.c()).to_string(),
    )
  }

  let ledger = @dist.LdcCompensator::ieee13_regulator(0).unwrap()
  let no_comp = @dist.LdcCompensator::new(
    20.0, 700.0, 5.0, 0.0, 0.0, 122.0, 2.0, 0, -16, 16,
  ).unwrap()
  let cases : Array[(String, @dist.LdcCompensator)] = [
    ("ledger", ledger),
    ("no-comp", no_comp),
  ]
  for pair in cases {
    let tag = pair.0
    let compensator = pair.1
    // 调节器二次侧额定相电压 2.4 kV，每相容量基准 1666.7 kVA（5 MVA 三相）。
    let run = match
      @dist.run_ldc(
        net, topo, compensator, 1, step, 2400.0, 1666.6666666666665, 1.0e-12, 200,
        16,
      ) {
      Ok(r) => r
      Err(e) => {
        println("ldc " + tag + " failed: " + e.describe())
        continue
      }
    }
    println(
      "ldc " +
      tag +
      " step=" +
      step.to_string() +
      " final_tap=" +
      run.compensator().tap().to_string() +
      " reached_band=" +
      run.reached_band().to_string() +
      " sweeps=" +
      run.sweep_count().to_string() +
      " moves=" +
      run.moves_count().to_string() +
      " stopped=" +
      run.stopped().describe(),
    )
    for m in run.moves() {
      println("trace " + tag + " " + m.0.to_string() + " " + m.1.to_string())
    }
    let after = run.result()
    for i in 0..<names.length() {
      println(
        "v " +
        tag +
        " " +
        names[i] +
        " " +
        @model.cx_abs(after.voltages()[i].a()).to_string() +
        " " +
        @model.cx_abs(after.voltages()[i].b()).to_string() +
        " " +
        @model.cx_abs(after.voltages()[i].c()).to_string(),
      )
      let b = before.voltages()[i]
      let a = after.voltages()[i]
      let da = @model.cx_abs(a.a()) - @model.cx_abs(b.a())
      let db = @model.cx_abs(a.b()) - @model.cx_abs(b.b())
      let dc = @model.cx_abs(a.c()) - @model.cx_abs(b.c())
      println(
        "delta " +
        tag +
        " " +
        names[i] +
        " " +
        da.to_string() +
        " " +
        db.to_string() +
        " " +
        dc.to_string(),
      )
      println(
        "delta_kv " +
        tag +
        " " +
        names[i] +
        " " +
        (da * kv_ln).to_string() +
        " " +
        (db * kv_ln).to_string() +
        " " +
        (dc * kv_ln).to_string(),
      )
    }
  }
}
