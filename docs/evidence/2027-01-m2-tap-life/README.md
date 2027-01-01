# M2 分接头机械寿命模型（P2）证据（Unreleased，待发 0.6.20；基于 0.6.19；验证日期 2027-01-01）

## 目的与结论

为 M2 剩余项「分接头机械寿命模型」提供显式参数化、确定性、纯计算的工程近似模型
（`dist/tap_life.mbt`），与既有单次定时仿真的 `max_tap_operations` 动作次数上限区分，
并用白盒测试与可复现示例记录真实输出。

**结论：P2 完成。** 模型不是 OpenDSS / IEC 标准语义，不冒充任何厂商寿命曲线，也不据此
推翻既有 OpenDSS 对照；它只是本项目公开定义的「累计动作次数上限 + 每次动作磨损/行程预算
+ 剩余寿命读数」工程近似。**它是独立纯值模型，需调用方手动逐个动作调用 `apply_operation`
接入，`run_regcontrol_timed*` 当前不会自动受机械寿命约束**；且 0.6.19 已发布包不含此模型，
M2 暂留 SCOPE §5，待 0.6.20 发布后移入 §3 第 20 项。

## 模型契约

- `TapLifeModel::new(life_operations, wear_budget, wear_per_operation)`：
  - `life_operations : Int32` 非负（0 表示初始即耗尽）；
  - `wear_budget : Double` 非负有限（0 表示任何一次动作都超预算）；
  - `wear_per_operation : Double` 正有限（每次动作消耗的磨损量，工程自定义单位）；
  - 非法参数返回带字段名的错误字符串（负数 / NaN / 非正每次磨损均拒绝）。
- `TapLifeState::initial(model)` 纯值状态：`operations`（累计动作次数）、`wear`（累计磨损）；
  只读读数：`model()`、`operations()`、`wear()`、`remaining_operations()`、
  `remaining_wear()`、`exhausted()`、`remaining_life_fraction()`（取次数比例与磨损比例较小值，
  0..1；任一预算为 0 时为 0）。
- `apply_operation()`：纯函数，返回 `Result[TapLifeState, TapLifeExhausted]`：
  - 先查动作次数上限：已达上限 → `Err(OperationBudgetExhausted)`（与磨损同时命中时优先此原因）；
  - 磨损预算 `<= 0`（含 0）或当前磨损已达/超过预算 → 任何动作直接
    `Err(WearBudgetExhausted)`（零预算即使每次磨损极小如 `1e-13` 也拒绝，不再钳到 0 后放行）；
  - 正预算本次动作后累计磨损超过预算 → `Err(WearBudgetExhausted)`；恰好用完预算合法
    （浮点容差为 `1e-12 * wear_budget`，相对该预算本身而非固定 1.0 绝对下限，并把磨损钳制到预算）；
  - 拒绝时原状态不变（可在耗尽后重复调用验证）。
- 与 `max_tap_operations` 的区别：`max_tap_operations` 是单次 `run_regcontrol_timed`
  内每控制器的动作上限（随每次仿真重新开始）；`TapLifeState` 是**跨多次仿真累计**的寿命
  预算，由调用方保存并在每次动作前调用 `apply_operation`。示例 `examples/tap_life_demo`
  先跑 `max_tap_operations=100` 的 IEEE 34 常量负荷定时闭环（60 事件，`creg1a` 13 事件），
  再把 `creg1a` 事件依次送入两个寿命模型，输出见下。

## 实测输出

原始输出见 `tap_life_demo.txt`、`whitebox_tests.txt`。

示例 `examples/tap_life_demo` 输出（本机实测）：

```
timed_run max_tap_operations=100 events_total=60 creg1a_events=13
life_a applied=7 rejected=6 operations=7 wear=7 remaining_ops=13 remaining_wear=0 remaining_fraction=0 exhausted=true
life_b applied=10 rejected=3 operations=10 wear=5 remaining_ops=0 remaining_wear=95 remaining_fraction=0 exhausted=true
```

- 模型 A（`life_operations=20, wear_budget=7.0, wear_per_operation=1.0`）：磨损预算先耗尽，
  允许 7 次（`wear=7`）、拒绝后续 6 次，`remaining_ops=13`、`remaining_wear=0`、
  `remaining_fraction=0`、`exhausted=true`。
- 模型 B（`life_operations=10, wear_budget=100.0, wear_per_operation=0.5`）：动作次数预算
  先耗尽，允许 10 次（`wear=5`）、拒绝后续 3 次，`remaining_ops=0`、`remaining_wear=95`、
  `remaining_fraction=0`、`exhausted=true`。

## 白盒测试（6 条，`dist/tap_life_test.mbt`）

1. `tap life rejects invalid parameters`：负数次数 / 负磨损预算 / NaN 预算 / 0 每次磨损 /
   NaN 每次磨损均返回带字段名的错误。
2. `tap life enforces operation budget boundary`：`life_operations=2` 时第 1、2 次允许，
   第 2 次后 `remaining_operations=0`、`exhausted=true`、`remaining_life_fraction=0`；
   第 3 次返回 `OperationBudgetExhausted` 且原状态不变。
3. `tap life enforces wear budget boundary and exhaustion`：`wear_budget=2.0`、每次 1.0 时
   恰好用完预算合法，第 3 次返回 `WearBudgetExhausted`；`wear_budget=0` 初始耗尽、任何动作
   拒绝；`life_operations=0` 初始耗尽并优先报 `OperationBudgetExhausted`。
4. `tap life decrements deterministically and separates from timed max operations`：
   `life_operations=3` 限定 3 次、`wear=1.5` 后耗尽；回放 `max_tap_operations=100` 定时
   闭环产生的 4 个事件时只允许 3 次、第 4 次被 `OperationBudgetExhausted` 拒绝，验证其独立
   于单次仿真动作次数上限且跨调用累计。
5. `tap life zero budget rejects even minuscule wear and keeps state`：`wear_budget=0`、
   `wear_per_operation=1e-13` 时初始 `exhausted=true`，`apply_operation` 返回
   `WearBudgetExhausted` 且状态（操作次数 / 磨损 / 剩余预算）不变；`life_operations=0` 且
   预算 0 时优先 `OperationBudgetExhausted`。
6. `tap life relative wear tolerance scales with sub-unit budget`：预算 `1e-6`（<1）时，
   每次磨损 `budget + 5e-13`（相对超差 5e-7，旧绝对容差 1e-12 会误放行）被
   `WearBudgetExhausted` 拒绝且状态不变；每次磨损 `budget + 5e-19`（相对超差 5e-13 <
   `1e-12`）允许并钳制到预算，之后已耗尽再申请仍拒绝且状态不变。

## 文件

| 文件 | 内容 |
|---|---|
| `tap_life_demo.txt` | `moon run examples/tap_life_demo --target native` 原始输出 |
| `whitebox_tests.txt` | `moon test --target native --filter "*tap life*"` 原始输出（6/6 pass） |

## 复现

```sh
moon run examples/tap_life_demo --target native
moon test --target native --filter "*tap life*"
```

## 边界

- 本项目公开定义的工程近似模型，不是 OpenDSS / IEC 标准语义；没有第三方寿命曲线对照，
  也不把它当作外部通过性证据；不推翻、也不修改任何既有 OpenDSS 对照与旧证据；
- 磨损/行程单位为工程自定义；模型是纯累计预算 + 拒绝，不建模温度、负荷电流、机械老化
  曲线或检修恢复；调用方负责跨调用保存 `TapLifeState` 并手动逐个动作调用 `apply_operation`；
  `run_regcontrol_timed*` 当前不会自动受机械寿命约束，运行入口参数与停止状态语义未改
  （仍由 `max_tap_operations` 控制单次仿真上限）。
- 验证环境：2027-01-01，Windows 本机；`moon test --target native --filter "*tap life*"`
  6/6 pass；`examples/tap_life_demo` exit 0（输出见上，模型 A/B 数字未因边界修复变化）。
- 既有旧证据目录全部原样保留。
