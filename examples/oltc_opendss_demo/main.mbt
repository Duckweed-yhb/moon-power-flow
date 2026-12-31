///|
/// M5 OLTC 外部对照用示例：与 OpenDSS 算例 `cases/oltc/oltc_*.dss` 同一张网、
/// 同一组参数，逐场景跑 `run_oltc` 并打印一行可被对照脚本解析的结果。
///
/// 算例（原创合成两母线，非 IEEE 标准）：
/// - 根母线 1（p.u. 基准 100 kVA、230 V LN / 0.39837168 kV LL）；
/// - 支路 1 → 2 为变压器，漏阻抗 `0.03 + j0.05 p.u.`，k=1；
/// - 母线 2 挂三相平衡恒功率负荷 `0.28 + j0.09 p.u.`（= 28 kW + j9 kvar）；
/// - OLTC：档位 −6…+6，每档 2%，目标与死区按场景给出，最大调档次数按场景给出。
///
/// 输出（供 `scripts/check_oltc_opendss.py` 解析）：
///   `oltc <tag> tap=<int> v=<pu> reached=<bool> moves=<n> solves=<n> stopped=<Tag> target=<pu> band=<pu> max_moves=<n>`
fn tx_feeder(pu : Double) -> @dist.DistNet raise {
  let zt = @model.cx(0.03, 0.05)
  let z3 = @dist.z3_diag(zt, zt, zt)
  let tx = match @dist.TxSpec::new(1.0, z3) {
    Ok(t) => t
    Err(e) => fail(e)
  }
  let s = @model.cx(0.28, 0.09)
  @dist.DistNet::make(
    [
      @dist.DistNode::make(1, @dist.Phasor::zero()),
      @dist.DistNode::make(2, @dist.Phasor::uniform(s)),
    ],
    [@dist.DistEdge::make_tx(1, 2, tx)],
    1,
    @dist.Phasor::balanced(pu, 0.0),
  )
}

///|
fn status_tag(s : @dist.OltcStatus) -> String {
  match s {
    @dist.InBand => "InBand"
    @dist.RaiseTap => "RaiseTap"
    @dist.LowerTap => "LowerTap"
    @dist.AtUpperLimit => "AtUpperLimit"
    @dist.AtLowerLimit => "AtLowerLimit"
  }
}

///|
fn run_scenario(
  tag : String,
  pu : Double,
  target : Double,
  band : Double,
  max_moves : Int32,
) -> Unit raise {
  let net = tx_feeder(pu)
  let topo = match @dist.build_topology(net) {
    Ok(t) => t
    Err(e) => fail(e.describe())
  }
  let oltc = match @dist.Oltc::new(2, 0, -6, 6, 0.02, target, band) {
    Ok(o) => o
    Err(e) => fail(e)
  }
  let run = match @dist.run_oltc(net, topo, oltc, 1.0e-12, 100, max_moves) {
    Ok(r) => r
    Err(e) => fail(e.describe())
  }
  let moves = run.moves()
  let last = moves[moves.length() - 1].1
  println(
    "oltc " +
    tag +
    " tap=" +
    run.oltc().tap().to_string() +
    " v=" +
    last.to_string() +
    " reached=" +
    run.reached_band().to_string() +
    " moves=" +
    (moves.length() - 1).to_string() +
    " solves=" +
    moves.length().to_string() +
    " stopped=" +
    status_tag(run.stopped()) +
    " target=" +
    target.to_string() +
    " band=" +
    band.to_string() +
    " max_moves=" +
    max_moves.to_string(),
  )
}

///|
fn main raise {
  // 与 cases/oltc/oltc_*.dss 一一对应：源 pu、目标、死区、最大调档次数。
  run_scenario("raise", 1.0, 1.03, 0.01, 12)
  run_scenario("raise_one_move", 1.0, 1.01, 0.01, 1)
  run_scenario("lower", 1.05, 0.99, 0.01, 12)
  run_scenario("limit_high", 1.0, 1.15, 0.01, 12)
  run_scenario("limit_low", 1.05, 0.80, 0.01, 12)
}
