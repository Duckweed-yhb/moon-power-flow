///|
test "load profile is independent, ordered and physically monotone" {
  let base = @dist.case_four_node()
  let points = match
    @dist.run_load_profile(base, [0.5, 1.0, 1.5], 0.95, 1.05, 1.0e-12, 100) {
    Ok(value) => value
    Err(error) => fail(error.describe())
  }
  assert_eq(points.length(), 3)
  assert_eq(points[0].step(), 0)
  assert_eq(points[2].load_scale(), 1.5)
  assert_true(points[0].min_voltage() > points[1].min_voltage())
  assert_true(points[1].min_voltage() > points[2].min_voltage())
  assert_true(points[0].total_loss_active() < points[1].total_loss_active())
  assert_true(points[1].total_loss_active() < points[2].total_loss_active())
  assert_true(
    points[0].root_injection_active() < points[2].root_injection_active(),
  )
}

///|
test "profile scaling always starts from the base network" {
  let points = @dist.run_load_profile(
    @dist.case_four_node(),
    [1.0, 2.0, 1.0],
    0.0,
    2.0,
    1.0e-12,
    100,
  ).unwrap()
  assert_true(
    (points[0].min_voltage() - points[2].min_voltage()).abs() < 1.0e-14,
  )
  assert_true(
    (points[0].total_loss_active() - points[2].total_loss_active()).abs() <
    1.0e-14,
  )
}

///|
test "profile reports the index of an invalid scale" {
  let result = @dist.run_load_profile(
    @dist.case_four_node(),
    [1.0, -0.1, 0.8],
    0.9,
    1.1,
    1.0e-9,
    100,
  )
  match result {
    Err(error) => assert_true(error.describe().contains("step 1"))
    Ok(_) => fail("negative scale must be rejected")
  }
}

///|
test "profile CSV has a stable schema and one row per step" {
  let points = @dist.run_load_profile(
    @dist.case_balanced(),
    [0.8, 1.0],
    0.95,
    1.05,
    1.0e-12,
    100,
  ).unwrap()
  let csv = @dist.profile_to_csv(points)
  assert_true(csv.has_prefix("step,load_scale,min_voltage_pu"))
  assert_true(csv.contains("0,0.8,"))
  assert_true(csv.contains("1,1,"))
}
