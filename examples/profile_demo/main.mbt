///|
/// 典型日负荷曲线示例：每个倍率可代表一个小时或一个采样周期。
fn main raise {
  let scales = [0.55, 0.48, 0.60, 0.82, 1.00, 1.25, 1.10, 0.78]
  let points = match
    @dist.run_load_profile(
      @dist.case_four_node(),
      scales,
      0.95,
      1.05,
      1.0e-9,
      100,
    ) {
    Ok(value) => value
    Err(error) => fail(error.describe())
  }
  println(@dist.profile_to_csv(points))
  println(@dist.profile_risk_to_csv(@dist.summarize_profile(points).unwrap()))
  let snapshots = [
    @dist.LoadSnapshot::new("2026-12-05T08:00:00+08:00", [
      @dist.NodeLoadFactor::new(2, 0.7),
      @dist.NodeLoadFactor::new(4, 1.2),
    ]),
    @dist.LoadSnapshot::new("2026-12-05T09:00:00+08:00", [
      @dist.NodeLoadFactor::new(2, 1.3),
      @dist.NodeLoadFactor::new(4, 0.8),
    ]),
  ]
  let timed = match
    @dist.run_node_load_profile(
      @dist.case_four_node(),
      snapshots,
      0.95,
      1.05,
      1.0e-9,
      100,
    ) {
    Ok(value) => value
    Err(error) => fail(error.describe())
  }
  println(@dist.timed_profile_to_csv(timed))
  println(
    @dist.profile_risk_to_csv(@dist.summarize_timed_profile(timed).unwrap()),
  )
  println(
    @dist.timed_profile_risk_to_csv(
      @dist.summarize_timed_profile_with_labels(timed).unwrap(),
    ),
  )
}
