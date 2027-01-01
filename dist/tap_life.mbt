// dist/tap_life.mbt — 分接头机械寿命 / 磨损预算模型（本项目公开定义的
// 工程近似模型）。
//
// 口径边界（重要）：
// - 本模型不是 OpenDSS / IEC 标准语义，也不试图映射某个厂商的寿命曲线；
//   它只是把「累计分接头动作次数上限 + 每次动作磨损 / 行程预算」做成显式、
//   确定性、可复算的纯计算约束，供调用方在自己的工程预算下使用；
// - 与既有 `run_regcontrol_timed` 的 `max_tap_operations` 不同：后者是**单次
//   定时仿真内**每个控制器允许的动作次数上限（随仿真重新开始），本模型是
//   **跨多次仿真累计**的寿命预算，状态 `TapLifeState` 由调用方保存并跨调用
//   传递；本模型是独立纯值模型，需要调用方手动逐个动作调用 `apply_operation`
//   接入，`run_regcontrol_timed*` 当前不会自动受机械寿命约束；
// - `apply_operation` 在动作前检查预算：操作次数已达上限返回
//   `OperationBudgetExhausted`；两者同时命中时优先报 `OperationBudgetExhausted`；
//   随后磨损预算 `<= 0`（含 0）或当前磨损已达/超过预算时直接返回
//   `WearBudgetExhausted`（零预算任何动作都不允许，包括极小磨损）；正预算时
//   本次动作后累计磨损超出预算返回 `WearBudgetExhausted`（允许恰好用完，
//   浮点比较容差为 `1e-12 * wear_budget`，相对该预算本身而不是固定绝对下限，
//   并把磨损钳制到预算）；
// - 任何拒绝都不改变原状态；
// - 不改变、也不据此推翻任何既有 OpenDSS 对照（OpenDSS 没有等价的机械寿命
//   模型，既有对照仍按原判据与旧证据保留）。

///|
/// 分接头机械寿命 / 磨损预算模型参数。
///
/// - `life_operations`：累计分接头操作次数上限（非负整数；0 表示一开始即耗尽）；
/// - `wear_budget`：累计磨损 / 行程预算（非负有限数，工程自定义单位；0 表示
///   任何一次动作都超出预算，`apply_operation` 直接拒绝且不改变状态）；
/// - `wear_per_operation`：每次分接头动作消耗的磨损量（正有限数）。
pub struct TapLifeModel {
  life_operations : Int32
  wear_budget : Double
  wear_per_operation : Double
}

///|
fn tap_life_finite(x : Double) -> Bool {
  x == x && x.abs() <= 1.0e308
}

///|
/// 构造机械寿命模型并校验参数；非法参数返回带字段名的错误信息。
pub fn TapLifeModel::new(
  life_operations : Int32,
  wear_budget : Double,
  wear_per_operation : Double,
) -> Result[TapLifeModel, String] {
  if life_operations < 0 {
    return Err("tap life: life_operations must be non-negative")
  }
  if !tap_life_finite(wear_budget) || wear_budget < 0.0 {
    return Err("tap life: wear_budget must be a non-negative finite number")
  }
  if !tap_life_finite(wear_per_operation) || wear_per_operation <= 0.0 {
    return Err("tap life: wear_per_operation must be a positive finite number")
  }
  Ok({ life_operations, wear_budget, wear_per_operation, })
}

///|
pub fn TapLifeModel::life_operations(self : TapLifeModel) -> Int32 {
  self.life_operations
}

///|
pub fn TapLifeModel::wear_budget(self : TapLifeModel) -> Double {
  self.wear_budget
}

///|
pub fn TapLifeModel::wear_per_operation(self : TapLifeModel) -> Double {
  self.wear_per_operation
}

///|
/// 一次动作被机械寿命预算拒绝的原因。
pub(all) enum TapLifeExhausted {
  OperationBudgetExhausted
  WearBudgetExhausted
}

///|
pub fn TapLifeExhausted::describe(self : TapLifeExhausted) -> String {
  match self {
    OperationBudgetExhausted => "tap life: operation budget exhausted"
    WearBudgetExhausted => "tap life: wear budget exhausted"
  }
}

///|
/// 机械寿命状态：模型 + 累计动作次数 + 累计磨损。纯值语义，跨调用保存。
pub struct TapLifeState {
  model : TapLifeModel
  operations : Int32
  wear : Double
}

///|
/// 初始状态（累计动作次数 0、累计磨损 0）。
pub fn TapLifeState::initial(model : TapLifeModel) -> TapLifeState {
  { model, operations: 0, wear: 0.0, }
}

///|
pub fn TapLifeState::model(self : TapLifeState) -> TapLifeModel {
  self.model
}

///|
/// 累计分接头动作次数。
pub fn TapLifeState::operations(self : TapLifeState) -> Int32 {
  self.operations
}

///|
/// 累计磨损量。
pub fn TapLifeState::wear(self : TapLifeState) -> Double {
  self.wear
}

///|
/// 剩余允许动作次数（不小于 0）。
pub fn TapLifeState::remaining_operations(self : TapLifeState) -> Int32 {
  let rem = self.model.life_operations - self.operations
  if rem > 0 {
    rem
  } else {
    0
  }
}

///|
/// 剩余磨损预算（不小于 0）。
pub fn TapLifeState::remaining_wear(self : TapLifeState) -> Double {
  let rem = self.model.wear_budget - self.wear
  if rem > 0.0 {
    rem
  } else {
    0.0
  }
}

///|
/// 是否已耗尽（动作次数达到上限或磨损达到预算）。
pub fn TapLifeState::exhausted(self : TapLifeState) -> Bool {
  self.operations >= self.model.life_operations ||
  self.wear >= self.model.wear_budget
}

///|
/// 剩余寿命比例（0..1）：取剩余动作次数比例与剩余磨损比例中的较小值；
/// 任一预算为 0 时返回 0。
pub fn TapLifeState::remaining_life_fraction(self : TapLifeState) -> Double {
  let by_ops = if self.model.life_operations > 0 {
    self.remaining_operations().to_double() /
    self.model.life_operations.to_double()
  } else {
    0.0
  }
  let by_wear = if self.model.wear_budget > 0.0 {
    self.remaining_wear() / self.model.wear_budget
  } else {
    0.0
  }
  let f = if by_ops < by_wear { by_ops } else { by_wear }
  if f < 0.0 {
    0.0
  } else if f > 1.0 {
    1.0
  } else {
    f
  }
}

///|
/// 申请一次分接头动作：预算足够则返回消耗后的新状态（恰好用完预算合法，
/// 返回状态 `exhausted()` 为真）；预算不足则返回拒绝原因且不改变原状态。
/// 先查次数上限（`OperationBudgetExhausted`）；磨损预算 `<= 0` 或已耗尽时任何
/// 动作都返回 `WearBudgetExhausted`；正预算的浮点容差为 `1e-12 * wear_budget`
/// （相对预算本身）。
pub fn TapLifeState::apply_operation(
  self : TapLifeState,
) -> Result[TapLifeState, TapLifeExhausted] {
  if self.operations >= self.model.life_operations {
    return Err(OperationBudgetExhausted)
  }
  let budget = self.model.wear_budget
  if budget <= 0.0 || self.wear >= budget {
    return Err(WearBudgetExhausted)
  }
  let tol = 1.0e-12 * budget
  let next_wear = self.wear + self.model.wear_per_operation
  if next_wear > budget + tol {
    return Err(WearBudgetExhausted)
  }
  let clamped = if next_wear > budget { budget } else { next_wear }
  Ok({ model: self.model, operations: self.operations + 1, wear: clamped, })
}
