///|
/// M2 白盒测试：分接头机械寿命 / 磨损预算模型（纯计算、确定性、非法参数拒绝、
/// 耗尽前后与边界，以及与 `max_tap_operations` 单次仿真上限的区别）。
test "tap life rejects invalid parameters" {
  let neg_ops = @dist.TapLifeModel::new(-1, 10.0, 1.0)
  assert_true(
    match neg_ops {
      Err(e) => e.contains("life_operations")
      Ok(_) => false
    },
  )
  let neg_wear = @dist.TapLifeModel::new(10, -1.0, 1.0)
  assert_true(
    match neg_wear {
      Err(e) => e.contains("wear_budget")
      Ok(_) => false
    },
  )
  let nan_wear = @dist.TapLifeModel::new(10, 0.0 / 0.0, 1.0)
  assert_true(
    match nan_wear {
      Err(e) => e.contains("wear_budget")
      Ok(_) => false
    },
  )
  let zero_per = @dist.TapLifeModel::new(10, 10.0, 0.0)
  assert_true(
    match zero_per {
      Err(e) => e.contains("wear_per_operation")
      Ok(_) => false
    },
  )
  let nan_per = @dist.TapLifeModel::new(10, 10.0, 0.0 / 0.0)
  assert_true(
    match nan_per {
      Err(e) => e.contains("wear_per_operation")
      Ok(_) => false
    },
  )
}

///|
test "tap life enforces operation budget boundary" {
  let model = @dist.TapLifeModel::new(2, 100.0, 1.0).unwrap()
  let s0 = @dist.TapLifeState::initial(model)
  assert_eq(s0.operations(), 0)
  assert_eq(s0.remaining_operations(), 2)
  assert_true(!s0.exhausted())
  assert_true(rt_near(s0.remaining_life_fraction(), 1.0, 1.0e-12))
  let s1 = match s0.apply_operation() {
    Ok(x) => x
    Err(_) => fail("first operation should be allowed")
  }
  assert_eq(s1.operations(), 1)
  assert_eq(s1.remaining_operations(), 1)
  assert_true(!s1.exhausted())
  assert_true(rt_near(s1.remaining_life_fraction(), 0.5, 1.0e-12))
  let s2 = match s1.apply_operation() {
    Ok(x) => x
    Err(_) => fail("second operation should be allowed")
  }
  assert_eq(s2.operations(), 2)
  assert_eq(s2.remaining_operations(), 0)
  assert_true(s2.exhausted())
  assert_true(rt_near(s2.remaining_life_fraction(), 0.0, 1.0e-12))
  let s3 = s2.apply_operation()
  assert_true(
    match s3 {
      Err(OperationBudgetExhausted) => true
      _ => false
    },
  )
  // 拒绝后原状态不变（纯值语义）。
  assert_eq(s2.operations(), 2)
  assert_eq(s2.remaining_operations(), 0)
}

///|
test "tap life enforces wear budget boundary and exhaustion" {
  let model = @dist.TapLifeModel::new(10, 2.0, 1.0).unwrap()
  let s0 = @dist.TapLifeState::initial(model)
  assert_true(rt_near(s0.remaining_wear(), 2.0, 1.0e-12))
  let s1 = match s0.apply_operation() {
    Ok(x) => x
    Err(_) => fail("first operation should be allowed")
  }
  assert_true(rt_near(s1.wear(), 1.0, 1.0e-12))
  assert_true(rt_near(s1.remaining_wear(), 1.0, 1.0e-12))
  assert_true(!s1.exhausted())
  assert_true(rt_near(s1.remaining_life_fraction(), 0.5, 1.0e-12))
  let s2 = match s1.apply_operation() {
    Ok(x) => x
    Err(_) => fail("exact-budget operation should be allowed")
  }
  assert_true(rt_near(s2.wear(), 2.0, 1.0e-12))
  assert_true(rt_near(s2.remaining_wear(), 0.0, 1.0e-12))
  assert_true(s2.exhausted())
  assert_true(rt_near(s2.remaining_life_fraction(), 0.0, 1.0e-12))
  let s3 = s2.apply_operation()
  assert_true(
    match s3 {
      Err(WearBudgetExhausted) => true
      _ => false
    },
  )
  // 磨损预算为 0：初始即耗尽，任何动作都拒绝。
  let zero = @dist.TapLifeModel::new(10, 0.0, 1.0).unwrap()
  let z0 = @dist.TapLifeState::initial(zero)
  assert_true(z0.exhausted())
  assert_true(rt_near(z0.remaining_life_fraction(), 0.0, 1.0e-12))
  assert_true(
    match z0.apply_operation() {
      Err(WearBudgetExhausted) => true
      _ => false
    },
  )
  // 操作次数为 0：初始即耗尽，优先报操作次数预算。
  let no_ops = @dist.TapLifeModel::new(0, 10.0, 1.0).unwrap()
  let n0 = @dist.TapLifeState::initial(no_ops)
  assert_true(n0.exhausted())
  assert_true(
    match n0.apply_operation() {
      Err(OperationBudgetExhausted) => true
      _ => false
    },
  )
}

///|
test "tap life decrements deterministically and separates from timed max operations" {
  let model = @dist.TapLifeModel::new(3, 100.0, 0.5).unwrap()
  let s0 = @dist.TapLifeState::initial(model)
  let s1 = s0.apply_operation().unwrap()
  let s2 = s1.apply_operation().unwrap()
  let s3 = s2.apply_operation().unwrap()
  assert_eq(s3.operations(), 3)
  assert_true(rt_near(s3.wear(), 1.5, 1.0e-12))
  assert_true(s3.exhausted())
  assert_true(rt_near(s3.remaining_life_fraction(), 0.0, 1.0e-12))
  assert_true(
    match s3.apply_operation() {
      Err(OperationBudgetExhausted) => true
      _ => false
    },
  )
  // 与单次定时仿真的 `max_tap_operations=100` 独立：该次定时跑出 4 个事件，
  // 寿命预算 3 次在回放事件时拒绝第 4 次（跨多次仿真累计、不会随仿真重置）。
  let (net, topo, zone) = tp_simple_net()
  let run = match
    @dist.run_regcontrol_timed(
      net,
      topo,
      [tp_spec()],
      zone,
      1.0e-12,
      100,
      1.0,
      30.0,
      100,
    ) {
    Ok(r) => r
    Err(e) => fail(e.describe())
  }
  assert_eq(run.events().length(), 4)
  let mut state = @dist.TapLifeState::initial(model)
  let mut applied = 0
  let mut rejected = false
  for _ in run.events() {
    match state.apply_operation() {
      Ok(next) => {
        state = next
        applied += 1
      }
      Err(OperationBudgetExhausted) => rejected = true
      Err(_) => ()
    }
  }
  assert_eq(applied, 3)
  assert_true(rejected)
  assert_true(state.exhausted())
}

///|
test "tap life zero budget rejects even minuscule wear and keeps state" {
  let model = @dist.TapLifeModel::new(10, 0.0, 1.0e-13).unwrap()
  let s0 = @dist.TapLifeState::initial(model)
  assert_true(s0.exhausted())
  assert_true(rt_near(s0.remaining_life_fraction(), 0.0, 1.0e-12))
  assert_eq(s0.operations(), 0)
  assert_true(rt_near(s0.wear(), 0.0, 1.0e-15))
  assert_true(
    match s0.apply_operation() {
      Err(WearBudgetExhausted) => true
      _ => false
    },
  )
  // 拒绝不改状态。
  assert_eq(s0.operations(), 0)
  assert_true(rt_near(s0.wear(), 0.0, 1.0e-15))
  assert_true(rt_near(s0.remaining_wear(), 0.0, 1.0e-15))
  // 次数预算也为 0 时保持优先 OperationBudgetExhausted。
  let both = @dist.TapLifeModel::new(0, 0.0, 1.0e-13).unwrap()
  let b0 = @dist.TapLifeState::initial(both)
  assert_true(
    match b0.apply_operation() {
      Err(OperationBudgetExhausted) => true
      _ => false
    },
  )
  assert_eq(b0.operations(), 0)
  assert_true(rt_near(b0.wear(), 0.0, 1.0e-15))
}

///|
test "tap life relative wear tolerance scales with sub-unit budget" {
  // 预算 1e-6 < 1：旧实现绝对容差 1e-12 会错误放行超过预算 5e-13 的动作；
  // 新实现容差为 1e-12 * budget = 1e-18，拒绝且不改变状态。
  let budget = 1.0e-6
  let model_over = @dist.TapLifeModel::new(10, budget, budget + 5.0e-13).unwrap()
  let o0 = @dist.TapLifeState::initial(model_over)
  assert_true(!o0.exhausted())
  assert_true(
    match o0.apply_operation() {
      Err(WearBudgetExhausted) => true
      _ => false
    },
  )
  assert_eq(o0.operations(), 0)
  assert_true(rt_near(o0.wear(), 0.0, 1.0e-18))
  assert_true(rt_near(o0.remaining_wear(), budget, 1.0e-18))
  // 相对容差内（超预算 5e-19 < 1e-18）允许并钳制到预算；之后已耗尽，再申请
  // 仍拒绝且不再改变状态。
  let model_within = @dist.TapLifeModel::new(10, budget, budget + 5.0e-19).unwrap()
  let w0 = @dist.TapLifeState::initial(model_within)
  let w1 = match w0.apply_operation() {
    Ok(x) => x
    Err(_) => fail("within relative tolerance should be allowed")
  }
  assert_eq(w1.operations(), 1)
  assert_true(rt_near(w1.wear(), budget, 1.0e-18))
  assert_true(rt_near(w1.remaining_wear(), 0.0, 1.0e-18))
  assert_true(w1.exhausted())
  assert_true(
    match w1.apply_operation() {
      Err(WearBudgetExhausted) => true
      _ => false
    },
  )
  assert_eq(w1.operations(), 1)
  assert_true(rt_near(w1.wear(), budget, 1.0e-18))
}

///|
/// 非有限参数拒绝，以及极小 / 接近预算的 `wear_per_operation` 边界。
test "tap life rejects infinities and handles tiny or near-budget wear" {
  let inf_budget = @dist.TapLifeModel::new(10, 1.0 / 0.0, 1.0)
  assert_true(
    match inf_budget {
      Err(e) => e.contains("wear_budget")
      Ok(_) => false
    },
  )
  let neg_inf_budget = @dist.TapLifeModel::new(10, -1.0 / 0.0, 1.0)
  assert_true(
    match neg_inf_budget {
      Err(e) => e.contains("wear_budget")
      Ok(_) => false
    },
  )
  let inf_per = @dist.TapLifeModel::new(10, 10.0, 1.0 / 0.0)
  assert_true(
    match inf_per {
      Err(e) => e.contains("wear_per_operation")
      Ok(_) => false
    },
  )
  let neg_per = @dist.TapLifeModel::new(10, 10.0, -1.0)
  assert_true(
    match neg_per {
      Err(e) => e.contains("wear_per_operation")
      Ok(_) => false
    },
  )
  // 极小每次磨损：3 次后接近 3e-300 预算，第 4 次拒绝且状态不变。
  let tiny = @dist.TapLifeModel::new(10, 3.0e-300, 1.0e-300).unwrap()
  let t0 = @dist.TapLifeState::initial(tiny)
  let mut t = t0
  for _ in 0..<3 {
    t = match t.apply_operation() {
      Ok(x) => x
      Err(_) => fail("tiny-wear operation within budget should be allowed")
    }
  }
  assert_eq(t.operations(), 3)
  assert_true(t.wear() > 2.9e-300)
  assert_true(t.wear() <= 3.0e-300)
  assert_true(t.remaining_life_fraction() <= 1.0e-9)
  assert_true(
    match t.apply_operation() {
      Err(WearBudgetExhausted) => true
      _ => false
    },
  )
  assert_eq(t.operations(), 3)
  assert_true(t.wear() <= 3.0e-300)
  // 每次磨损接近预算：一次后仅剩极小磨损，第二次拒绝。
  let near = @dist.TapLifeModel::new(10, 1.0, 0.999999999999).unwrap()
  let n0 = @dist.TapLifeState::initial(near)
  let n1 = match n0.apply_operation() {
    Ok(x) => x
    Err(_) => fail("near-budget single operation should be allowed")
  }
  assert_eq(n1.operations(), 1)
  assert_true(n1.wear() < 1.0)
  assert_true(n1.remaining_wear() <= 1.0001e-12)
  assert_true(n1.remaining_life_fraction() <= 1.0001e-12)
  assert_true(
    match n1.apply_operation() {
      Err(WearBudgetExhausted) => true
      _ => false
    },
  )
  assert_eq(n1.operations(), 1)
  // 单次磨损超预算但在相对容差内（1e-12 * 1.0）：允许并钳制到预算。
  let within = @dist.TapLifeModel::new(10, 1.0, 1.0 + 5.0e-13).unwrap()
  let w0 = @dist.TapLifeState::initial(within)
  let w1 = match w0.apply_operation() {
    Ok(x) => x
    Err(_) => fail("within relative tolerance should be allowed")
  }
  assert_eq(w1.operations(), 1)
  assert_true(rt_near(w1.wear(), 1.0, 0.0))
  assert_true(w1.exhausted())
  assert_true(
    match w1.apply_operation() {
      Err(WearBudgetExhausted) => true
      _ => false
    },
  )
}

///|
/// 累计浮点误差钳制、纯值状态不变性与零预算优先级。
test "tap life accumulation tolerance state immutability and priority" {
  // 0.1 + 0.1 + 0.1 在浮点下为 0.30000000000000004，落在相对容差内并
  // 钳制到预算 0.3，之后耗尽、拒绝且不改变状态。
  let model = @dist.TapLifeModel::new(100, 0.3, 0.1).unwrap()
  let s0 = @dist.TapLifeState::initial(model)
  assert_eq(s0.operations(), 0)
  assert_true(rt_near(s0.wear(), 0.0, 0.0))
  let s1 = s0.apply_operation().unwrap()
  let s1b = s0.apply_operation().unwrap()
  assert_eq(s1.operations(), 1)
  assert_eq(s1b.operations(), 1)
  assert_true(rt_near(s1.wear(), s1b.wear(), 0.0))
  assert_eq(s0.operations(), 0)
  assert_true(rt_near(s0.wear(), 0.0, 0.0))
  let s2 = s1.apply_operation().unwrap()
  let s3 = s2.apply_operation().unwrap()
  assert_eq(s3.operations(), 3)
  assert_true(rt_near(s3.wear(), 0.3, 0.0))
  assert_true(rt_near(s3.remaining_wear(), 0.0, 0.0))
  assert_true(s3.exhausted())
  assert_true(rt_near(s3.remaining_life_fraction(), 0.0, 0.0))
  assert_true(
    match s3.apply_operation() {
      Err(WearBudgetExhausted) => true
      _ => false
    },
  )
  assert_eq(s3.operations(), 3)
  assert_true(rt_near(s3.wear(), 0.3, 0.0))
  // 优先级：次数用完但磨损预算为 0 时先报次数预算；次数还有但预算为 0
  // 报磨损预算；两者同时为 0 仍先报次数预算。
  let ops_zero = @dist.TapLifeModel::new(0, 10.0, 0.1).unwrap()
  assert_true(
    match @dist.TapLifeState::initial(ops_zero).apply_operation() {
      Err(OperationBudgetExhausted) => true
      _ => false
    },
  )
  let wear_zero = @dist.TapLifeModel::new(1, 0.0, 0.1).unwrap()
  assert_true(
    match @dist.TapLifeState::initial(wear_zero).apply_operation() {
      Err(WearBudgetExhausted) => true
      _ => false
    },
  )
  let both_zero = @dist.TapLifeModel::new(0, 0.0, 1.0e-300).unwrap()
  assert_true(
    match @dist.TapLifeState::initial(both_zero).apply_operation() {
      Err(OperationBudgetExhausted) => true
      _ => false
    },
  )
}
