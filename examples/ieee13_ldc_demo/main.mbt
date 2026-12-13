///|
/// LDC 分相闭环调压前后对照（IEEE 13 固定档位调压器剖面）。
///
/// 三台单相调节器各挂一相，档位**分别**演进（`run_ldc_phases`），量测基准全部来自
/// `ieee13_primary_zone()`（4.16 kV / 5000 kVA），PT/CT 折算不再由本示例自带常数。
///
/// 这不是外部对照：前后两侧都是本库自己解，做的是受控前后比较——同一拓扑、同一
/// 负荷，只让闭环改分接头，看节点电压怎么动。与 OpenDSS RegControl 的同口径比较由
/// `scripts/check_ieee13_regcontrol_opendss.py` 承担。
///
/// 两组参数各跑一次，把「补偿量」与「分接头动作」分开看：
///   `ledger`  台账参数 R=3 X=9 V（`IEEE13-official.dss` 第 44–46 行）
///   `no-comp` 同一组 PT/CT 与目标/死区，补偿压降取 0（纯电压闭环）
///
/// 输出（供人读，也供脚本抓）：
///   `ldc <tag> taps=<a>,<b>,<c> in_band=<a|b|c> sweeps=<n> moves=<n>`
///   `trace <tag> <step> <taps> <|Vcomp| a,b,c>`
///   `v <tag> <bus> <|Va|> <|Vb|> <|Vc|>`       该组停位后的电压
///   `delta <tag> <bus> <dVa> <dVb> <dVc>`      停位后减调档前（p.u.）
///   `delta_kv <tag> <bus> <dVa> <dVb> <dVc>`   同上，按 4.16/√3 kV 读成 kV LN
///
/// 每档变比增量 `step` 由调用方给出：台账 `RegControl` 行没有列步进，这里取
/// 0.00625（5/8% 一档，OpenDSS `NumTaps=32` 默认），输出里写明，不当成官方参数。
fn main {
  let step = 0.00625
  let net = @dist.case_ieee13_reg_profile(1.0)
  let topo = @dist.build_topology(net).unwrap()
  let base = @dist.sweep(net, topo, 1.0e-12, 200).unwrap()
  let names = [
    "650", "rg60", "632", "670", "671", "680", "633", "645", "646", "692", "675",
    "684", "611", "652",
  ]
  let zone = @dist.ieee13_primary_zone()
  let kv_ln = zone.phase_voltage_kv()
  for i, voltage in base.voltages() {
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
  let cases : Array[(String, @dist.LdcCompensator, Int32, Int32)] = [
    ("ledger", ledger, 0, 0),
    // 同参数 + 动作延时 2 拍 + 最小间隔 2 拍：停位应与上一行一致，求解次数变多。
    ("ledger-delay", ledger, 2, 2),
    ("no-comp", no_comp, 0, 0),
  ]
  for entry in cases {
    let tag = entry.0
    let comp = entry.1
    let delay = entry.2
    let min_iv = entry.3
    let comps : Array[@dist.LdcCompensator] = [comp, comp, comp]
    let run = match
      @dist.run_ldc_phases(
        net,
        topo,
        comps,
        1,
        step,
        zone,
        1.0e-12,
        200,
        16,
        delay_ticks=delay,
        min_interval_ticks=min_iv,
      ) {
      Ok(r) => r
      Err(e) => {
        println("ldc " + tag + " failed: " + e.describe())
        continue
      }
    }
    let (ta, tb, tc) = run.taps()
    let (va, vb, vc) = run.v_comp()
    let band = run.in_band()
    println(
      "ldc " +
      tag +
      " taps=" +
      ta.to_string() +
      "," +
      tb.to_string() +
      "," +
      tc.to_string() +
      " in_band=" +
      flag(band[0]) +
      "|" +
      flag(band[1]) +
      "|" +
      flag(band[2]) +
      " sweeps=" +
      run.sweep_count().to_string() +
      " moves=" +
      run.moves_count().to_string() +
      " delay_ticks=" +
      delay.to_string() +
      " min_interval_ticks=" +
      min_iv.to_string(),
    )
    println(
      "trace " +
      tag +
      " step=" +
      step.to_string() +
      " v_comp=" +
      va.to_string() +
      "," +
      vb.to_string() +
      "," +
      vc.to_string(),
    )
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
      let before = base.voltages()[i]
      let now = after.voltages()[i]
      let da = @model.cx_abs(now.a()) - @model.cx_abs(before.a())
      let db = @model.cx_abs(now.b()) - @model.cx_abs(before.b())
      let dc = @model.cx_abs(now.c()) - @model.cx_abs(before.c())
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

///|
fn flag(b : Bool) -> String {
  if b {
    "in"
  } else {
    "out"
  }
}
