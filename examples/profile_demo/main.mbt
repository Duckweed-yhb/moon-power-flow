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
}
