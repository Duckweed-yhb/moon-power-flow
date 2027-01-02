# M2 定时闭环显式机械寿命约束入口证据（0.6.22；2027-01-02）

## 目的与结论

0.6.20 的分接头机械寿命模型（`TapLifeModel` / `TapLifeState`）是独立纯值模型，需调用方手动逐个动作接入，旧入口 `run_regcontrol_timed*` 不会自动受机械寿命约束。本轮将寿命约束显式接入定时调压闭环：

- 新增显式入口 `run_regcontrol_timed_with_life`（恒定负荷快照）与 `run_regcontrol_timed_with_profile_and_life`（带时变负荷剖面）；
- 保持旧入口 `run_regcontrol_timed` / `run_regcontrol_timed_with_profile` 的签名、行为、结果完全不变（新增只读字段为 `false` / `[]` / `[]`）；
- 寿命模型仍是本项目公开定义的工程近似，**不是 OpenDSS / IEC 标准语义**，不推翻任何既有 OpenDSS 对照，旧判定 / 容差 / 旧算例 / 旧证据不改。

**结论：显式寿命入口按契约落地——被拒动作不改档、不产生 `TimedTapEvent`、`operations` 不增、寿命状态不变，记录 `TimedLifeRejection` 并令该控制器终止于 `LifeOperationBudgetExhausted` / `LifeWearBudgetExhausted`（不复用 `OperationLimitReached`）；各控制器独立，返回 `life_states()` 可跨调用保存复用；新增 11 条白盒测试后四后端各 312/312（301 → 312）；旧入口回归锁定不变；全部受影响 OpenDSS 脚本与 `check-release.ps1` exit 0。**

## 1. API 契约与兼容性（`dist/regcontrol_timing.mbt`）

- `pub fn run_regcontrol_timed_with_life(net, topo, specs, zone, tol, max_iter, dt_sec, horizon_sec, max_tap_operations, life_states : Array[TapLifeState]) -> Result[TimedRegControlRun, RegControlErr]`
- `pub fn run_regcontrol_timed_with_profile_and_life(net, topo, specs, zone, tol, max_iter, dt_sec, horizon_sec, max_tap_operations, life_states : Array[TapLifeState], profile : TimedLoadProfile) -> Result[TimedRegControlRun, RegControlErr]`
- 参数校验：`life_states.length()` 必须等于 `specs.length()`，否则返回 `Err(Control("life_states: length must match specs length (got X, expected Y)"))`，不 panic。内部复用同一 `run_regcontrol_timed_impl`（新增可选 `life_states` 参数）。
- 结果 `TimedRegControlRun` 新增纯加性字段与 getters：
  - `life_enabled() : Bool`（旧入口为 `false`）；
  - `life_states() : Array[TapLifeState]`（顺序与 `specs` / 输入 `life_states` 一致；旧入口为 `[]`）；
  - `life_rejections() : Array[TimedLifeRejection]`（按发生顺序，每个控制器最多 1 条；旧入口为 `[]`）。
- 新增 `pub struct TimedLifeRejection` 与 getters：`tick` / `time_sec` / `controller_index` / `controller_name` / `from_tap` / `to_tap` / `reason : TapLifeExhausted`。
- 新增 `TimedControlStop::LifeOperationBudgetExhausted` / `LifeWearBudgetExhausted`；`describe()` 分别为 `"tap life: operation budget exhausted"` / `"tap life: wear budget exhausted"`（与 `TapLifeExhausted::describe` 一致，**不复用** `OperationLimitReached`）。

### 语义

- 仅在真正要改变档位（`after != before`）时调用 `TapLifeState::apply_operation()`：
  - 成功：更新该控制器寿命状态，照常改档、产生 `TimedTapEvent`、`operations += 1`；
  - 被拒（`OperationBudgetExhausted` / `WearBudgetExhausted`）：不改档、不产生事件、`operations` 不增、寿命状态不变；记录 1 条 `TimedLifeRejection`（`from_tap` 为当前档位、`to_tap` 为本来要尝试的下一档），该控制器立即终止（`stop_status` 为对应 life 变体，`dirs=0`，清空队列与 `armed`，后续采样拍不再尝试），并在拒绝拍同拍重采样提交终态（`elapsed_ticks` 即拒绝拍）。
- `operations` 只统计成功改档；`events` 只含成功动作。
- `finished` 语义与旧入口一致：恒定快照入口为 horizon 内所有控制器进入终止状态（`InBand` / 上下限 / `OperationLimitReached` / 两个 life 变体）；带剖面入口走满 `horizon_sec`，`finished` 表示最后采样拍全部终止（含寿命终止）。
- 各控制器寿命状态独立；零预算在首次到期动作即被拒（次数零 → `LifeOperationBudgetExhausted`，磨损零 → `LifeWearBudgetExhausted`）。
- 返回的 `life_states()` 是本次消耗后的状态，调用方可保存并传入下一次仿真继续累计；`specs` 也可用 `run.specs()` 延续档位。
- 带剖面入口的负荷倍率仍只作用于星形 `s` 与三角 `s_delta`（含 `LoadZip` 系数不变），不动并联导纳 / 线路 / 变压器 / 开关 / 根电压 / 源阻抗；白盒锁定输入网络不被改写、末拍解网络负荷按末点倍率缩放、变压器变比仅由档位决定。

## 2. 白盒测试（11 条，`dist/regcontrol_timing_life_test.mbt`，四后端 301 → 312）

1. `timed life stops at operation budget without extra events`：预算 2 → 2 事件（tick 0/1）、终档 2、`stop=LifeOperationBudgetExhausted`、`finished=true`、`elapsed_ticks=2`；拒绝 1 条 tick 2 `2->3`、原因文案与 `describe()` 一致；无第 3 事件；寿命状态 ops 2 / wear 2。
2. `timed life stops at wear budget`：`wear_budget=1.5, per=1.0` → 1 次成功后拒绝（tick 1 `1->2`）、`stop=LifeWearBudgetExhausted`、状态不变（ops 1 / wear 1.0）。
3. `timed life zero budgets reject before any tap change`：次数零 / 磨损零分别对应两个 life 停止变体；0 事件、档位 0、ops 0、状态 0、`elapsed_ticks=0`。
4. `timed life rejection leaves state unchanged and is repeatable`：已耗尽状态两次独立运行均 0 事件、拒绝 tick 0、状态保持 2 / 2。
5. `timed life state accumulates across runs`：首次 1 s 动作 1 次（`finished=false`）；第二次传入返回 specs 与 `life_states()` 再动作 1 次后拒绝（tick 1 `2->3`），累计 ops 2 / wear 2 耗尽。
6. `timed life keeps controllers independent`：两独立支路控制器；A 预算 1 → 1 事件后拒绝 tick 1；B 的事件序列 / 终档 / 停止状态与无寿命旧入口基线逐事件一致（正常入带）。
7. `timed life with profile entry stops on rejection and runs to horizon`：恒定倍率 1.0 剖面与恒定入口逐事件一致（3 事件、终档 3、拒绝 tick 3）但走满 30 s（`sweeps=34`）；分段常数 `(0,1.15),(10,0.85)` 下预算 2 在 tick 2 拒绝后 `t=10` 不再动作（2 事件、终档 2、`sweeps=23`）；输入网络不变、末拍负荷按 0.85 缩放、变压器变比 `1+2*0.00625`。
8. `timed life entries reject mismatched life state length`：两入口 `life_states` 为空 / 过多均返回含 `life_states` 与 `specs length` 的结构化错误。
9. `timed life with sufficient budget matches old entries`：预算充足时恒定与带剖面新入口的事件 / 档位 / `operations` / `elapsed_ticks` / `sweeps` / 停止原因与旧入口完全一致，旧入口新字段为 `false` / `[]` / `[]`。
10. `timed life IEEE 34 explicit entry bounds creg1a only`：仅 creg1a 3 次预算 → 3 事件、终档 3、第 4 次到期拒绝（tick 21、`3->4`、`OperationBudgetExhausted`）；其余控制器继续正常终止且非 life 停止；寿命状态逐控制器与 `operations` 一致。
11. `timed regcontrol old entries keep life fields empty`：旧入口 IEEE 34 60 事件、终态 `13/5/5/12/13/12`、`elapsed_ticks=67`、`sweeps=29` 锁定；恒定与带剖面旧入口新字段均空。

白盒结果：`--filter "*timed life*"` 10/10（`whitebox_timed_life_tests.txt`）、`--filter "*old entries keep life fields empty*"` 1/1（`whitebox_old_entry_fields.txt`）、`--filter "*timed regcontrol*"` 7/7（`whitebox_timed_control_tests.txt`）；四后端各 **312/312**（`tests_four_backends.txt`）。

## 3. 新示例 `examples/ieee34_timed_life_demo`（`ieee34_timed_life_demo.txt`）

- 真实 IEEE 34 Mod 2、`dt=1 s`、`horizon=120 s`、`max_tap_operations=100`、`tol=1e-10`、`max_iter=300`、`ieee34_regcontrol_specs()`；寿命预算：
  - `creg1a`：`(4, 2.0, 1.0)` → 2 次动作后磨损用完，第 3 次到期动作被拒（`LifeWearBudgetExhausted`，`t=19` `2->3`）；
  - `creg1b`：`(2, 100.0, 1.0)` → 2 次动作后次数用完，第 3 次到期动作被拒（`LifeOperationBudgetExhausted`，`t=19` `2->3`）；
  - `creg1c` / `creg2a` / `creg2b` / `creg2c`：`(100, 1000.0, 1.0)` 预算充足。
- 首跑：53 事件、2 条拒绝、`finished=true`、`elapsed_ticks=60`、`sweeps=22`；终态抽头 `2/2/5/16/16/12`；停止原因 `creg1a=wear`、`creg1b=operation`，其余 `in compensation band` / `at upper tap limit`；寿命状态逐控制器 `ops=wear=2/2/5/16/16/12`。
- 第二次运行传入返回的 `run.specs()` 与 `run.life_states()`（horizon 25 s）：0 事件、2 条拒绝（`t=15` 两个控制器各 1 条，原因与首次一致）、`finished=true`、`elapsed_ticks=15`，6 个寿命状态 ops / wear 逐一不变（`unchanged=true`）。
- CI examples job 新增 `moon run examples/ieee34_timed_life_demo --target native` 步骤。

## 4. 旧入口回归与外部脚本复跑

- 旧入口锁定：`dist/regcontrol_timing_test.mbt` 同拍重采样 IEEE 34 回归仍 60 事件、终态 `13/5/5/12/13/12`、`elapsed_ticks=67`、`sweeps=29`；新测试 `timed regcontrol old entries keep life fields empty` 锁定旧入口恒定/带剖面新字段为空。
- `regression_timed_opendss.txt`（均 exit 0、数字不变）：
  `check_ieee34_timing_opendss.py`（60/60 零偏移一致）、`check_ieee34_timing_profile_opendss.py`（46/46）、`check_ieee34_timing_step_opendss.py`（53/53）、`check_oltc_opendss.py`、`check_ieee13_regcontrol_samefeeder_opendss.py`、`check_ieee13_regcontrol_opendss.py`（`KNOWN-DIFFERENCE`）、`check_regcontrol_ct_rating_opendss.py`、`check_ieee34_opendss.py`、`check_ieee123_full.py`。跑完已 `git restore --` 两个可能被改写 Python 版本字段的旧 `baseline.json`（`docs/evidence/2026-12-19-ieee34/baseline.json`、`docs/evidence/2026-12-19-xfm1-regcontrol/baseline.json`）。

## 5. 门禁与环境

- `moon fmt --check`、`moon check --target all --deny-warn`、`powershell -File scripts/check-release.ps1`（`release consistency OK: Duckweed/moon-power-flow@0.6.22`）全部 exit 0，见 `gates.txt`。
- 环境：Windows 本机；Python 3.13.5；`opendssdirect.py 0.9.4`（DSS C-API 0.14.5 rev 87d85c26 / OpenDSS SVN 3723）；`moon 0.1.20261207 (454d7df 2026-12-07)`；`moon.mod` 版本 `0.6.22`；HEAD 与工作区状态见 `environment.txt`（生成于提交前）。
- 四后端测试：native / js / wasm-gc / wasm 各 312/312（`tests_four_backends.txt`）。

## 6. 边界（如实保留）

- 分接头寿命模型（`TapLifeModel`）是项目公开定义的工程近似（累计动作次数上限 + 磨损 / 行程预算），**不是 OpenDSS / IEC 标准语义**，也没有第三方寿命曲线对照；不推翻任何既有 OpenDSS 对照。
- 旧入口 `run_regcontrol_timed` / `run_regcontrol_timed_with_profile` 仍由调用方手动接入寿命状态；只有新显式入口 `run_regcontrol_timed_with_life` / `run_regcontrol_timed_with_profile_and_life` 自动应用寿命约束。
- 寿命终止后该控制器在本轮仿真内不再尝试改档（每控制器最多 1 条 `TimedLifeRejection`）；不建模老化曲线、温度、检修复位等；跨调用只累计 `TapLifeState`（ops / wear）。
- 带剖面倍率仍是全局统一倍率，只缩放 `s` / `s_delta`（含 `LoadZip` 系数不变），不是逐负荷/逐相时间表；外部严格对照仍为恒定 60/60、线性 46/46、分段常数阶跃 53/53 三条曲线，不声称任意阶跃曲线一致；未建模 EMT / 动态 / 逐负荷时间表。
- 本轮未修改求解器核心、容差、旧算例输入、旧判定数字或旧证据；未向旧证据目录写入新数字。
