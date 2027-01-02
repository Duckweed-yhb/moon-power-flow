# Changelog

本项目遵循 [Keep a Changelog](https://keepachangelog.com/zh-CN/1.1.0/) 与语义化版本。

## [0.6.22] - 2027-01-02

### 新增（M2 分接头机械寿命约束接入定时调压闭环）

- 新增显式寿命入口 `run_regcontrol_timed_with_life`（恒定负荷快照）与 `run_regcontrol_timed_with_profile_and_life`（带时变负荷剖面）（`dist/regcontrol_timing.mbt`）：参数在 `max_tap_operations` 后接 `life_states : Array[TapLifeState]`（带剖面版在最后接 `profile`），长度必须等于 `specs` 长度，否则返回 `Err(Control(...))`（含 `life_states` 与 `specs length` 原因）；内部复用同一 `run_regcontrol_timed_impl`。旧入口 `run_regcontrol_timed` / `run_regcontrol_timed_with_profile` 的签名、行为与结果完全不变。
- `TimedRegControlRun` 新增纯加性字段 `life_enabled` / `life_states` / `life_rejections`（旧入口分别为 `false` / `[]` / `[]`）；新增 `TimedLifeRejection`（`tick` / `time_sec` / `controller_index` / `controller_name` / `from_tap` / `to_tap` / `reason` + getters）与 `TimedControlStop::{LifeOperationBudgetExhausted, LifeWearBudgetExhausted}`，`describe()` 为 `"tap life: operation budget exhausted"` / `"tap life: wear budget exhausted"`（与 `TapLifeExhausted::describe` 一致，不复用 `OperationLimitReached`）。
- 语义：每次真正改档（`after != before`）前调用 `TapLifeState::apply_operation`。成功则更新该控制器寿命状态并照常改档 / 记 `TimedTapEvent` / `operations += 1`；被拒（`OperationBudgetExhausted` 或 `WearBudgetExhausted`）则不改档、不产生事件、`operations` 不增、寿命状态不变，记录一条 `TimedLifeRejection`，该控制器立即终止（`stop_status` 为对应 life 变体，后续采样拍不再尝试），并在拒绝拍同拍重采样提交终态（`elapsed_ticks` 即拒绝拍；带剖面版仍走满 `horizon_sec`，`finished` 为最后采样拍全部终止）；`operations` 只统计成功改档。各控制器寿命状态独立；零预算在首次到期动作即被拒（次数零→`LifeOperationBudgetExhausted`，磨损零→`LifeWearBudgetExhausted`）；返回的 `life_states()` 可保存并跨多次仿真继续传入累计；带剖面倍率仍只作用于星形 `s` 与三角 `s_delta`（含 `LoadZip`），不动并联导纳 / 线路 / 变压器 / 开关 / 根电压 / 源阻抗。分接头寿命模型仍是本项目公开定义的工程近似，非 OpenDSS/IEC 标准语义，不推翻旧对照。
- 新增白盒测试 11 条（新文件 `dist/regcontrol_timing_life_test.mbt`，四后端 301 → **312/312**）：次数耗尽、磨损耗尽、零预算、拒绝不改状态且可重复、拒绝不改档且无事件、跨调用保存状态累计、控制器独立（与无寿命基线逐事件一致）、恒定 + 剖面两入口（恒定倍率 1.0 与恒定入口逐事件一致；非平凡分段常数剖面倍率变化后终止不动作；输入网络不被改写、末拍负荷按末点倍率缩放、变压器变比仅由档位决定）、参数长度不匹配拒绝（两入口）、新枚举 `describe()` 与原因文案一致、预算充足时新旧入口（恒定与带剖面）结果完全一致且旧入口新字段为空、IEEE 34 仅 creg1a 3 次预算（恰好 3 事件 / 终档 3 / 拒绝 tick 21 `3->4`，其余控制器继续正常终止）、旧入口 IEEE 34 回归锁定（60 事件、终态 13/5/5/12/13/12、`elapsed_ticks=67`、`sweeps=29`）。
- 新增示例 `examples/ieee34_timed_life_demo` 与证据 `docs/evidence/2027-01-02-m2-tap-life-timed/`（README、示例输出、白盒输出、旧入口回归输出、四后端测试与门禁、环境）；CI examples job 新增该示例运行步骤。
- 回归：`check_ieee34_timing_opendss.py`（60/60）、`check_ieee34_timing_profile_opendss.py`（46/46）、`check_ieee34_timing_step_opendss.py`（53/53）、OLTC / M8 / M3 / IEEE34 static / IEEE123 全模型脚本、`scripts/check-release.ps1` 全部通过；旧判定 / 容差 / 旧算例 / 旧证据不改。
- 文档：`docs/SCOPE.md` 校准行、§3 第 20 项与 §5 历史；`docs/ROADMAP.md` M2 行与发布行；`docs/VERIFICATION.md` 新增 §3.15 并更新测试计数与 §6；`README.md`、`README_EN.md`、`DELIVERY.md`、`CONTRIBUTION.md` 0.6.22 说明与测试数；`docs/QUARTERLY-2026-11_2027-01.md` 当前版证据校准到 0.6.22（历史段保留）；`moon.mod` 更新为 `0.6.22`（2027-01-02 发布）。

## [0.6.21] - 2027-01-02

### 新增（M2 分段常数阶跃剖面真实外部严格对照）

- 新增分段常数（阶跃）负荷剖面示例 `examples/ieee34_timed_step_demo` 与严格外部对照 `scripts/check_ieee34_timing_step_opendss.py`（opendssdirect 0.9.4，无桩，exit 0）：IEEE 34 Mod 2、`dt=1s`、`horizon=120s`、`max_tap_operations=100`、`tol=1e-10`、`max_iter=300`；剖面为分段常数 `1.0`（t=0..40 s）→ `0.93`（t=40..80 s）→ `0.86`（t=80..120 s），两步降负荷使动作序列与终态区别于恒定快照基线（60 事件、终态 `13/5/5/12/13/12`）与线性斜坡（46 事件、终态 `10/4/3/10/9/10`）。OpenDSS 侧仍用 `LoadShape.default` `npts=121`、`sinterval=1`、`PMult=[f(1),…,f(120),f(0)]`（实测 daily 索引 t=0 读末点）并回读校验 PMult 与 `t=40 -> 0.93`、`t=80 -> 0.86`；t=0 预采样总有功 `-1801.747190 kW`（与恒定/线性对照一致），采样总有功 `t=40 s -1841.387790 kW`、`t=80 s -1751.210541 kW`、`t=120 s -1742.814276 kW` 证明阶跃曲线生效；`set mode=daily → stepsize=1s → number=1 → controlmode=time` 回读断言不变。结果：**53/53 事件（时刻 + 控制器 + from/to 档位）零偏移严格一致**、终态抽头 `11/4/4/9/10/11` 一致；库内 `finished=true`、`elapsed_ticks=120`、`sweeps=147`、53 事件；旧恒定 60/60 与线性 46/46 脚本/判定/证据原样保留。
- 证据：`docs/evidence/2027-01-m2-hardening/`（README、新脚本输出、示例输出、白盒输出、旧对照/回归脚本复跑、四后端测试与门禁、环境）；CI examples job 新增 `check_ieee34_timing_step_opendss.py` 步骤。

### 测试（新 API 边界与鲁棒性白盒，294 → 300）

- 新增 6 条白盒测试（`dist/regcontrol_load_profile_test.mbt` 4 条 + `dist/tap_life_test.mbt` 2 条，四后端 294 → **300/300**）：单点剖面与首尾钳制（含首点不在 0、负时间、±Inf、NaN 时间确定性钳到首点）、0 与极大/极小合法倍率（1e308 / 1e-300）取值；±Inf 时间/倍率拒绝与 100001 点表上限拒绝；闭环零负荷与 1e-300 极小倍率运行、输入网络不被改写、末拍缩放、1e308 极大倍率返回结构化错误而非 panic；旧入口 `run_regcontrol_timed` 5 字段回归锁定（终态 [4]、4 事件、`elapsed_ticks=3`、`sweep_count=5`、`operations=[4]`）；分接头寿命 ±Inf/负每次磨损拒绝、极小每次磨损（1e-300 预算 3e-300）、接近预算（0.999999999999）、相对容差内超预算钳制、累计浮点误差（0.1×3 钳到 0.3）、纯值状态不变性与零预算优先级。
- 首轮 6 条边界审查本身未改实现代码；升台阶探索曲线根因随后定位为实现缺陷并修复（见下）；未改求解器核心、容差、旧算例输入、旧判定或旧证据；`moon.mod` 更新为 `0.6.21`（2027-01-02 发布）。
- 文档：`docs/VERIFICATION.md` 新增 §3.14（阶跃外部对照真实数字与边界白盒）并更新测试计数；`docs/SCOPE.md` §3 第 20 项补充阶跃证据与边界、校准行；`docs/ROADMAP.md` 更新 M2 行与发布说明；`DELIVERY.md`、`README.md`、`README_EN.md`、`CONTRIBUTION.md` 测试数 301 与调用方式。

### 修复（升台阶探索曲线控制队列语义；2027-01-02）

- 根因定位并修复：探索性升台阶曲线（A：`1.0→1.06@30 s→0.94@75 s`；B：`1.0→1.03@30 s→0.90@75 s`）的 1–4 事件差不是浮点精度或负荷缩放误差（关键拍库内/OpenDSS 补偿电压差 `0.00058~0.00064 V`，距 band 边界余量 `+0.0225 / -0.0422 V`，两侧入带/出带判断一致），而是旧 `dist/regcontrol_timing.mbt` 的简化 `pending_dir`/`pending_since`/`blocked_until` 未实现 OpenDSS `RegControl.Sample` / `DoPendingAction` TIMEDRIVEN 队列语义：`DoPendingAction` 每次动作后按 `TapDelay` 推入的后续队列项不保存句柄（`ControlActionHandle` 只跟踪 Delay 动作），回带时 `Sample` 清 `PendingTapChange` 并删除的只能是旧句柄，无法删除该后续项；若控制器短暂回带后又在 TapDelay 到期前被其他控制器动作再次推出带，该后续项仍会动作（如 A 的 OpenDSS `creg1a 14->15` 在 t=43 s，而不是旧库重新起算 Delay 的 t=57 s）。源码依据为 dss_capi master（commit `f5728aec36becd20c19ad2dfc98fa8cf181f8835`）`RegControl.pas` `DoPendingAction`/`Sample`、`ControlQueue.pas` `Push`/`DoActions`、`Solution.pas` `SolveSnap`/`Sample_DoControlActions`。
- 修复：`dist/regcontrol_timing.mbt` 按 OpenDSS 源码头实现 `armed` / 可取消 handle Delay（`handle_live`/`handle_due`）/ 不保存句柄的 TapDelay 后续动作（`orphan_dues`）队列状态，并在所有控制器入带时仍消费到期队列项（`pending=0` 仅清 `Armed`、不动作）。修复前 A strict False（首分歧 `event[43]`：OpenDSS t=43 `creg1a 14->15` vs 旧库下一事件 t=44 `creg2a 7->8`，终态相同；旧库 sweeps=157）、B OpenDSS 68 vs 旧库 72 事件（首分歧 `event[39]`：OpenDSS t=41 `creg1a 13->14` vs 旧库 t=42 `creg2a 6->7`，终态相同）；修复后 A **75/75**（sweeps=156）、B **68/68**（sweeps=153）均 strict True；受控扰动 `1.062`（无短暂回带）旧/新均 75/75 一致，`1.058`（窄回带）旧库 75 vs OpenDSS 73、修复后 **73/73** 一致。已通过的恒定 60/60、线性 46/46、两步降阶 53/53 与旧判定/容差/旧验收证据均不变。
- 新增白盒回归 1 条（`dist/regcontrol_load_profile_test.mbt`：`timed regcontrol OpenDSS stale TapDelay queue upstep regression`，A/B 两剖面事件数、终态与关键事件 t=43/69/90 s），四后端 300 → **301/301**（本机实测，2027-01-02）。
- 证据：`docs/evidence/2027-01-m2-hardening/upstep-probe/`（`README.md`、`pre_fix_upstep_probe.txt`、`post_fix_upstep_probe.txt`、`library_upstep_A.txt`、`library_upstep_B.txt`、`whitebox_upstep_regression.txt`、`opendss_source_excerpt.txt`、`environment.txt`）；诊断脚本 `scripts/diagnose_ieee34_timing_upstep_opendss.py` 与示例 `examples/ieee34_timed_upstep_probe` 明确为诊断记录、非通过性门禁，不接入 CI 门限；根目录原验收证据不改。
- 回归：`moon fmt --check`、`moon check --target all --deny-warn`、四后端各 301/301、`check_ieee34_timing_opendss.py`（60/60）、`check_ieee34_timing_profile_opendss.py`（46/46）、`check_ieee34_timing_step_opendss.py`（53/53）、OLTC/M8/M3/IEEE34 static/IEEE123 全模型回归与 `scripts/check-release.ps1` 全部通过；旧 `baseline.json` 若被改写已还原。

## [0.6.20] - 2027-01-01

### 新增（M2 剩余两项：时变负荷剖面与分接头机械寿命模型；M2 已随 0.6.20 发布并移入 SCOPE §3 第 20 项）

- 新增显式时变负荷剖面 API（`dist/timed_load_profile.mbt`）：`TimedLoadInterp::{PiecewiseConstant, Linear}`、`TimedLoadPoint::new(time_sec, multiplier)`、`TimedLoadProfile::new(interp, points)`（至少 1 点、最多 100000 点、时间严格递增、时间非负有限、倍率非负有限；非法参数返回带原因错误）、`multiplier_at(time_sec)`（首点前取首点、末点后保持末点；分段常数段起点生效；线性相邻点间插值）；新增入口 `run_regcontrol_timed_with_profile`（`dist/regcontrol_timing.mbt`）：每个采样拍按 `multiplier_at(tick·Δt)` 缩放每条母线星形负荷 `s` 与三角支路负荷 `s_delta`（含 `LoadZip` 电压特性系数不变；不动 `y_shunt`/`y_shunt_matrix`、线路、变压器、开关、根电压与源阻抗）后重解并评估控制器，保留 0.6.19 同拍控制迭代/重采样与 Delay 起算语义；带剖面运行走完 `horizon_sec`（不提前终止），`finished` 表示最后采样拍全部终止；旧入口 `run_regcontrol_timed` 行为/结果/API 不变。
- 新增严格外部对照 `scripts/check_ieee34_timing_profile_opendss.py`（opendssdirect 0.9.4 实测，无桩，exit 0）与 `examples/ieee34_timed_profile_demo`：IEEE 34 Mod 2、线性剖面 t=0 1.0 → t=60 0.85 后保持到 120 s、`dt=1s`、`horizon=120s`；OpenDSS 侧把 `LoadShape.default` 改为 `npts=121`、`sinterval=1`、`PMult=[f(1),…,f(120),f(0)]`（实测 daily LoadShape 索引 t=0 取末点、t=k 取第 k 个点），按 `mode=daily → stepsize=1s → number=1 → controlmode=time` 并在 t=0 预采样对齐：**46/46 事件（时刻 + 控制器 + from/to 档位）零偏移严格一致**、终态抽头 `10/4/3/10/9/10` 一致（末事件 `creg2c 9->10` t=48 s；库内 `elapsed_ticks=120`、`sweeps=141`、`finished=true`）。既有 `scripts/check_ieee34_timing_opendss.py` 恒定快照对照复跑仍 60/60 零偏移一致。
- 新增分接头机械寿命 / 磨损预算模型 `dist/tap_life.mbt`：`TapLifeModel::new(life_operations, wear_budget, wear_per_operation)`（负次数 / 负或非有限磨损预算 / 非正或非有限每次磨损拒绝）；纯值 `TapLifeState::initial` + `apply_operation() -> Result[TapLifeState, TapLifeExhausted]`（先查次数上限；磨损预算 `<= 0` 或当前磨损已达/超过预算时任何动作直接 `WearBudgetExhausted`；正预算允许恰好用完、容差 `1e-12 * wear_budget` 相对预算本身并钳制到预算；拒绝不改状态；同时命中优先 `OperationBudgetExhausted`），读数 `operations` / `wear` / `remaining_operations` / `remaining_wear` / `exhausted` / `remaining_life_fraction`；与单次仿真 `max_tap_operations` 区分（跨调用累计，由调用方保存状态）；**独立纯值模型，需调用方手动逐个动作接入，`run_regcontrol_timed*` 当前不会自动受机械寿命约束**；示例 `examples/tap_life_demo` 输出模型 A 7 允许/6 拒绝、模型 B 10/3。**本项目公开定义的工程近似模型，不冒充 OpenDSS/IEC 标准语义，不推翻既有对照。**
- 修复（P2 边界，2027-01-01）：`wear_budget <= 0` 时 `apply_operation` 直接返回 `WearBudgetExhausted`（零预算 + 极小磨损 `1e-13` 不再被允许并钳到 0；次数预算同时耗尽时保持先 `OperationBudgetExhausted`）；正预算容差由固定 `1e-12 * max(budget, 1.0)` 改为相对预算本身 `1e-12 * wear_budget`，不再对 <1 预算使用绝对下限；`wear >= budget` 已耗尽后再申请也拒绝且状态不变。
- 新增白盒测试 10 条：`dist/regcontrol_load_profile_test.mbt` 4 条（点表/范围校验、分段常数与线性边界、非平凡负荷变化改变事件与确定性、IEEE 34 线性剖面 46 事件回归）与 `dist/tap_life_test.mbt` 6 条（非法参数、次数预算边界、磨损预算边界与耗尽、与 `max_tap_operations` 区别 + 事件回放、零预算+极小磨损拒绝与状态不变、<1 预算相对容差边界）；四后端 284 → **294/294**（本机实测，2027-01-01）。
- 证据：`docs/evidence/2027-01-m2-load-profile/`（README、新脚本输出、demo 输出、白盒输出、旧恒定对照复跑）；`docs/evidence/2027-01-m2-tap-life/`（README、demo 输出、白盒输出）；`docs/evidence/2027-01-quarter-final/`。CI examples job 新增新对照脚本步骤与 `examples/tap_life_demo` 运行步骤。
- 文档：`docs/VERIFICATION.md` 新增 §3.12 / §3.13 并更新测试计数 / 容差表 / §6 / 全量重跑清单；`docs/SCOPE.md` M2 现状更新（**M2 两项已随 0.6.20 发布并移入 §3 第 20 项**，校准行同步）；`docs/ROADMAP.md` M2 行与0.6.20行；`README.md`、`README_EN.md`、`DELIVERY.md`、`CONTRIBUTION.md` 0.6.20说明与测试数；新增 `docs/QUARTERLY-2026-11_2027-01.md`；`moon.mod` 版本号更新为 **0.6.20**（已发布）。
- 回归：未改求解器核心、容差、旧算例输入、旧 check 脚本判定数字或旧证据；四后端 294/294；`moon fmt --check`、`moon check --target all --deny-warn`、受影响 OpenDSS 对照（新旧时序、OLTC/RegControl 回归）与 `scripts/check-release.ps1` 通过；旧 `baseline.json` 若被改写已还原。

## [0.6.19] - 2026-12-31

### 修复（M2：真秒级时序根因修复与严格对照；M2 仍留 SCOPE §5）

- 根因：OpenDSS `TSolutionObj.SolveSnap`（`Common_Solution.pas`）在同一时间步内循环控制迭代——每轮 `SolveCircuit` 后 `CheckControls` → `Sample_DoControlActions` 采样全部控制器并执行 `actionTime <= t` 的动作（`Common_ControlQueue.pas` `DoActions` → `DoPendingAction`）；动作后同一 t 重新求解并再次采样全部控制器，因另一控制器动作而刚出带的控制器其 `ComputeTimeDelay`（`Controls_RegControl.pas`；`IsInverseTime=false` 返回 `TimeDelay`）推到 `t + Delay`，从该 t 起算。旧 `run_regcontrol_timed` 每 tick 只在动作前采样一次（动作后到下一 tick 才重新评估），这类重新武装的 Delay 从 `t+1` 起算，导致 `creg1c 4->5`（49 vs 50 s）与 `creg1b 4->5`（67 vs 68 s）晚 1 s。
- 修复：`dist/regcontrol_timing.mbt` 的 `run_regcontrol_timed` 主循环内加同 tick 控制迭代：同一采样拍内「评估全部控制器 → 执行到期动作 → 若动作则重解并 `sweep`（`sweeps += 1`）→ 再次评估」，直到一拍内无动作；`same_tick_iters > 10000` 报错。原有语义（`max_tap_operations`、`blocked_until` / TapDelay、`pending_since` / Delay、`in_band` / `stop` / `v_comp`、`finished`、`elapsed_ticks`、`elapsed_sec`）不变，未改求解器核心与容差。
- 严格对照（`scripts/check_ieee34_timing_opendss.py`，opendssdirect 0.9.4 实测，无桩，exit 0）：IEEE 34 Mod 2、`dt=1s`、`horizon=120s`；OpenDSS 显式将 `LoadShape.default` 24 点 `PMult` 设为 1.0，按 `set mode=daily` → `set stepsize=1s` → `set number=1` → `set controlmode=time` 设置。结果：**60/60 事件（时刻 + 控制器 + from/to 档位，零偏移）严格一致**、终态抽头一致 `13/5/5/12/13/12`；`creg1c 4->5` 在 49 s、`creg1b 4->5` 在 67 s；修复前为 50 s / 68 s（`elapsed_ticks=69`、`sweeps=28`），修复后 `elapsed_ticks=67`、`sweeps=29`、`finished=true`。时间原点约定：`SolveDaily` 先 `IncrementTime` 再求解，标准 daily 循环首次采样在 t=1 s；脚本用 t=0 预采样（`SolveNoControl()` + `SampleDoControlActions()`，不推进时间）对齐库内 `tick * dt` 口径，标准 daily 循环在统一 -1 s 时间原点差下同样 60/60 一致（时间戳定义差，非事件差）。
- 新增 `examples/ieee34_timed_demo`（打印 6 个终档、`meta` 与 60 条 `event` 行）与 `scripts/check_ieee34_timing_opendss.py`；CI examples job 新增该脚本步骤。
- 新增白盒测试 1 条（`dist/regcontrol_timing_test.mbt`，四后端 283 → **284**）：`timed regcontrol resamples same tick like OpenDSS SolveSnap`，断言 60 事件、终档 `13/5/5/12/13/12`、`elapsed_ticks=67`、`sweep_count=29`、`creg1c 4->5` t=49 s、`creg1b 4->5` t=67 s；原有 4 条定时控制测试仍全过。
- 文档：`docs/VERIFICATION.md` 新增 0.6.19 根因修复与严格 60/60 对照段（§3.10 前）并更新容差表 / §6 / 测试计数；`docs/SCOPE.md` 更新校准行与 §5 M2 剩余项（**原「动作时刻 + 档位逐次一致」严格判据已达到，但真实负荷曲线 / 机械寿命模型未做，M2 仍留 §5、未移入 §3**）；`docs/ROADMAP.md` 更新 M2 行与发布 / tag 行；`README.md`、`README_EN.md`、`DELIVERY.md`、`CONTRIBUTION.md`、`moon.mod` 0.6.19；证据 `docs/evidence/2026-12-31-m2-timing-strict/`。
- 边界：只覆盖恒定负荷快照（`LoadShape.default` 全 1.0）、单一 120 s 时间轴、Δt=1 s、IEEE 34 Mod 2；真实负荷曲线 / 事件级负荷变化与分接头机械寿命模型未做；旧 0.6.15 探查脚本 `probe_ieee34_timing_opendss.py`、旧证据目录与旧判定数字原样保留。
- 回归：未改求解器核心、容差、旧算例输入、旧 check 脚本判定数字或旧证据；四后端 284/284；`moon fmt --check`、`moon check --target all --deny-warn`、`scripts/check-release.ps1`、新脚本与既有对照脚本复跑通过；旧 `baseline.json` 若被改写已还原。

## [0.6.18] - 2026-12-31

### 新增（关闭 M5：OLTC 控制器外部对照）

- 新增原创合成两母线 OpenDSS 算例 `cases/oltc/oltc_{raise,raise_one_move,lower,limit_high,limit_low}.dss` 与说明 `cases/oltc/README.md`：源 100 kVA 三相 / 230 V LN（0.39837168 kV LL），变压器漏阻抗 `0.03 + j0.05 p.u.`（`XHL=5.0`、`%Rs=[1.5, 1.5]`），三相平衡恒功率负荷 `0.28 + j0.09 p.u.`（28 kW + j9 kvar，`model=1`），档位 −6…+6 每档 2%（`NumTaps=12 MinTap=0.88 MaxTap=1.12`），每场景一台 `RegControl.oltc`（`winding=2`、`PTRatio=1`、`R=X=0` 无 LDC、`MaxTapChange=1`、`controlmode=static`），`VReg=target×230 V`、`Band=2×band×230 V`。
- 新增 MoonBit 侧同网同参数示例 `examples/oltc_opendss_demo`（调用 `run_oltc`，输出五个场景的终档、受控母线电压、入带、动作次数、停止状态）与对照脚本 `scripts/check_oltc_opendss.py`（opendssdirect 0.9.4 实测，无桩，exit 0）。实测 5 场景：
  - `raise`（源 1.0 p.u.、目标 1.03±0.01、max_moves=12）：两侧终档 +2，电压 OpenDSS 1.026336814 / 本库 1.027385697 p.u.（|dV| 1.049e-03），InBand；
  - `raise_one_move`（目标 1.01±0.01、max_moves=1）：两侧 +1，1.006599572 / 1.007129609 p.u.（|dV| 5.300e-04），恰好一次调档入带；
  - `lower`（源 1.05 p.u.、目标 0.99±0.01）：两侧 −2，0.996009754 / 0.994970813 p.u.（|dV| 1.039e-03），InBand；
  - `limit_high`（目标 1.15±0.01 不可达）：两侧 +6，1.105285781 / 1.108314294 p.u.（|dV| 3.029e-03），AtUpperLimit；
  - `limit_low`（源 1.05 p.u.、目标 0.80±0.01 不可达）：两侧 −6，0.913008933 / 0.909736579 p.u.（|dV| 3.272e-03），AtLowerLimit；
  - 末行：`M5 OLTC criterion: PASS - 5 scenarios, max |dtap|=0 (criterion 0), max |dV|=3.272e-03 pu (criterion 0.02 pu); deadband / limits / max-moves scenario exercised, MaxTapChange=1`。按 SCOPE §5 M5 原判据（档位差 0、电压 ≤0.02 p.u.）达标，**M5 达标关闭并移入 `docs/SCOPE.md` §3 第 19 项**。
- 新增白盒测试 1 条（`dist/oltc_test.mbt`，四后端 282 → **283**）：同网同参数五场景的终档、入带 / 限位与求解次数（raise +2 / 3 次求解、raise_one_move +1 / max_moves=1、lower −2、limit_high +6 AtUpperLimit、limit_low −6 AtLowerLimit）。
- 证据 `docs/evidence/2026-12-31-m5-oltc/`（`README.md`、`check_oltc_opendss.txt`、`regression_rerun.txt`）；CI examples job 新增 `check_oltc_opendss.py` 步骤。
- 文档：`docs/SCOPE.md` 新增 §3 第 19 项、M5 关闭记录与校准行；`docs/VERIFICATION.md` 新增 §3.11 并更新容差表 / §6 / 测试计数；`docs/ROADMAP.md` 新增 OLTC 外部对照行、更新 M2 行测试数、发布行与 tag 行；`cases/oltc/README.md`；`README.md`、`README_EN.md`、`DELIVERY.md`、`CONTRIBUTION.md`、`moon.mod` 0.6.18。
- 回归：未改求解器核心、容差、旧算例输入、旧 check 脚本判定数字或旧证据；四后端 283/283；`moon fmt --check`、`moon check --target all --deny-warn`、`scripts/check-release.ps1`、新脚本与既有对照脚本复跑通过；旧 `baseline.json` 若被改写已还原。

## [0.6.17] - 2026-12-31

### 新增（关闭 M8：第五组对照的同馈线变体）

- 新增独立 OpenDSS 同馈线变体 `cases/ieee13/IEEE13-series-regcontrol.dss`：与 `cases/ieee13/IEEE13-series-reg.dss` 同一张网（源 650、三台单相调节器 650.x→rg60.x、xfm1 与 634 负荷旁路、671/692 三角负荷按等总功率展平为星形、646 与星形基线一致不挂负荷、线路对地电容不投），仅新增三台台账参数 `RegControl`（`VReg=122 Band=2 PTRatio=20 CTPrim=700 R=3 X=9`）与 `controlmode=static` 控制块；差异见证据 `docs/evidence/2026-12-31-m8-samefeeder/variant_diff_vs_series_reg.txt`。
- 新增 `scripts/check_ieee13_regcontrol_samefeeder_opendss.py`（opendssdirect 0.9.4 实测，无桩，exit 0）：两侧同口径重跑（OpenDSS 同馈线 RegControl vs MoonBit `examples/ieee13_ldc_demo` 的 `case_ieee13_reg_profile(1.0)` LDC 分相闭环）：OpenDSS 停位 `[8, 5, 7]` = MoonBit `[8, 5, 7]`（3 相 **0 档差**），受控母线 rg60 p.u. `[1.049900, 1.031186, 1.043655]` vs `[1.049909, 1.031190, 1.043662]`，max `|dV| = 9.251e-06 p.u.` ≤ `3.0e-4 p.u.`（判据取自 SCOPE §5 M8 原文，未放宽容差），MoonBit 3 相全部入带、9 次求解；**M8 达标关闭并移入 `docs/SCOPE.md` §3 第 18 项**。
- 旧全馈线第五组对照 `scripts/check_ieee13_regcontrol_opendss.py` 的判定与数字全部不改（仍 `KNOWN-DIFFERENCE`，OpenDSS `+9/+6/+9` vs 本库 `+8/+5/+7`，2 档 / `1.239e-2 p.u.`，回归上界 2 档 / 0.02 p.u.）；仅更正其 docstring / 末行说明指向新的 M8 变体脚本。
- 白盒测试本版不新增（四后端仍 **282/282**，本版无库代码改动）；CI examples job 新增 `check_ieee13_regcontrol_samefeeder_opendss.py` 步骤。
- 文档：`docs/SCOPE.md` 新增 §3 第 18 项、M8 关闭记录与校准行；`docs/VERIFICATION.md` 新增 §3.6.3 并更新 §3.6 / §3.6.2 / 容差表 / §6 / §6.1 / 测试计数；`docs/ROADMAP.md` 新增同馈线行、更新调压器行、M2 行测试数、发布行与 tag 行；`cases/ieee13/README.md` 新增同馈线 RegControl 变体说明；`README.md`、`README_EN.md`、`DELIVERY.md`、`CONTRIBUTION.md`、`moon.mod` 0.6.17。
- 证据 `docs/evidence/2026-12-31-m8-samefeeder/`（`README.md`、`check_ieee13_regcontrol_samefeeder_opendss.txt`、`variant_diff_vs_series_reg.txt`、`regression_rerun.txt`）。
- 回归：未改求解器核心、容差、旧算例输入、旧 check 脚本判定数字或旧证据；四后端 282/282；`moon fmt --check`、`moon check --target all --deny-warn`、`scripts/check-release.ps1`、新旧 RegControl 脚本与既有 `check_ieee13_reg_opendss.py` / `check_ieee123_full.py` / `check_ieee34_opendss.py` / `check_ieee13_zip_opendss.py` 复跑通过；旧 `baseline.json` 若被改写已还原。

## [0.6.16] - 2026-12-31

### 新增（关闭 M3：RegControl CT rating 直读与 §3.6 对照重做）

- 更正前提：旧记录「opendssdirect 0.9.4 不暴露 `CTRating`」只对字面属性名成立。OpenDSS 源码 `Controls_RegControl.pas` 中内部字段 `TRegControlObj.CTRating` 由 DSS 属性 `CTPrim` 映射（`PropertyOffset[ord(TProp.ctprim)] := ptruint(@obj.CTRating)`），`Sample` 用 `ILDC := I_winding / CTRating`；本机 opendssdirect 0.9.4 的 `RegControls.CTPrimary()` 与 `? regcontrol.<name>.ctprim` 读的就是这个字段。因此 CT rating 可直接读，不必只靠停位反推；旧反推脚本保留作独立交叉校验。
- 新增 `scripts/check_regcontrol_ct_rating_opendss.py`（本机实测，无桩，exit 0）：直读 IEEE 13 reg1/2/3 各 700 A、IEEE 34 creg1a/1b/1c/2a/2b/2c 各 100 A（`CTPrimary()` 与 `? ctprim` 互证，与台账/剖面常数一致）；用直读 CTRating 按 OpenDSS 自身公式 `Vcontrol = V_wdg/PTRatio + (R+jX)(I_wdg/CTRating)` 精确重建，`controlmode=static` 停位处 9/9 落入 `[VReg−Band/2, VReg+Band/2]`（容差仅 1e-6 V 浮点舍入；反事实按 CT 二次电流 `I/(CTPrim/5)` 0/9、原始安培 0/9）；IEEE 13 直读精确模长差 5.476/3.551/5.542 V 落入 §3.6.1 反推 drop 区间 3/3（k 6.450/5.717/6.206 落入 [4.50,6.85]/[2.54,5.76]/[4.28,6.52]）；用直读值重做 §3.6 第五组对照，数字不变（OpenDSS +9/+6/+9 vs 本库 +8/+5/+7，max 2 档 / 1.239e-2 p.u.），仍判 `KNOWN-DIFFERENCE`（不改旧判定）。
- 新增白盒测试 1 条（`dist/ldc_test.mbt`，四后端 281 → **282**）：IEEE 13 700 A / IEEE 34 100 A 直读值与剖面常数、CT 变比 140 / 20 及「电流相对 CT 一次额定的标尺值」口径一致。
- 证据 `docs/evidence/2026-12-31-m3-ct-rating/`（`README.md`、`check_regcontrol_ct_rating_opendss.txt`、`derive_regcontrol_ct_scale.txt`、`opendss_source_excerpt.txt`、`regression_rerun.txt`）；CI examples job 新增该脚本步骤。
- `scripts/derive_regcontrol_ct_scale.py` 只更正说明文字（数值方法、表格与输出数字不变，仍作反推交叉校验）；未改求解器核心、容差、旧算例输入或旧 check 脚本判定数字。
- 文档：`docs/SCOPE.md` 新增 §3 第 17 项、M3 关闭记录与校准行；`docs/VERIFICATION.md` 新增 §3.6.2 并更新 §3.6 / §3.6.1 / §6 / §6.1 / 测试计数；`docs/ROADMAP.md` 更新 CT 行、M2 行测试数、发布行与 tag 行；`README.md`、`README_EN.md`、`DELIVERY.md`、`CONTRIBUTION.md`、`moon.mod` 0.6.16。
- 回归：四后端测试各 **282/282**；`moon fmt --check`、`moon check --target all --deny-warn`、`scripts/check-release.ps1`、新脚本与既有 `check_ieee123_full.py` / `check_ieee34_opendss.py` / `check_ieee13_zip_opendss.py` / `derive_regcontrol_ct_scale.py` 复跑通过；旧证据 `baseline.json` 的 Python 版本字段若被脚本改写已还原，未改旧证据。

## [0.6.15] - 2026-12-31

### 文档瘦身与 M2 OpenDSS 时序重新探查（M2 仍未关闭）

- 文档瘦身（仅文档）：`README.md` / `README_EN.md` 的「安装」段原先堆叠 0.6.14 至 0.6.0 的长篇逐版说明，现只保留当前 `0.6.15` 定位与 1–2 句要点 + 指向 `CHANGELOG.md` 的链接；历史版本细节完整保留在 `CHANGELOG.md`，边界声明与验证数字未删；其余章节未动。
- M2 重新探查：新增 `scripts/probe_ieee34_timing_opendss.py`（本机 opendssdirect 0.9.4 实测，无桩）与证据 `docs/evidence/2026-12-31-m2-timing-probe/`（`README.md`、`probe_ieee34_timing_opendss.txt`）。核对 OpenDSS 源码确认正确时间步用法：先 `set mode=daily` 再 `set stepsize=1s`、`set number=1`、`set controlmode=time`（`Set_Mode` 会把 `ControlMode` 重置为 `DefaultControlMode`，顺序必须先 mode 后 controlmode；脚本回读断言 mode=1 / controlmode=2 / stepsize=1.0 / number=1）。定位旧探查差异根因：OpenDSS 内置 `LoadShape.default.PMult` 首值 0.677，daily 模式按 `DefaultHourMult` 缩放负荷，旧探查未覆盖它，实际在约 0.677 倍负荷下运行才得到 `6/1/1/9/9/9`；现显式将 24 点全设为 1.0，使两侧同恒定负荷快照（首步总功率 -1801.7 kW）。
- M2 对照实测：OpenDSS 时间轴（`dt=1s`、`horizon=120s`、IEEE 34、6 个 RegControl、`Delay=15/30 s`、`TapDelay=2 s`）得到 60 个事件、最终抽头 `13/5/5/12/13/12`，与库内 `run_regcontrol_timed` 的最终抽头及 60/60 个（控制器, from, to）抽头变化序列一致；但时间原点相差 1 s，且 2/60 个事件（`creg1c 4->5` OpenDSS 49 s vs 库内 50 s；`creg1b 4->5` 67 s vs 68 s）在 OpenDSS 同时间步动作后再采样下早 1 s；标准 daily 循环与 t=0 预采样两种对齐下均只有 58/60 事件时刻一致（`strict exact match: False`）。按 SCOPE M2 原文「动作序列（动作时刻 + 档位）逐次一致」严格判据未达，不放宽容差、不改库内控制语义、不写成已验证；M2 继续留 `docs/SCOPE.md` §5（未移入 §3）。
- 文档：`docs/VERIFICATION.md` §3.10 补充已尝试路径、OpenDSS 源码确认的正确用法、LoadShape 根因、实测差值与卡点；`docs/SCOPE.md` 更新 §5 M2 剩余项与校准行（M2 仍在 §5）；`docs/ROADMAP.md` 更新 M2 行、发布行与 tag 行；`README.md` / `README_EN.md` 安装段瘦身并同步 0.6.15 锚点/定位；`DELIVERY.md`、`CONTRIBUTION.md`、`moon.mod` 0.6.15。
- 回归：未改求解器核心、容差、既有算例输入或既有 check 脚本判定数字；四后端测试仍各 281/281（本版无新增测试）；`moon fmt --check`、`moon check --target all --deny-warn`、`scripts/check-release.ps1`、`scripts/check_ieee123_full.py`、`scripts/check_ieee34_opendss.py`、`scripts/check_ieee13_zip_opendss.py` 与 `scripts/probe_ieee34_timing_opendss.py` 复跑通过（旧证据 `baseline.json` 的 Python 版本字段差异如被重写将还原，未改旧证据）。

## [0.6.14] - 2026-12-31

### 新增（关闭 M6：IEEE 13 官方 ZIP 剖面与 OpenDSS 外部对照）

- 新增独立 IEEE 13「官方 ZIP」剖面 `case_ieee13_zip_profile()`（`dist/cases.mbt`）与 `examples/ieee13_zip_demo`：在三角变体拓扑上，按 `cases/ieee13/IEEE13-official.dss` 与 opendssdirect 回读的官方参数，把 646（delta b-c，230/132 kVA）与 652（wye a，128/86 kVA）按 model=2 恒阻抗 `LoadZip(0,0,1)`、692（delta c-a，170/151 kVA）与 611（wye c，170/80 kVA）按 model=5 恒电流 `LoadZip(0,1,0)` 接入；三角支路 v0=√3（线电压基准 4.16 kV 对 p.u. 相基准 4.16/√3 kV）、星形单相 v0=2.4/(4.16/√3)=0.999260；其余负荷保持 model=1 恒功率。既有星形 / 三角剖面、旧算例输入、旧脚本与旧判定均不改（两侧仍按恒功率 model=1 展平）。
- 新增独立 OpenDSS 侧参考 DSS `cases/ieee13/IEEE13-series-zip.dss` 与对照脚本 `scripts/check_ieee13_zip_opendss.py`（opendssdirect 0.9.4 实测，无桩；先回读并核对 646/692/611c/652a 的 model/kV/kW/kvar，再按 SCOPE M6 判据逐相电压 ≤3.0e-4 p.u. 比较 32 个带电相，并设 ZIP vs 展平效果 ≥1e-5 p.u. 防空过）：本机 max |dV| `3.476e-05 p.u.@611.3`（MoonBit 0.904095161 / OpenDSS 0.904129920），相角 7.522e-4°（仅作信息），**PASS**；ZIP 相对展平三角剖面的效果两侧 4.318e-3 / 4.314e-3 p.u.@611.3。判据严格按 SCOPE §5 M6、未放宽容差；M6 达标关闭并移入 `docs/SCOPE.md` §3 第 16 项。
- 新增白盒测试 4 条（`dist/cases_ieee13_zip_test.mbt`，四后端 277 → **281**）：官方 model=2/5 系数与 v0 基准（√3 / 0.999260）；model=2 二次 / model=5 一次缩放（0.9 倍额定下 0.81 / 0.9）；新剖面收敛且功率平衡（`root_injection_active = 实际取用 + 损耗`，实际取用小于铭牌恒功率总和，与展平剖面的电压差在 1e-5~1e-2 p.u.）；既有三角剖面保持恒功率、新剖面只对 8/9/12/13 四节点启用 ZIP 且节点 s/s_delta/shunt 逐项不变。
- 证据：`docs/evidence/2026-12-31-ieee13-zip-m6/`（`README.md`、`check_ieee13_zip_opendss.txt`、`whitebox_test_output.txt`、`regression_rerun.txt`）；`docs/VERIFICATION.md` 新增 §3.1.14、§2 数据源行、§3.1 结果表、§5 容差行、§6.1 三角负荷行；`docs/SCOPE.md` §3 新增第 16 项并关闭 §5 M6；`docs/ROADMAP.md` 新增 ZIP 行、更新三角行 / 缺口盘点行 / 发布行与 tag 行；`cases/ieee13/README.md` 新增官方 ZIP 变体说明；`README.md`、`README_EN.md`、`DELIVERY.md`、`CONTRIBUTION.md`、`moon.mod` 0.6.14；CI 新增 `check_ieee13_zip_opendss.py` 步骤。
- 回归：既有 `scripts/check_ieee13_*.py`（星形 / 相角 / 三角 / 固定档位 / xfm1 / 电容）与 `scripts/check_ieee123_full.py`、`scripts/check_ieee34_opendss.py` 复跑数字与 0.6.13 完全一致；`moon fmt --check`、`moon check --target all --deny-warn`、四后端 `moon test` 各 281/281、`scripts/check-release.ps1` 通过；旧证据 `baseline.json` 的 Python 版本字段差异已还原，未改旧证据。

## [0.6.13] - 2026-12-31

### 新增（M2 库内秒级定时控制 API 与分接头动作次数上限；OpenDSS 时序对照未完成）

- 新增 `dist/regcontrol_timing.mbt`：公开 API `run_regcontrol_timed`、`TimedRegControlRun`、`TimedTapEvent`、`TimedControlStop`。在既有 `run_regcontrol` 控制拍接口之外，按 `dt_sec = Δt` 与 `horizon_sec` 推进离散事件，把 `RegControlSpec` 的 `delay_sec` / `tap_delay_sec` 用 `ceil(seconds/Δt)` 落到采样拍；每事件改一档，`TapDelay` 约束动作间隔；每控制器累计分接头动作次数，达到 `max_tap_operations` 后停止并返回 `OperationLimitReached`；horizon 未完成状态为 `Pending`。复用既有 `sweep` / `LdcCompensator` 判据，未改求解器核心、容差、算例；原有 `run_regcontrol` 与 `run_regcontrol_opendss_static` 不变。
- 新增白盒测试 4 条（`dist/regcontrol_timing_test.mbt`，四后端 273 → **277**）：延时只推迟不改最终停位；TapDelay 事件顺序（3, 7, 11, ... 每事件升一档）；动作次数达上限后不再动作且返回 `OperationLimitReached`；非法 `dt_sec` / `horizon_sec` / `max_tap_operations` 被结构化拒绝。
- IEEE 34 Mod 2 定时运行（库内确定性时序，`dt=1s`、`horizon=120s`、`max_tap_operations=100`）：最终抽头 `creg1a=13, creg1b=5, creg1c=5, creg2a=12, creg2b=13, creg2c=12`、`finished=true`、`elapsed_ticks=69`、`sweeps=28`、60 个事件；与 OpenDSS `controlmode=static` 的 `13/5/5/12/12/12` 不完全相同（`creg2b` +1），静态队列没有时间轴，不能当作时序验证。
- **OpenDSS 时序对照未完成**：本机 opendssdirect 0.9.4 `controlmode=on` 被静默拒绝（readback=-1）；`static` 无时间轴；`time` + daily 1s 试跑 120s 得 `6/1/1/9/9/9`，与 static 及库内结果均不一致；`dynamic`/`event` 在 snapshot 下不产生时间推进动作序列。仅以库内确定性白盒测试 + IEEE 34 定时输出为证据，证据目录 `docs/evidence/2026-12-31-m2-timing/`（`README.md`、`whitebox_test_output.txt`、`ieee34_timed_run.txt`、`opendss_timing_probe.txt`），未写成已验证。
- 文档：`docs/VERIFICATION.md` 新增 §3.10，头部 / §6 测试计数 273 → 277；`docs/SCOPE.md` 更新 §5 M2 剩余项（M2 仍在后续里程碑，未移入 §3）；修正 `docs/ROADMAP.md` 第 27 行（「属后续里程碑…不得计入已支持」改为 M1b 0.6.9 达标后的现时说明）与第 29 行（「全模型 M1b 与 ZIP/序分量校核仍未开工」改为现时状态：M1b/ZIP 已达标，剩余 M2 真秒级时序与 646 model2 / 692 model5 未建模），新增 M2 行；README/README_EN 安装锚点与 0.6.13 行、`DELIVERY.md`、`moon.mod` 0.6.13、`docs/ROADMAP.md` 发布行与 tag 行同步；`docs/ACCEPTANCE.md` 不存在（无需同步）。
- 回归：`scripts/check_ieee123_full.py` 与 `scripts/check_ieee34_opendss.py` 复跑数字与 0.6.12 完全一致（`5.486210e-06` / `1.730434e-05` 等）；`moon fmt --check`、`moon check --target all --deny-warn`、四后端 `moon test` 各 277/277、`scripts/check-release.ps1` 通过。

## [0.6.12] - 2026-12-30

### 文档口径修复（不改求解器 / 容差 / 算例 / 判定阈值 / 数字）

- `docs/VERIFICATION.md` §3.9 统一控制入口口径：库对外声明的控制行为只指 `run_regcontrol`（IEEE 123 `case_ieee123_full_regulated` 使用）；`run_regcontrol_opendss_static` 仅为对齐 OpenDSS `controlmode=static` 静态控制队列的跨实现对照适配（IEEE 34 `case_ieee34_regulated` 为复现 OpenDSS 静态对照而调用，不代表库声明语义改变）。删除 IEEE 34 实测表把 `run_regcontrol_opendss_static` 标为「生产路径」的矛盾标签；IEEE 123 表改标「库对外声明行为（`case_ieee123_full_regulated` 使用）」，IEEE 34 表改标「跨实现对照适配（`case_ieee34_regulated` 使用）」；同步 `docs/evidence/2026-12-19-control-paths/README.md` 的同一标签文字（仅标签，未改任何原始输出、基线或数字）。
- 复跑确认数字与 0.6.11 相同（原样记录）：`scripts/check_ieee123_full.py` → max |dV| `5.486210e-06 p.u.@83.1`、7 抽头 `6/0/2/0/10/4/6`、max |dI| `2.412898e-05 p.u.@l115.3`、VUF 差 `1.555525e-04 pp@300`，两口径 PASS；`scripts/check_ieee34_opendss.py` → max |dV| `1.730434e-05 p.u.@890.1`、max |dI| `2.950491e-03 p.u.@l5.1`、max |dVUF| `1.564627e-04 pp@888`、6 抽头 `13/5/5/12/12/12` 与 OpenDSS 一致、PASS。
- 版本同步：`moon.mod` 0.6.12、README/README_EN 安装锚点与 0.6.12 行、`docs/SCOPE.md`、`docs/ROADMAP.md` 发布行与 tag 行、`DELIVERY.md`；`docs/ACCEPTANCE.md` 不存在（无需同步）。四后端测试仍 273/273；`moon fmt --check`、`moon check --target all --deny-warn`、四后端 `moon test`、`scripts/check-release.ps1` 均通过。
- 未改求解器、容差、算例、既有检查脚本判定逻辑或任何判定数字。

## [0.6.11] - 2026-12-19

### 文档与清理（不改求解器 / 容差 / 算例）

- `.gitignore` 新增 `.openseek/`（Agent 工具会话目录，非构建产物）；该目录保留在本地，不删除、不提交。
- `docs/VERIFICATION.md` 新增 §3.9「控制语义的两个入口」：写清 `run_regcontrol` 是库对外声明的控制行为（IEEE 123 的 7 抽头 `6/0/2/0/10/4/6` 来自该路径），`run_regcontrol_opendss_static` 仅为对齐 OpenDSS `controlmode=static` 静态控制队列语义（`BoostNeeded=(Vreg−Vcomp)·PTRatio/BaseVoltage`、`AtLeastOneTap` 0.7 步长、按 `delay_sec` 最近组排队、静态不推进时间）而存在、只用于跨实现对照（IEEE 34）；逐项列出步长来源、delay 处理、分接头机械约束差异，并说明为什么不合并（合并会把 OpenDSS 控制时序变成库语义）。
- 实测两条路径在 IEEE 123 / IEEE 34 上的最终抽头（同输入、`max_control_steps=100`、`tol=1e-10`；原始输出见 `docs/evidence/2026-12-19-control-paths/`）：IEEE 123 两路径相同（`6/0/2/0/10/4/6`，控制轮 5 vs 6），**结论不依赖路径选择**；IEEE 34 两路径**不同**——`run_regcontrol` = `14/5/5/13/13/12`（7 轮），`run_regcontrol_opendss_static` = `13/5/5/12/12/12`（9 轮，与 OpenDSS `controlmode=static` 逐项一致），差在 `creg1a` / `creg2a` / `creg2b` 各 +1 档，原因是控制时序语义差异；未修改原路径去对齐，也未只报其中一条。
- 复跑确认（未改数字）：`scripts/check_ieee123_full.py` → max |dV| `5.486210e-06 p.u.@83.1`（两口径与 7 抽头同前）；`scripts/check_ieee34_opendss.py` → max |dV| `1.730434e-05 p.u.@890.1`（6 抽头 `13/5/5/12/12/12` 同前）。
- README / README_EN 各加指针到 `docs/VERIFICATION.md` §3.9；`docs/SCOPE.md`、`docs/ROADMAP.md`、`DELIVERY.md`、`moon.mod` 与安装锚点同步 0.6.11；测试仍四后端各 273/273；既有 19 个 `check_*.py` 的判定逻辑未改（本轮复跑 `check_ieee123_full.py` 与 `check_ieee34_opendss.py` 确认数字不变）；`check-release.ps1` 通过。

## [0.6.10] - 2026-12-19

### 新增（IEEE 123 两种口径并列 + 第二非 123 算例 IEEE 34 Mod 2 + 第二参照说明）

- `examples/ieee123_full_demo/main.mbt` / `moon.pkg`：支持 `IEEE123_FIXED_TAP=1` 环境变量分支（`case_ieee123_full()` + `sweep`，RegControl 旁路、调节器固定默认档位 tap=1，XFM1 仍为 Δ-Δ），输出 `metric fixed_tap_xfm1_only 1`；默认仍走 `case_ieee123_full_regulated(100)` 闭环。`scripts/check_ieee123_full.py` 在 `L.extract_all()` 的 `controlmode=off` 状态快照 OpenDSS 母线与线路，并新增第二次 MoonBit 运行与比较；`docs/evidence/2026-12-19-xfm1-regcontrol/baseline.json` 新增 `defensive_fixed_tap_xfm1_only` 字段（`mode`、`regcontrol_active:false`、三值+位置、`within_0_5_percent`、`status_note`），历史字段 `previous_0_6_8`、`trend_comparison` 不变；原始输出落 `docs/evidence/2026-12-19-defensive-xfm1-off/{README.md,moonbit_static_closed_loop.txt,moonbit_fixed_tap_xfm1_only.txt,fixed_tap_xfm1_only.json,check_ieee123_full.txt,check_ieee13_xfm1_opendss.txt}`。两种口径并列：闭环 `controlmode=static` max |dV| `5.486210e-06 p.u.@83.1`，防御性固定档位（`controlmode=off`、仅补 XFM1 Δ-Δ、RegControl 旁路 tap=1）max |dV| `2.464782e-03 p.u.@114.1`，**两种口径下 max |dV| 均 ≤5e-3 达标，达标不依赖闭环调压口径**；口径 B 的 max |dI| `9.739914e-03 p.u.@l115.1` 与 VUF 差 `4.919258e-02 pp@95` 仍是 0.6.8 残差，结论严格限定为 max |dV| 判据。
- 第二参照说明 `docs/PANDAPOWER-123.md`：逐项列出 pandapower 3.5.6 不能表达 IEEE 123 的元件（3×3 相阻抗/相间充电矩阵、单/两相线路与逐相开断、单相/两相负荷与逐相 ZIP、中性点/零序通路、单相调节器组 + PT/CT/R/X/Vreg/Band 的 RegControl 闭环、分相电容、跨基准 Δ-Δ 零序阻断、源端序阻抗），说明 IEEE 123 第二参照保持 OpenDSS；已有 pandapower 对照保留 IEEE 33（第一层同解，逐母线 `2.247e-9 p.u.`、网损差 `9.486e-9 MW`）与 IEEE 13（第二层 `KNOWN-DIFFERENCE`，`1.236e-2 p.u. / 0.548°`），README/README_EN 补充说明；未缩小算例、未放宽容差。
- 第二非 123 算例 IEEE 34（Mod 2）：`cases/ieee34/` 搬入官方 `tshort/OpenDSS` `Distrib/IEEETestCases/34Bus/` 文件（`ieee34Mod2.dss` 为主，含 `ieee34Mod1.dss`、`IEEELineCodes.DSS`、Run 脚本与母线坐标，附 `cases/ieee34/README.md`）；`scripts/ieee34_loader.py` 通过 opendssdirect 逐元件读取（不改官方 DSS，Linux 大小写敏感时暂存 `IEEELineCodes.dss` 别名），`scripts/gen_ieee34.py` 生成 `dist/ieee34.mbt`（56 母线 / 51 线路 / 8 变压器（SubXF Δ-Y、XFM1 Y-Y + 6 台单相调节器合并 2 支路）/ 6 RegControl / 38 负荷 / 2 电容；三电压等级 69 / 24.9 / 4.16 kV；`case_ieee34()`、`ieee34_counts()`、`ieee34_bus_names()`、`ieee34_line_names()`、`ieee34_line_sign()`、`ieee34_regcontrol_specs()`、`case_ieee34_regulated(max_control_steps)`），`examples/ieee34_demo` 供对照脚本解析；`scripts/check_ieee34_opendss.py` 两侧同口径 OpenDSS `controlmode=static`。
- `dist/regcontrol.mbt` 新增 `run_regcontrol_opendss_static`：按 OpenDSS `RegControl.Sample` 静态口径（`BoostNeeded=(Vreg−Vcomp)·PTRatio/BaseVoltage`、`AtLeastOneTap` 的 `trunc(0.7·|Pending|)` 档、`MaxTapChange=16`）计算待动作档位，并按 `delay_sec` 最近组队列（`DoNearestActions`，静态模式不推进时间）执行；`case_ieee34_regulated` 使用该函数；既有 `run_regcontrol` 控制拍口径不变。
- 单测新增 4 条（四后端 269 → **273**）：`dist/ieee34_test.mbt`（元素计数、自洽求解、RegControl 闭环、SubXF Δ-Y/零序阻断/相移与 XFM1 Y-Y 不阻断）。
- IEEE 34 对照结果（`scripts/check_ieee34_opendss.py`；判据沿用 IEEE 123 的 max |dV| ≤5e-3 p.u.，容差未改）：6 个 RegControl 最终抽头 `creg1a=13, creg1b=5, creg1c=5, creg2a=12, creg2b=12, creg2c=12` 与 OpenDSS 逐项一致；max |dV| `1.730434e-05 p.u.@890.1`、max |dI| `2.950491e-03 p.u.@l5.1`、max |dVUF| `1.564627e-04 pp@888`；**PASS**。MoonBit 16 迭代/控制 9 轮（solver max |dV| `2.969679e-11 p.u.`），OpenDSS 35 迭代/ControlIterations 9。
- 证据与文档：`docs/evidence/2026-12-19-ieee34/{baseline.json,moonbit_static_closed_loop.txt,README.md}`；`docs/VERIFICATION.md` 新增 §2 数据源行、§3.1.12 两口径并列、§3.1.13 IEEE 34、§5 容差行、§6 重跑表；`docs/SCOPE.md` 增 §3 第 15 项 IEEE 34 与版本校准；`docs/ROADMAP.md`、`DELIVERY.md`、`docs/ieee123-gap.md`、`cases/ieee123/README.md`、`README.md`、`README_EN.md` 同步；安装锚点 0.6.10，`moon.mod` 0.6.10。
- 回归：19 个 `check_*.py` 全部 exit 0（既有 18 个 + `check_ieee34_opendss.py`；容差、既有 `KNOWN-DIFFERENCE`、官方 DSS 均未改）；四后端测试 native / js / wasm / wasm-gc 各 273/273；`check-release.ps1` 通过。

## [0.6.9] - 2026-12-19

### 新增（IEEE 123 全模型 M1b 达标：XFM1 Δ-Δ 相量映射/零序阻断 + RegControl 7/7 闭环）

- `dist/model.mbt` / `dist/txshift.mbt`：`TxSpec` 新增 `zero_sequence_blocked`（`with_zero_sequence_blocked` / `zero_sequence_blocked()`，随 `with_phase_shift` / `with_phase_ratios` / `DistEdge::with_ratio` 保留）；新增 `zero_sequence_block(v) = v − avg(v)·1`。Δ-Δ 变压器电压/电流映射为 `V_sec = k·P(rot(V_pri,+θ))`、`I_pri = k·P(rot(I_sec,−θ))`，零序电压与零序电流都被阻断（`P` 投影），复功率守恒；`dist/network_io.mbt` 非零时写可选键 `zero_seq_blocked` 并可往返读入（旧档不写键、缺键 false，输出不变）。
- `scripts/ieee123_full_loader.py`：从 opendssdirect 读 `XFM1` 的 `conns=[delta,delta]`（非 Δ-Δ 报错）与 `maxtap/mintap/numtaps`（档距/上下限）及 7 个 `RegControl` 的 `vreg/band/ptratio/ctprim/R/X/winding/delay/tapdelay/maxtapchange`；`partial` 更新为 `xfm1_delta_delta_modeled=1`、`xfm1_modeled_as_wye_equivalent=0`、`xfm1_zero_sequence_blocked=1`、`regulators_dynamic=7`、`regulators_fixed_default_tap=0`、`regcontrols_closed_loop=7`（7/7 闭环）。
- `scripts/gen_ieee123_full.py` 重新生成 `dist/ieee123_full.mbt`：`XFM1` 支路调用 `.with_zero_sequence_blocked(true)`；新增 `ieee123_full_regcontrol_specs()`（7 个 `RegControlSpec`，参数全取自 opendssdirect）与 `case_ieee123_full_regulated(max_control_steps)`（4.16 kV / 5000 kVA 电压区，`tol=1e-10` 未改）。
- `dist/regcontrol.mbt`（新）：多调压器闭环 `RegControlSpec` / `RegControlRun` / `run_regcontrol`，判据复用 `LdcCompensator`（PT/CT/R/X/Vreg/Band），支持首/次侧绕组选择（`winding=1` 取原边电压与 `tx_primary_current` 折算；`winding=2` 取副边）、分相/三相联动抽头、档位上下限、`max_control_steps`、控制拍 `delay_ticks` / `min_interval_ticks`；首轮按约 1% 目标电压/档估算步数（与 OpenDSS `static` 轨迹一致，单次限 `MaxTapChange=16`），之后每轮重新求解再判。
- 单测新增 7 条（四后端 262 → **269**）：`dist/txshift_test.mbt` 2 条（Δ-Δ 电压映射去零序/保线电压/变比缩放、电流映射零序阻断/复功率守恒）、`dist/ieee123_full_test.mbt` 1 条（XFM1 为唯一 `zero_sequence_blocked` 变压器且边 61s→610 启用）、`dist/regcontrol_test.mbt` 4 条（抽头步进入带且最终变比一致、目标不可达停上限 `+16`/`AtUpperLimit`、`max_control_steps=1` 时不改档且结果与最后解一致、非法 spec/支路下标结构化报错）；计数测试改为 `regulators_dynamic=7`、`regulators_fixed_default_tap=0`、`regcontrols_closed_loop=7`、`xfm1_delta_delta_modeled=1`。
- 全模型实测（`scripts/check_ieee123_full.py`；两侧同口径 OpenDSS `controlmode=static`，因本机 `opendssdirect 0.9.4` 静默拒绝 `controlmode=on`；`tol=1e-10` 未改）：MoonBit 最终潮流 10 迭代、控制 5 轮（solver max |dV| `1.373e-11 p.u.`）、max |I0| `58.849010 A @ l115`、VUF max `1.061458 % @ 160`；OpenDSS 参考 18 迭代、`ControlIterations=6`、`58.851012 A @ sw1`、`1.061497 % @ 160`；根母线 150 三相 MoonBit `0.999989973372 / 0.999994169631 / 0.999993120330` vs OpenDSS `0.999989973163 / 0.999994169620 / 0.999993120687`。**7 个 RegControl 最终抽头与 OpenDSS 逐项一致**：`creg1a=6, creg2a=0, creg3a=2, creg3c=0, creg4a=10, creg4b=4, creg4c=6`。
- 趋势对照（**按本版判据 max |dV| ≤ 5e-3 p.u. 达标；M1b 达标**）：max |dV| `5.486210e-06 p.u. @ 83.1`、max |dI| `2.412898e-05 p.u. @ l115.3`、VUF 差 `1.555525e-04 百分点 @ 300`；`baseline.json` 的 `previous_0_6_8` 并列保留 0.6.8 旧值 `1.695597e-02 p.u.@610.1 / 9.739914e-03 p.u.@l115.1 / 4.919258e-02 百分点@95`（旧值为 `controlmode=off` 固定档位参考，模式变更已在证据 README 写明）。补充观察：仅接入 XFM1 Δ-Δ、未启用 RegControl（两侧仍 `off`、tap=1）时 max |dV| 已降到 `2.464782e-03 p.u.@114.1`（实测中间结果，非最终 baseline）。
- 证据与文档：新证据目录 `docs/evidence/2026-12-19-xfm1-regcontrol/{baseline.json,opendss_elements.json,README.md}`（旧证据目录不改）；`docs/VERIFICATION.md` 新增 §3.1.12 并同步 269/269；`docs/SCOPE.md`（M1b 达标 / M1 状态更新）、`docs/ROADMAP.md`、`README.md`、`README_EN.md`、`DELIVERY.md`、`docs/ieee123-gap.md`、`cases/ieee123/README.md` 同步；安装锚点 0.6.9，`moon.mod` 0.6.9。
- 回归：18 个 `check_*.py` 全部 exit 0（容差、既有 `KNOWN-DIFFERENCE`、官方 DSS 均未改）；四后端测试 native / js / wasm / wasm-gc 各 269/269；`check-release.ps1` 通过。

## [0.6.8] - 2026-12-18

### 新增（IEEE 123 全模型 M1b 阶段 2 第一块：Model=2/5 ZIP 电压特性 + 源串联阻抗）

- `dist/model.mbt` 新增 `LoadZip`（`a0/a1/a2/v0`，非负有限且 `v0>0`，`scale_at(|V|)=a0+a1·|V|/v0+a2·(|V|/v0)²`，`is_constant_power()`）；`DistNode` 增 `load_zip`（构造器默认恒功率，`with_load_zip` / `load_zip()`，`with_shunt_matrix` 保留）；`DistNet` 增 `source_z : Z3`（默认零，`with_source_impedance` / `source_impedance()`）。
- `dist/zip.mbt` 回代 `load_current` 对非恒功率节点按逐相 `|V|` 缩放 `S0` 再算 `conj(S/V)`；`dist/delta.mbt` 新增 `delta_line_current_model`（按 `|v_ab|/|v_bc|/|v_ca|` 逐支路缩放）；`dist/sweep.mbt` 回代接入 `node.load_zip()`，前推每轮按 `V_root = E_source − Z_source·I_source` 更新根母线电压（`I_source` 为根出口支路电流之和并经 `tx_primary_current` 折算），计入 `max_dV`，零源阻抗保持旧行为；`sweep4` 也接 `load_zip`（无源阻抗）；`dist/charging.mbt` 的 `with_line_charging` / `with_line_charging_matrix` 保留 `load_zip` 与 `source_impedance`。
- `scripts/ieee123_full_loader.py`：逐条读 `Loads.Model()` 与 `Loads.ZipV()`；官方 91 条负荷 `ZipV` 全零（仅 Model=8 用），按 Model 映射 1→`(1,0,0)`、2→`(0,0,1)`、5→`(0,1,0)`（`zip_coeff_source = opendss_model_*`；`ZipV` 非零则原样用其 P 权重并要求 P/Q 一致）；`v0_pu` 按接线折算（Wye 单相 `kV/kvbase_ln`、Wye 三相 `(kV/√3)/kvbase_ln`、Delta 单相 `kV/kvbase_ln ≈ 1.732`，本库 `|v_ab|` 为相基准标幺）；同母线系数不一致报错。`extract_source` 增 `z_base_ohm = 4.16²/5 = 3.46112 Ω`、`z0/z1/z_pu`，按 `z0=(R0+jX0)/Z_base`、`z1=z2=(R1+jX1)/Z_base`、`zaa=(z0+z1+z2)/3`、`zab=(z0+a²·z1+a·z2)/3` 由序阻抗转相矩阵（本算例 `z0=z1=z2=j2.889238e-5 p.u.`，`zaa` 同值、`zab≈0`）。`partial` 增 `loads_model1_constant_power=59`、`loads_model2_zip=17`、`loads_model5_zip=15`、`loads_zip_applied=32`、`loads_zip_voltage_sensitive_applied=32`、`xfm1_delta_delta_modeled=0`、`xfm1_modeled_as_wye_equivalent=1`、`source_series_impedance_modeled=1`；返回增 `node_zip`。
- `scripts/gen_ieee123_full.py` 重新生成 `dist/ieee123_full.mbt`：非恒功率母线生成 `.with_load_zip(LoadZip::new(a0,a1,a2,v0).unwrap())`，`DistNet::make(...).with_source_impedance(z3)`；计数增 `loads_model1_constant_power / loads_model2_zip / loads_model5_zip / loads_zip_applied / xfm1_delta_delta_modeled / source_series_impedance_modeled`。
- 单测 `dist/ieee123_full_test.mbt` 更新计数断言并新增 3 条：`ieee123 full: load model ZIP coefficients parsed (Model 1/2/5)`（母线 1/100/10 分别为 Model=1/2/5，`v0∈(0.999,1.0)`）、`constant-impedance load power decreases at lower voltage`（1→2 两节点根 1.0 vs 0.8，恒阻抗有效功率与支路电流均下降）、`ieee123 full: source impedance makes root bus voltage below 1.0`（`source_impedance` 非零，母线 150 三相模长 `(0.999,1.0)`）；四后端测试 259 → **262**。
- 全模型实测（`scripts/check_ieee123_full.py`，`controlmode=off`，tol `1e-10` 未改）：MoonBit **10 迭代**（solver max |dV| `5.890828e-11 p.u.`）、max |I0| `58.269580 A @ l115`、VUF max `1.191434 % @ 300`；OpenDSS 参考 3 迭代、`56.388417 A @ l115`、`1.143379 % @ 300`。根母线 150 两侧电压（0.6.8 MoonBit / OpenDSS）：`0.999989617 / 0.999993881 / 0.999992803` vs `0.999989782 / 0.999993878 / 0.999992797`，不再是理想 1.0 p.u.。
- 趋势对照（只报差值，**仍在 0.5% 之外，M1b 未完成**，不写成已通过）：`max |dV| 1.695597e-02 p.u. @ 610.1`、`max |dI| 9.739914e-03 p.u. @ l115.1`、`VUF 差 4.919258e-02 百分点 @ 95`；较 0.6.7（`2.089094e-02 / 5.017342e-02 / 1.487944e-01`，位置 `610.1 / l115.1 / 300`）均缩小，但仍未达 0.5%（最大电压差位置 610.1 与 XFM1 Δ-Δ 未建模对应）。**部分接入更新**：ZIP 电压敏感 32/32、源阻抗 1/1 已接入；仍部分接入 `RegControl` 闭环 0/7（7/7 参数已入清单，调节器固定默认档位）与 `XFM1` Δ-Δ 0/1（星形等值）；本轮不碰这两项。
- 文档与证据：`docs/evidence/2026-12-18-ieee123-zip-source/{baseline.json,opendss_elements.json,README.md}`（ZIP 与源阻抗公式、系数来源、新旧对照、根母线电压、部分接入表、复现命令）；`docs/VERIFICATION.md`（新增 §3.1.11、头部与 §5/§6 同步 262/262 与全模型更新）；`docs/SCOPE.md`、`docs/ROADMAP.md`、`README.md`、`README_EN.md`、`DELIVERY.md`、`docs/ieee123-gap.md`、`cases/ieee123/README.md` 同步；安装锚点 0.6.8，`moon.mod` 0.6.8。
- 回归（2026-12-18）：18 个 `check_*.py` 全部 exit 0（容差、既有 `KNOWN-DIFFERENCE`、官方 DSS 均未改）；四后端测试 native / js / wasm / wasm-gc 各 262/262；`check-release.ps1` 通过。

## [0.6.7] - 2026-12-18

### 新增（IEEE 123 全模型 M1b 阶段 1：全量载入 + 自洽求解基线，部分接入）

- 新增载入器 `scripts/ieee123_full_loader.py`（通过 `opendssdirect` 从官方 `cases/ieee123/IEEE123Master.dss` 逐元件读取，不手抄数字、不改官方 DSS）与生成器 `scripts/gen_ieee123_full.py`：读取 132 母线 / 126 条 `Line` 元件（118 条线码线路 + 8 个开关）/ 8 台变压器（7 台调节器 + `XFM1`）/ 7 个 `RegControl` / 91 条负荷（Wye 84 + Delta 7；Model=1 59 / Model=2 17 / Model=5 15）/ 4 组电容，生成 `dist/ieee123_full.mbt` 与 `docs/evidence/2026-12-18-ieee123-full-load/opendss_elements.json`；线路 R/X/C 3×3 矩阵按活跃相嵌入，CMatrix 3×3 线路充电并入；132 节点 / 131 支路（126 line + 4 条合并调节器支路 + 1 台 XFM1）为一棵树。
- 单测 `dist/ieee123_full_test.mbt` 新增 2 条：元件计数强制断言（母线 132、线路 126、开关 8、调节器 7、RegControl 7、负荷 91、变压器 8、XFM1 1、电容 4 等）与全模型自洽收敛（132 节点 / 131 支路，`sweep` 12 次迭代）；四后端测试 257 → **259**。
- **部分接入（不静默当成已接入）**：调节器 7/7 作为 4 条合并变压器支路、固定官方默认档位 `taps=[1,1]`（`RegControl` 闭环 0/7，参数 7/7 已读入清单）；负荷 91/91 按额定 S 载入，其中 Model=2 17 条 + Model=5 15 条按恒功率表示，ZIP 电压敏感特性 0/32 未接入；`XFM1` 以星形等值变压器支路载入（`ratio=1.0`、漏抗归算到 0.48 kV / 5 MVA 基准 `0.423333 + j0.906667 p.u.`），Δ-Δ 接线/零序阻断 0/1 未建模；官方源串联阻抗（R1=0, X1=0.0001 Ω）未建模（根母线 150 理想 1.0 p.u.）。
- 全模型基线（`scripts/check_ieee123_full.py` → `docs/evidence/2026-12-18-ieee123-full-load/baseline.json`，`controlmode=off`）：MoonBit 收敛 12 次迭代（solver max |dV| `7.079e-11 p.u.`）、max |I0| `63.460822 A @ l115`、VUF max `1.292173 % @ 300`；OpenDSS 参考 3 次迭代、max |I0| `56.388417 A @ l115`、VUF max `1.143379 % @ 300`。
- 趋势对照（只报差值，**未达 0.5%，M1b 未完成**，不写成已通过）：max |dV| `2.089094e-02 p.u. @ 610.1`（XFM1 Δ-Δ 未建模）、max |dI| `5.017342e-02 p.u. @ l115.1`、VUF 差值 `1.487944e-01 百分点 @ 300`。
- 文档同步：`docs/ROADMAP.md`（M1b 行改为「阶段 1 已载入并自洽求解，阶段 2 对照未达」）、`docs/SCOPE.md`、`docs/VERIFICATION.md`（新增全模型阶段 1 节、测试 259/259、重跑表 18 个 `check_*.py`）、`README.md`、`README_EN.md`、`DELIVERY.md`、`docs/evidence/2026-12-18-ieee123-full-load/README.md`、`docs/ieee123-gap.md`、`cases/ieee123/README.md`；安装锚点 0.6.7，`moon.mod` 0.6.7。
- 回归（2026-12-18）：18 个 `check_*.py` 全部 exit 0（容差、既有 `KNOWN-DIFFERENCE`、官方 DSS 均未改）；四后端测试 native / js / wasm / wasm-gc 各 259/259；`check-release.ps1` 通过。

## [0.6.6] - 2026-12-18

### 新增（Y3 JSON 往返 + 单负荷不平衡子集 cmatrix ON/OFF 双跑）

- `dist/network_io.mbt`：`dist_net_to_json` 在母线 `y_shunt_matrix` 非零时写可选键 `shunt_matrix`（对称 3×3，六元素 `aa/bb/cc/ab/ac/bc` 各为 `{g,b}`），缺键读入为 `y3_zero()`，旧 JSON 继续可读且行为不变；`parse_y3_admittance` 严格拒绝未知矩阵键/元素键、非 `{g,b}`、非有限数；读入保留原有 `shunt` / `load_delta` 字段。矩阵为零（旧算例、无充电变体）不写键，旧档输出形状不变。
- 回归单测 `dist/network_io_test.mbt` 新增 2 条：含互导纳非零（`ab = -0.0005j` 等）的 3×3 矩阵导出→读回六元素逐项相等（`1e-15`）、逐相 `shunt`/负荷保持、求解电压差 ≤ `1e-9 p.u.`、再导出语义一致、`l115` 生成矩阵往返保真、无充电变体不写键；旧 JSON（无 `shunt_matrix`）读入零矩阵并求解、四种非法矩阵被拒。四后端测试 255 → **257**。
- `scripts/check_ieee123_imbalance.py`（单负荷不平衡子集 `S66c`，18 母线 / 17 支路）改为 OpenDSS 与本库各跑 cmatrix ON/OFF 一次、同模式配对逐项比对（tol `1e-3` 未改），写 `docs/evidence/2026-12-18-ieee123-cmatrix-io/imbalance.json` 与 `README.md`；ON dump 仍写 `2026-12-16-ieee123-imbalance/{opendss,moonbit}.json`。
- 实测（tol `1e-3` 未改，ON/OFF 两组均 PASS）：
  - cmatrix ON：max `|dV|` `1.455e-06 p.u.` @150.3、max `|dI|` `1.013e-05 p.u.` @l64.3、max `|dI0|` `6.113e-07 p.u.` @l115、max `|dVUF|` `4.853e-05 pp` @150；最大 VUF OpenDSS `0.326454 % @66` / MoonBit `0.326429 % @66`（MoonBit 7 次迭代）。
  - cmatrix OFF：`1.456e-06` @150.3 / `1.826e-06` @l63.3 / `6.088e-07` @l64 / `4.853e-05` @150；最大 VUF OpenDSS `0.326513 %` / MoonBit `0.326487 %` @66。
  - 接入前 legacy（OpenDSS ON vs 无充电）：`1.174e-05` @66.1 / `8.161e-05` @l115.2 / `6.918e-07` @l65 / `4.853e-05` @150。
  - ON−OFF 作用量两侧一致：OpenDSS `|dV| 1.194e-05` / `|dI| 8.161e-05 p.u.` / `|dVUF| 5.845e-05 pp`；MoonBit `1.193e-05` / `8.161e-05` / `5.845e-05`。接入后 max `|dV|` 与 max `|dI|` 均降约 8.1 倍；VUF 仍 `<0.5%`，不改变 M1b/0.5% 选择口径。
- 文档同步：`docs/VERIFICATION.md`（§3.1.6、新增 §3.1.9、§5、§6，测试 257/257）、`docs/SCOPE.md`、`docs/ROADMAP.md`、`README.md`、`README_EN.md`、`DELIVERY.md`、`docs/evidence/2026-12-18-ieee123-cmatrix-io/README.md`；安装锚点 0.6.6，`moon.mod` 0.6.6。
- 回归（2026-12-18）：17 个 `check_*.py` 全部 exit 0（容差、既有 `KNOWN-DIFFERENCE`、官方 DSS 均未改）；四后端测试 native / js / wasm / wasm-gc 各 257/257；`check-release.ps1` 通过。

## [0.6.5] - 2026-12-17

### 新增（IEEE 123 线路相间充电电容 CMatrix 3×3 接入求解器）

- `dist/model.mbt` 新增对称 3×3 复导纳矩阵 `Y3`（`y3_zero` / `y3_symmetric` / `Y3::add` / `Y3::scale` / `Y3::mul` / `Y3::apply_switch` / `Y3::is_zero`）与 `DistNode.y_shunt_matrix`（`make_with_shunt_matrix` / `with_shunt_matrix` / `shunt_admittance_matrix`）；`dist/charging.mbt` 新增 `with_line_charging_matrix(net, per_edge_y)`，把每条支路 3×3 充电导纳按 pi 模型折半并入 from/to 两端母线（断开相行列清零），原逐相 `y_shunt` 保留。
- `dist/sweep.mbt` 把并联电流扩为 `I_shunt = Y_diag·V + Y3·V`（含相间互导纳，不只是对角线）；`sweep4` 同步加 `Y3·V_pn`。
- 三个生成器 `scripts/gen_ieee123_subset.py` / `gen_ieee123_imbalance.py` / `gen_ieee123_imbalance_multi.py` 从 OpenDSS `Lines.CMatrix()` 读每单位长度 nF，按 `C_total = CMatrix × Length`、`y_pu = j·2π·60·C_total·1e-9·Z_base`（基准 `5000 kVA / 4.16 kV`，`Z_base = 4.16²/5 = 3.46112 Ω`，`Y_base = 1/Z_base`；与 `RMatrix/XMatrix × Length / Z_base` 同口径）换算为 p.u. 写入 `dist/ieee123_*.mbt`；`case_ieee123_*()` 默认带充电，另生成 `case_ieee123_*_no_charging()`；demo 支持 `IEEE123_CMATRIX=off`。
- `scripts/check_ieee123_subset.py` / `check_ieee123_imbalance_multi.py` 对 OpenDSS 与本库各跑 cmatrix ON/OFF 两遍、同模式逐项比对（tol `1e-3` 未改），写证据 `docs/evidence/2026-12-17-ieee123-cmatrix-solver/{subset.json,imbalance_multi.json,README.md}`；`check_ieee123_imbalance.py` 同步 dump cmatrix 并按默认充电算例比对。
- 实测（tol `1e-3` 未改，全 PASS）：
  - 平衡子集 `{150,150r,149,1}`：cmatrix ON max `|dV|` `7.919e-07 p.u.` @1.1、max `|dI|` `7.091e-07 p.u.` @sw1.1、max `|dI0|` `2.363e-07 p.u.` @l115、max `|dVUF|` `2.586e-05 pp` @150；OFF 为 `7.920e-07` / `7.089e-07` / `2.363e-07` / `2.586e-05`；接入前（OpenDSS ON vs 0.6.4 无充电）`|dV|` `7.910e-07`、`|dI|` `1.967e-06`、`|dI0|` `2.063e-07`、`|dVUF|` `2.586e-05`。ON−OFF 作用量两侧一致：OpenDSS `|dV|` `1.446e-08` / `|dI|` `1.967e-06` / `|dVUF|` `6.301e-08`，MoonBit `1.441e-08` / `1.967e-06` / `6.268e-08`。
  - 多负荷不平衡子集（9×phase-1，25 母线 / 24 支路）：cmatrix ON max `|dV|` `5.455e-06 p.u.` @150.1、max `|dI|` `5.552e-06 p.u.` @l61.2、max `|dI0|` `5.584e-07 p.u.` @l115、max `|dVUF|` `1.819e-04 pp` @150（最大 VUF OpenDSS `0.433761 % @51` / MoonBit `0.433610 % @51`）；OFF 为 `5.456e-06` / `1.613e-06` / `5.375e-07` / `1.819e-04`；接入前（ON vs 无充电）`6.785e-06` / `4.615e-05` / `3.820e-07` / `1.819e-04`。ON−OFF 作用量：OpenDSS `3.858e-06` / `4.615e-05` / `2.187e-05`，MoonBit `3.857e-06` / `4.615e-05` / `2.186e-05`。接入后 max `|dI|` 约降 8.3 倍，max `|dV|` 降到源母线既有的 `5.455e-06` 残差；VUF 仍在 `<0.5%`，不改变 M1b/0.5% 选择口径。
  - 单负荷不平衡子集 `S66c`（默认充电）：max `|dV|` `1.455e-06 p.u.` @150.3、max `|dI|` `1.013e-05 p.u.` @l64.3、max `|dI0|` `6.113e-07 p.u.` @l115、max `|dVUF|` `4.853e-05 pp` @150；最大 VUF OpenDSS `0.326454 % @66` / MoonBit `0.326429 % @66`。
- 回归单测新增 `dist/charging_matrix_test.mbt`（5 条）：Y3 互导纳乘法、半充电分配/保留对角/断相屏蔽、solver 互导纳回代、`l115` CMatrix p.u. 值闭式锁定（`2.851710072 / 3.004631862 / 2.71134756` 对角、`-0.920293787 / -0.350755566 / -0.585011253` 互容）、支路数不匹配报错；四后端测试 250 → **255**。
- 文档同步：`docs/SCOPE.md`、`docs/VERIFICATION.md`（新增 §3.1.8，更新 §3.1.5 / §3.1.6 / §5 / §6）、`docs/ieee123-gap.md`（缺口表第 2 项改为已接入，M1b 其余仍未做）、`docs/ROADMAP.md`、`README.md`、`README_EN.md`、`DELIVERY.md`、`CONTRIBUTION.md`、`docs/evidence/2026-12-17-ieee123-cmatrix-solver/README.md`；旧证据 README 补 0.6.5 指向；安装锚点 0.6.5，`moon.mod` 0.6.5。
- 回归（2026-12-17）：17 个 `check_*.py` 全部 exit 0（容差、既有 `KNOWN-DIFFERENCE`、官方 DSS 均未改）；四后端测试 native / js / wasm / wasm-gc 各 255/255；`check-release.ps1` 通过。

## [0.6.4] - 2026-12-17

### 修复（IEEE 123 线路参数换算：`sw1` 被放大 1000 倍）

- `scripts/check_ieee123_subset.py` 的 `subset.json` 增加 `sw1_rmat` / `sw1_xmat` / `sw1_length`（从 OpenDSS `Lines.RMatrix()/XMatrix()/Length()` 读取，不再只导出硬编码 `r1_ohm`）；`scripts/gen_ieee123_subset.py` 的 `sw1` 改为 `RMatrix/XMatrix × Length / Z_base` 生成 3×3 矩阵（`diag = 1e-6 Ω / 3.46112 = 2.88924e-7 p.u.`，互阻抗 0），旧值把 `r1=1e-3 Ω` 当总电阻（`2.889238e-4 p.u.`），放大 **1000 倍**。`dist/ieee123_subset.mbt` 重新生成；另两个子集（`ieee123_imbalance*`）原本就按矩阵生成，不受影响。
- 新增单测 `dist/ieee123_cmatrix_test.mbt` 锁定三个子集的 `sw1` 等效阻抗（`Zaa = 1e-6/Z_base`，容差 `1e-12 p.u.`，互阻抗 0）；四后端测试 **249 → 250**，全部通过。
- 修复后平衡子集 `check_ieee123_subset.py`（tol `1e-3` 未改，exit 0 PASS）：max `|dV|` `7.795e-06 → 7.910e-07 p.u.` @1.1、max `|dI|` `1.967e-06 p.u.` @l115.2、max `|dI0|` `1.555e-07 → 2.063e-07 p.u.` @l115、max `|dVUF|` `2.240e-04 → 2.586e-05 pp` @150；`VUF 1` MoonBit `0.014851 → 0.014710 %`（OpenDSS `0.014733 %`），`VUF 149` `0.000259 → 0.000009 %`；`I0 sw1/l115` 两侧 `0.008949 p.u. @ -26.591°`。OpenDSS 把 `sw1 length=1.0` 模拟旧错值 vs 正确：小平衡子集 max `|dV|` `7.749e-06 p.u.` @149.1。
- 多负荷 / 单负荷不平衡子集结果不变（`check_ieee123_imbalance*.py` exit 0；最大 VUF `0.433761 % @51` / `0.326454 % @66`）。

### 新增（IEEE 123 cmatrix 独立对照与 0.5% VUF 缺口归因，证据目录）

- 新增只读审计脚本 `scripts/audit_ieee123_cmatrix.py` 与证据目录 `docs/evidence/2026-12-17-ieee123-cmatrix/`：`lines_cmatrix.json` 导出官方模型全部 **126 条线路**的 OpenDSS `RMatrix/XMatrix/CMatrix`（3×3，含互感）与 p.u. 换算；`e1_baseline_voltages.json` 导出全模型 132 母线 + 三个 E1 子集电压解；`attribution.json` 存原始对照与扰动读数；`README.md` 给口径、修复前后对照、归因表与两个选项代价；`e1_subset_check.txt` 是修复后子集输出。
- 矩阵逐元素对照：`dist/` 三个生成算例覆盖 26 条线路 / 246 个矩阵元素，修复后最大差 `4.992e-13 p.u.`（`l53` bc，12 位小数舍入量级）；修复前唯一 >1e-10 的条目是 `sw1`（ΔR `2.886349e-04 p.u.` / `9.99e-04 Ω`，相位 aa/bb/cc，ΔX 0）。
- 0.5% 缺口归因（OpenDSS 对 OpenDSS 敏感度估算，**估算不是实测**，M1b 未做）：M1a 多负荷子集 `0.433761 % @51`，全模型 `1.143379 % @300`（公共 25 母线 `1.064711 % @60`），差 `0.709617 pp`（公共 `0.630950 pp`）；四项估算：线路换算修复后 ≈0（修复前 ≤`7.749e-6 p.u.`）；负荷模型 `model=1/2` 切换 ±0.06–0.12 pp（`max |dV|` `3.629e-3` / `7.226e-3 p.u.`，互差 `1.0845e-2 p.u.`）；档位一档 `+0.625%` 最多 `0.0286 pp`（全模型，实际两侧都在 `1.0`，≈0）；其他（其余 82 条负荷 + 拓扑 + 4 组电容 + 充电 + 源阻抗）约 `0.667 pp`（≈94%，其中电容 `+0.0415 pp`、子集外母线 `+0.0787 pp`）。结论：缺口主因不是 E1 子集换算/档位，而是全模型其余负荷与拓扑；规则内已无更多同相位合格负荷，达到 ≥0.5% 只能改选型规则或进 M1b。
- `docs/ROADMAP.md` IEEE 123 行补 cmatrix 对照结论与证据路径；`docs/SCOPE.md` §5 M1、`docs/VERIFICATION.md`（新增 §3.1.7、更新 §3.1.5、§5、§6）、`docs/ieee123-gap.md`、`cases/ieee123/README.md`、`README.md`、`README_EN.md`、`DELIVERY.md` 同步平衡子集新数字、证据路径与 0.6.4 安装锚点；`docs/evidence/2026-12-16-ieee123-baseline/README.md` 等三份证据 README 同步。

### 日期纠正与目录改名

- 按 git 实际提交日期（`git log --format=%cs` 全为 `2026-12-16`）把文档中的未来日期（12 月 17/18 日，共 71 处）改为 `2026-12-16`；`CHANGELOG.md` 的 `0.6.0`–`0.6.3` 标题日期一并改为 `2026-12-16`。
- 用 `git mv` 把三个证据目录改名为 `docs/evidence/2026-12-16-ieee123-baseline/`、`docs/evidence/2026-12-16-ieee123-imbalance/`、`docs/evidence/2026-12-16-ieee123-imbalance-multi/`；脚本里的 `OUTDIR` / `SRC` 与生成物注释路径同步，重跑 `check_ieee123_*.py` / `gen_ieee123_*.py` 全部 exit 0。
- 回归（2026-12-17）：四后端测试 native / js / wasm / wasm-gc 各 **250/250**；17 个 `check_*.py` 与新增只读审计脚本逐条 exit 0；容差、既有 `KNOWN-DIFFERENCE`、官方 DSS 均未改。

## [0.6.3] - 2026-12-16

### 新增（M1a ②③ 第三组：官方多负荷不平衡子集）

- 同一份官方 IEEE 123 三线模型上的**多负荷不平衡官方节点子集**：按同一选型规则（官方 `Phases=1` spot load；Wye、Model=1、挂三相母线、上游全为三相线路或三相 `reg1a`；不按 VUF 筛选），89 条中合格 15 条（phase 1 有 9 条 / 275 kW，phase 2 有 2 条 / 90 kW，phase 3 有 4 条 / 190 kW）；优先同相位累加，取 **phase 1 全部 9 条** `S1a, S7a, S42a, S49a, S51a, S52a, S53a, S60a, S63a` 的上游链并集：**25 个官方母线 / 24 条官方支路（`reg1a` + 23 条三相线路 / 开关）**，其余两侧禁用。
- 新增 `scripts/check_ieee123_imbalance_multi.py`、`scripts/gen_ieee123_imbalance_multi.py`、`dist/ieee123_imbalance_multi.mbt`、`examples/ieee123_imbalance_multi_demo/` 与证据 `docs/evidence/2026-12-16-ieee123-imbalance-multi/{opendss.json,moonbit.json,README.md}`（逐母线 VUF 表、逐线路 I0 幅值相角表、被排除 74 条官方单相负荷清单）。单负荷子集 `S66c` 保留为对照算例、未改。
- 实测（容差 `1e-3` 不变，exit 0 PASS）：max \|dV\| `6.785e-06 p.u.` @63.1、max \|dI\| `4.615e-05 p.u.` @sw1.2、max \|dI0\| `3.820e-07 p.u.` @sw3、max \|dVUF\| `1.819e-04` 百分点 @150；OpenDSS / MoonBit 最大 `VUF` `0.433761 %` / `0.433588 %` @51（差 `1.734e-04` 百分点）；MoonBit `sweep` 7 次迭代。
- **目标 `≥0.5 %` 未达到，本子集即规则内实测上限**：同相位 phase 1 的 9 条合格负荷已全用；跨相位加满 15 条合格负荷反而降到 `0.341140 % @63`（负序部分抵消）；其余 74 条官方单相负荷被排除（Delta 7 / Model=2或5 24 / 单相上游链或单相母线 43）。结论：继续提高 `VUF` 只能改选型规则或进 M1b 全模型（全模型 `1.143379 % @300`）。**口径**：官方三线模型 + 官方节点多负荷不平衡子集，**不是全模型、不是四线制**；官方 DSS 不改、容差与既有 `KNOWN-DIFFERENCE` 不改；`cmatrix` 对地充电矩阵未做（本子集未启用 `with_line_charging`，残差仍在 1e-3 内）。
- 回归（2026-12-16）：全量 **17 个 `check_*.py` 逐条 exit 0**（新增多负荷脚本；两条既有 `KNOWN-DIFFERENCE` 未改）；四后端测试 native / js / wasm / wasm-gc 各 **249/249**。CI examples job 新增一步跑 `check_ieee123_imbalance_multi.py`。
- 文档：`docs/SCOPE.md` §5 M1a 口径扩为「① + ②③（平衡子集 + 多负荷不平衡子集）」、单负荷子集保留为对照、M1b 全模型仍未做；`docs/VERIFICATION.md` §3.1.6 补多负荷结果，§3.1 / §5 / §6 同步到 17 个脚本；`README.md`、`README_EN.md`、`DELIVERY.md`、`docs/ROADMAP.md`、`CONTRIBUTION.md`、`docs/ieee123-gap.md` 同步。

## [0.6.2] - 2026-12-16

### 新增（M1a ②③ 第二组：官方不平衡子集）

- 官方 IEEE 123 三线模型上的**不平衡**官方节点子集：18 个官方母线、17 条官方支路（`reg1a` + 16 条三相线路 / 开关）与一个官方单相 spot load `S66c`（75 kW + j35 kvar，Wye，Model=1，phase 3，母线 66），其余两侧禁用。选型规则：官方 89 条 `Phases=1` 负荷里取 Wye / Model=1 / 三相母线 / 上游全为三相支路（不含单相调节器组、1/2 相线路、`XFM1`）的最大功率负荷（75 kW），不是按 VUF 换子集凑大。
- `scripts/check_ieee123_imbalance.py` 在 OpenDSS 侧禁用子集外元件并 dump `docs/evidence/2026-12-16-ieee123-imbalance/opendss.json`，调 `examples/ieee123_imbalance_demo` 与 MoonBit 侧逐项比对并写 `moonbit.json`；`scripts/gen_ieee123_imbalance.py` 从同一份 JSON 生成 `dist/ieee123_imbalance.mbt`。容差沿用 `1e-3`，未放宽。
- 实测（exit 0 PASS）：max \|dV\| `1.174e-05 p.u.` @66.1、max \|dI\| `8.161e-05 p.u.` @l115.2、max \|dI0\| `6.918e-07 p.u.` @l65、max \|dVUF\| `4.853e-05` 百分点 @150；OpenDSS / MoonBit 最大 `VUF` 均为 `0.326454 %` / `0.326487 %` @66（差 `3.272e-05` 百分点）；16 条线路 `I0` 两侧均 `0.016794`–`0.016795 p.u.` @ `94.608`–`94.609°`；MoonBit `sweep` 7 次迭代。
- **`VUF` 实测量级 `0.326454 %`，未达 `≥0.5 %` 目标**：单个官方单相 spot load 最大 75 kW 只占每相 1666.7 kVA 基准的 4.5%，只能推到 0.326 %（比平衡子集 `0.014733 %` 高约 22 倍）；全模型 `1.143379 %` 是多条单相负荷叠加，全模型量级 ③ 仍属 M1b。**口径**：官方三线模型 + 官方节点子集（含单相负荷），**不是全模型、不是四线制**；不拿 33 节点或星形等效代替；官方 DSS 文件不改。
- 回归：2026-12-16 全量 16 个 `check_*.py` 逐条 exit 0（新增 `check_ieee123_imbalance.py`；既有容差、两条 `KNOWN-DIFFERENCE` 未改）；四后端测试 native / js / wasm / wasm-gc 各 249/249。CI examples job 新增 `Compare IEEE 123 official-node imbalance subset with OpenDSS` 一步。
- 文档：`docs/SCOPE.md` §5 M1a 改为「① + ②③（平衡子集 + 不平衡子集）」、`VUF` 量级限制改按实测（不平衡子集 `0.326454 %`，未达 0.5 %，全模型量级仍属 M1b）；`docs/VERIFICATION.md` 新增 §3.1.6 与 §5 / §6 全量重跑 16 条；`docs/evidence/2026-12-16-ieee123-baseline/README.md` 的 `VUF` 量级限制同步更新；`docs/ieee123-gap.md`、`README.md`、`README_EN.md`、`DELIVERY.md`、`docs/ROADMAP.md`、`CONTRIBUTION.md` 同步；`docs/evidence/2026-12-16-ieee123-imbalance/` 含两侧 JSON、逐母线 VUF 表与 I0 表、README。

## [0.6.1] - 2026-12-16

### 修复

- IEEE 123 对照脚本的 CI 跨平台修复转正：`scripts/check_ieee123_opendss.py` / `check_ieee123_subset.py` 在大小写敏感文件系统（Linux CI）上编译官方模型失败，原因是 `IEEE123Master.dss` 第 31 行 `Redirect IEEELinecodes.DSS` 与实际文件名 `IEEELineCodes.DSS` 大小写不同；脚本改为把 `cases/ieee123/` 的四份 DSS 暂存到临时目录、在大小写敏感文件系统上补 `IEEELinecodes.DSS` 别名后再 `compile`（仓库里的官方文件不改）。该修复提交 `26f0dc7` 在 `v0.6.0` 之后进入 `main`，本版把它收进正式发布。

### 文档

- `docs/SCOPE.md` §5 M1 与 `docs/evidence/2026-12-16-ieee123-baseline/README.md` 的口径铁律补上「`VUF` 量级限制」：子集上 `VUF` 实测只有 `1e-4`–`1e-2` 百分点（母线 1 最大 `0.014733` %），比全模型 `1.143379` % 低两个数量级，因此验收 ③ 的 E1 只证明「两侧在同一量级的小不平衡下一致」，**不等于**在真实不平衡工况下验证 `VUF`，全模型量级的 ③ 属 M1b（未做）；② 零序电流不受此限（`sw1`/`l115` 两侧同为 `0.008949 p.u.`）。**（2026-12-16 按新结果更新：该限制已在不平衡子集上补强，实测最大 `VUF 0.326454 % @66`，两侧差 `3.272e-05` 百分点，比平衡子集高约 22 倍；仍低于 `0.5 %` 目标，全模型量级 ③ 仍属 M1b，详见 `[0.6.2]` 与 `docs/evidence/2026-12-16-ieee123-imbalance/`。）**
- 证据 README 补「跨解释器复跑」：在 Python 3.13.16（首次取证为 3.13.5）上重跑两个脚本，输出除 `environment` 行的 Python 小版本外逐位不变，退出码 0。
- 库代码、版本号之外的对外能力状态均未改动：四后端测试仍为 native/js/wasm/wasm-gc `249 / 249 / 249 / 249`。

## [0.6.0] - 2026-12-16

### 新增（四线制内核，第 1 段；对外状态未变）

- 四线制内核（M1 第 1 段）：`dist/neutral.mbt` 增 `Z4`（对称 4×4 相—中性阻抗）、`Quad`（四导体电压/电流）与 `FwNet`；`dist/sweep.mbt` 增 `sweep4`，把中性点当作第 4 根导体、独立未知量参加前推回代（负荷按相对中性点电压取电流，中性线电流由 KCL 定，根中性点按 `Grounding` 的 Solid / Impedance 处理）；新增 `dist/sequence.mbt`：序→相逆变换、零序电流/电压、`Grounding` 与零序阻抗闭式 `Z0 = Zs + 2Zm + 3(Znn + Zg)`。原有 `neutral_voltages*` 与三相 `sweep` 不变。
- 第 1 段验收：两母线单相四线制网络与闭式解析解逐项对上（1e-12 量级，含经阻抗接地变体）；中性线阻抗取 1e-12 p.u. 时退化回三相解，实测逐母线最大差 `6.48e-16` / `2.68e-15 p.u.`（< 1e-10）；四后端测试 244 → 249，全部通过；既有对照重跑（**9 个对照 .py / 10 个对照值**）全部 exit 0，数值与改前一致（IEEE 4 `1.077e-4`、IEEE 13 `4.028e-5`、相角 `7.921e-4°`、三角 `3.027e-5`、充电增量 `3.695e-9`）。
- 第 1 段文件规模：`dist/neutral.mbt` +244、`dist/sweep.mbt` +199、`dist/sequence.mbt` 98、`dist/fourwire_test.mbt` 261。

### 新增（M1 第 2 段 · 验收 ① 的 E1 参考，对外状态未变）

- 显式四线制参考算例（本仓自建，3 母线 × 4 导体、单点直接接地、不平衡单相负荷）：`docs/evidence/2026-12-16-four-wire-reference/four_wire_case.json` 是**唯一数据源**，OpenDSS 侧 `scripts/check_fourwire_opendss.py` 直接读它，MoonBit 侧 `scripts/gen_fourwire_case.py` 读同一份 JSON 生成 `dist/fourwire_case.mbt`；另有 `examples/fourwire_demo` 输出逐导体量。
- 实测（容差 `3e-4 p.u.`）：逐母线电压（3×4）最大差 `2.864e-05 p.u.`；逐线路电流（2×4，含两条中性线）最大差 `1.262e-04 p.u.`（L1 中性线）；`check_fourwire_opendss.py` exit 0，**PASS**。
- 口径：**参考解由 OpenDSS 求解，网络数据由本仓构造**；4×4 矩阵的构造假设见证据目录 README。验收 ②③（官方 IEEE 123 三线模型的零序电流与 VUF）随后在 2026-12-16 以「官方节点子集」拿到 E1（见下一条），M1 在 SCOPE §5 拆为 M1a（完成）/ M1b（未做）；对外能力状态仍是「后续里程碑」，§3 不新增条目。
- 调试记录：OpenDSS 里负荷名 `L1/L2/L3` 与线路名 `L1/L2` 重名会把三个负荷并成最后一个（250 kW），改名 `LD1..LD3` 后正常；`vminpu` 默认 0.95 会把 0.9 p.u. 附近的恒功率负荷折成恒阻抗，已放宽到 0.5/1.5 并在证据里写明。

### 新增（M1 第 2 段 · 官方 IEEE 123 基线 + 官方节点子集 ②③ E1；M1a 完成）

- 阶段 1 基线：`scripts/check_ieee123_opendss.py` 编译求解官方 `cases/ieee123/IEEE123Master.dss`（三线、`nphases=3`），输出 `docs/evidence/2026-12-16-ieee123-baseline/01_opendss_baseline.txt`（414 行）：`converged=True`、3 次迭代、132 母线（71 个三相）、126 线路（67 个三相）、`max |I0| = 56.388417 A @ l115`、`VUF max = 1.143379 % @ 300`。本机 `opendssdirect 0.9.4` 静默拒绝 `controlmode=on`，基线显式设 `controlmode=off`（4 台调节器停默认档），已在输出与证据 README 写明。
- 阶段 2 路线 A（官方节点子集两侧对照，E1）：只保留官方节点 `{150, 150r, 149, 1}` 的官方 `reg1a`、`sw1`、`l115`、`S1a`（其余 `line/load/transformer/capacitor/regcontrol` 两侧都禁用），`scripts/check_ieee123_subset.py` 在 OpenDSS 侧 dump `subset.json` 后调 `examples/ieee123_subset_demo` 比对；`scripts/gen_ieee123_subset.py` 从同一份 JSON 生成 `dist/ieee123_subset.mbt`。实测（容差 `1e-3`）：max \|dV\| `7.795e-06 p.u.` @1.1、max \|dI\| `1.967e-06 p.u.` @l115.2、max \|dI0\| `1.555e-07 p.u.` @l115、max \|dVUF\| `2.240e-04` 百分点 @149；`I0 sw1/l115` 两侧 `0.008949 p.u.`（相角差 `0.001°`）；`check_ieee123_subset.py` exit 0 PASS。
- 口径：这是「**官方三线模型 + 官方节点子集**」两侧对照，**不是全模型、不是四线制**；① 是自建显式四线制算例；不得写成「与官方 IEEE 123 一致」。全模型缺口与补齐代价粗估见 `docs/ieee123-gap.md`（路线 B 合计约 10–18 人日，本轮不实施）；SCOPE §5 M1 拆 M1a（① + 官方节点子集 ②③，完成）/ M1b（全模型 132 母线，未做），状态仍是「后续里程碑」。
- 全量回归（2026-12-16）：既有 13 个 `check_*.py` 加本轮新增 2 个（`check_ieee123_opendss.py`、`check_ieee123_subset.py`）共 **15 个脚本逐条 exit 0**；既有容差、既有 `KNOWN-DIFFERENCE`、4 个 `#skip` 均未改；四后端测试各 **249/249**。
- 文档：`docs/evidence/2026-12-16-ieee123-baseline/{01_opendss_baseline.txt,subset.json,README.md}`、`docs/ieee123-gap.md`、`docs/VERIFICATION.md` §3.1.4 / §3.1.5 / §5 / §6（全量重跑逐条 exit）、`docs/SCOPE.md` §5 M1（M1a/M1b）、`cases/ieee123/README.md` 状态、`docs/ROADMAP.md` 的 123 行与发布行；CI examples job 增两步：`check_ieee123_opendss.py` / `check_ieee123_subset.py`。

### 修复

- `scripts/check_ieee123_opendss.py` / `check_ieee123_subset.py` 在 CI（Linux，大小写敏感文件系统）上编译官方模型失败：`IEEE123Master.dss` 第 31 行 `Redirect IEEELinecodes.DSS` 与实际文件名 `IEEELineCodes.DSS` 大小写不同；脚本改为把 `cases/ieee123/` 的四个 DSS 暂存到临时目录、在大小写敏感文件系统上补 `IEEELinecodes.DSS` 别名后再 `compile`（仓库里的官方文件不改；Windows 本地结果逐位不变）。修复前 CI `run examples (native)` 的 `Record IEEE 123 official-model OpenDSS baseline` 步骤失败（GitHub annotation 只给出 `Process completed with exit code 1.`，日志下载接口返回 403）；修复后本机两脚本 exit 0、两份证据文件内容未变。该修复作为发布提交之后的 CI 跨平台修复提交（`26f0dc7`），tag `v0.6.0` 仍指发布提交 `4939126`，因此 `v0.6.0` 时 `main` 相对 tag 领先 1 个提交；该提交连同其后的文档校准已在 `0.6.1` 一并发布（`v0.6.1` 与 `main` 同点），库代码与 `0.6.0` 的已发布包内容不变。

## [0.5.0] - 2026-12-14

### 文档

- 新增 [`docs/SCOPE.md`](docs/SCOPE.md)：全仓唯一的范围出处。三分状态只有「已支持 / 后续里程碑 / 永久非目标」；每条「已支持」同时给出实现文件、测试文件与真实证据（E1 第三方对照 / E2 可复现实测 / E3 精确断言，且 E3 只许用于纯计算与编解码）；「后续里程碑」逐条给出要补的模块、卡点、验收判据与本轮不做的理由；并含**三算例同解（IEEE 33 / CIGRE MV / Kerber）的唯一口径表**（基准、母线数、收敛判据 1e-12、迭代、容差、最大残差、证据位置）。
- 引用关系收口：README 中英的「已知边界」、`docs/ROADMAP.md` 头部的状态词表与终态声明、`docs/VERIFICATION.md` §3.0 的层口径、`DELIVERY.md` 的能力段与 `CONTRIBUTION.md` 的边界段，全部改为一句定性句 + 指向 SCOPE，不再各自复述能力清单与同解数字；README_EN 的两处 RSS「未测」旧说法同步为永久证据缺口。
- 按三指头规则**降级三条**：OLTC 控制器、ZIP 静态负荷、中性点位移由「已支持」降为「后续里程碑」（SCOPE §5 的 M5 / M6 / M7，附判据）；分配器累计分配量与与外部工具的墙钟 / 内存横向排名明确为**永久非目标**（SCOPE §6，两者都不是待补）。
- 状态词表统一：`docs/ROADMAP.md` 与 `docs/VERIFICATION.md` §6 / §6.1 里残留的「待补（实现缺口）/ 待补（证据缺口）」全部改成「后续里程碑」或对应 SCOPE 条目号，不再出现第四种状态。
- 本轮**不改代码、不改 `cases/` 输入、不改任何容差**；四后端测试仍为 244/244。

### 新增

- CIGRE MV 与 Kerber 两个同输入同解算例进入第一层：`dist/cigre_mv.mbt`（18 母线 / 17 支路，两台 110-20 kV、25 MVA 变压器、30° 相移、线路充电）与 `dist/kerber.mbt`（294 母线 / 293 支路，10-0.4 kV、0.63 MVA）。本机实测逐母线 |V| 最大差 `1.406e-8 p.u.`（CIGRE MV，@11）与 `8.943e-10 p.u.`（Kerber，@285），网损差 `9e-9 MW` / `6e-12 MW`。测试计数 241 → 244。

### 修复

- CIGRE MV 残差根因：初版只算 12 条两端闭合线路，漏了三条**单端带电**的常开联络线（6–7、11–4、14–8）。pandapower 默认 `neglect_open_switch_branches=False`，开断开关不删支路、而是在开断端造辅助母线，支路仍带电、对地电容仍入解。补上后残差 `2.867e-4` → `1.406e-8 p.u.`，对照测试由 `#skip` 转正式断言。

### 文档

- `docs/VERIFICATION.md` §3.0 第一层由「单算例」改为三算例表；新增 §3.8（CIGRE MV 定位过程与四个对照实验、Kerber 的同口径励磁处置）；§5 补两行容差依据；§6 关闭「扩大同解样本」与「CIGRE MV 未采纳」两项。
- ROADMAP 对应行由「待补（证据缺口）」改为「已支持」；README / README_EN / DELIVERY / CONTRIBUTION / VERIFICATION / ROADMAP 六处测试计数同步为 244。
- Kerber 的同口径动作写明：pandapower 侧把变压器励磁支路置零（原始 `pfe_kw=1.18`、`i0_percent=0.1873`），影响实测为网损 `4.314e-3 → 3.134e-3 MW`、逐母线电压最大变化 `1.06e-5 p.u.`。

### 文档

- 第五组 RegControl 对照改判：`PASS（容差 2 档）` → `KNOWN-DIFFERENCE`，**不作通过性证据**。理由：两侧下游不是同一张网，档位相等在此不是良定义命题；`2 档 / 0.02 p.u.` 由 `c0a5868` 引入且刚好盖住实测差，不能当验收门限。脚本 `scripts/check_ieee13_regcontrol_opendss.py` 同步把阈值改名为回归上界、去掉 `PASS` 字样；可证伪的替代判据（同馈线 DSS、要求 0 档）写进 §3.6。
- 分配量证据缺口定死为**永久证据缺口**：实测 `~/.moon/lib/core` 下 143 个 `.mbti` 无任何分配计数 API（`alloc_count` / `allocation` / `heap_size` / `gc_stats` 命中 0），本库不自建分配器伪造该指标；RSS 三项为替代证据（§6、§4.2.1、ROADMAP、README、CONTRIBUTION）。
- 扩大 pandapower 同解样本：实测 `case9` / `case14` / `case118` 均为环网 + PV，超出单源辐射 PQ-only 模型（逐项数据见 §6）；CIGRE MV 模型已接入 `dist/cigre_mv.mbt`（15 母线 / 12 在运线路 / 2 台 110/20 kV 变压器 / 线路充电），但逐母线 \|V\| 残差 2.867e-4 p.u.、根因未定位，对照测试标 `#skip`、**未采纳**；§3.0 明写第一层仍为单算例。
- 版本对齐：`v0.4.0` 指向发布提交 `f9e31a7`，本文档提交在其后（不改代码）；DELIVERY / README_EN / ROADMAP 的「数字对应哪一版」措辞随之校准。
- 测试计数校准：源码树新增 1 条 CIGRE MV 自洽用例（1 条对照标 `#skip`），四后端由 240/240 变为 **241/241**；README / README_EN / DELIVERY / CONTRIBUTION / `docs/VERIFICATION.md` / ROADMAP 一并改为「源码树 241、`0.4.0` 发布时点 240」。

## [0.4.0] - 2026-12-14

### 新增

- 调压器动作延时、最小间隔与双向判据：`run_ldc_phases` 增 `delay_ticks` /
  `min_interval_ticks`（同方向越界连续 `delay+1` 拍才动作；同一相两次动作至少间隔
  `min_interval` 拍）；`LdcCompensator::with_reverse` / `status_dir` /
  `power_flows_reverse` 支持功率倒送时改用反向目标与死区。`LdcRunPhases` 增 `reverse()`
  逐相方向标记。
- IEEE 33 节点（Baran & Wu）标准算例：`cases/ieee33/case33bw.json`（pandapower 3.5.6
  `networks.case33bw()` 导出，带 provenance 与它自己的解）、`dist/case33.mbt`（由 fixture
  按固定公式生成）、`examples/ieee33_demo`、`scripts/check_ieee33_pandapower.py`。
- `scripts/derive_regcontrol_ct_scale.py`：CTRating 不可读时，由 OpenDSS 停位反推
  补偿标尺，输出可复现的推导表。
- 分相独立调压：`TxSpec` 增加可选逐相变比（`with_phase_ratios` / `ratio_of`），
  `tx_secondary_voltage` / `tx_primary_current` 逐相生效，`DistEdge::with_phase_ratios`
  供控制层使用；JSON 写 `tx.ratio_phase`，CSV 的 `[edges]` 增 `tx_ratio_b` /
  `tx_ratio_c` 两列（21 列，旧 19 列继续可读），往返逐字段相等。
- `run_ldc_phases`：三台单相调节器各挂一相、档位分别演进；`LdcRunPhases` 给出逐相
  停位、逐相入带、逐相动作次数与逐轮轨迹。`run_ldc` 保留为「三相同一初始档位」的
  特例。
- `LdcCompensator::pt_voltage_zone` / `ct_current_zone` / `evaluate_zone`：PT/CT
  折算基准改由 `ZoneBase` 单点提供；`run_ldc*` 的入参由两个裸数换成 `ZoneBase`。
- `scripts/check_ieee13_regcontrol_opendss.py`：第五组对照（OpenDSS RegControl
  停位 vs 本库分相闭环停位），纳入 CI examples job。
- `examples/bench_memory` 新增 `hold_ms` 参数、`scripts/bench_memory_rss.ps1` 新增
  `-HoldMs`：单次求解后自旋指定毫秒，让宿主采样拿到样本；单次峰值 RSS 从「未测」
  变成实测（§4.2.1）。

- `dist/provenance.mbt`：`Provenance` 记录基准数据来源、每个电压区基准（含派生的
  相电压 / 阻抗 / 电流基准）与每台变压器铭牌出处；`power_flow_result_to_json_traced`
  把 provenance 写进结果 JSON，`prov` 为空、来源为空或没有声明任何电压区基准时返回
  `Err`，不输出追不回去的结果。
- `dist/charging.mbt`：线路对地电容按 pi 模型把每相电纳折半并入两端母线并联导纳；
  `case_ieee13_series_profile_charged()` 与 `cases/ieee13/IEEE13-series-charged.dss`
  配套，`examples/ieee13_charging_demo` 同时打印开启 / 关闭两组电压。
- `case_ieee13_xfm1_asym_profile()` 与 `cases/ieee13/IEEE13-series-xfm1-asym.dss`：
  逐绕组 `%Rs=[0.55,0.85]`（串联总 1.4%）的对照变体，接入
  `scripts/check_ieee13_xfm1_opendss.py` 第三个变体。
- `examples/ieee13_ldc_demo`：LDC 闭环在真实调压器剖面上的调压前后逐节点对照，
  台账补偿阻抗与零补偿两组参数各跑一次。

### 变更

- 测试计数 230 → 240：新增延时 / 最小间隔 / 双向判据 / 反送方向共五条、IEEE 33 自洽两条、CSV 21 列向后兼容一条（旧 19 列可读、新列往返逐字段相等）。
- **CT 折算口径**：参与 LDC 补偿的电流改为「相对 CT 一次额定值的标尺值」，补偿阻抗
  R/X 按**伏特**解释（与 OpenDSS RegControl 一致）。旧口径把二次安培直接乘欧姆，
  对 reg1 的 592 A 算出 40 V 降，导致台账参数下 16 次动作顶到 +16 档也进不了带；
  修正后同工况只需约 8 V，三相分别停在 +8 / +5 / +7 并全部入带（9 次求解）。
- 台账 `cases/ieee13/IEEE13-official.dss` 的 `controlmode=on` 在本机 opendssdirect
  0.9.4 下被静默拒绝（`Solution.ControlMode()` 回读 -1，调节器不动）；对照脚本显式
  改 `static` 并在回读不为 0 时失败。`dump_ieee13_official.py` 的快照即在此状态下
  取得，快照里三台 tap=0 不代表控制器判定过在带内。
- `scripts/check_ieee13_pandapower.py` 口径对齐：线路正序 / 零序自阻抗改由 3x3 相
  阻抗矩阵推导（`z1 = (ΣZ_ii − ΣZ_ij)/3`、`z0 = (ΣZ_ii + 2ΣZ_ij)/3`），不再把相自
  阻抗当正序阻抗。残差从 `7.828e-2` 降到 `1.236e-2 p.u.`。仍超 OpenDSS 容差，脚本
  改为输出 `KNOWN-DIFFERENCE` 并以文档化归因上界（2e-2 p.u. / 0.6°）作为回归门禁，
  纳入 CI examples job。
- 网络节点 CSV 表头由 7 列扩到 19 列（新增 `ga..bc` 与 `dab_p..dca_q`），旧表头
  继续接受。
- 测试计数 226 → 230（四后端本机各 230/230）。

### 文档

- `docs/VERIFICATION.md` 新增 §3.6.1（RegControl CT 口径由停位反推）与 §3.7（IEEE 33 节点
  与 pandapower 逐母线比对）；§3.5 补加延时前后的停位与求解次数对照；§4.2.1 补运行时
  底噪与分配量替代指标；§5 增加 IEEE 33 对照容差行；§6 更新分配量未测口径。
- `docs/ROADMAP.md` 新增：调压器延时 / 间隔 / 双向、RegControl CT 口径反推、大算例
  （IEEE 33 / IEEE 123 两行；后者当时记 Planned，本轮改为「待补（实现缺口）」并注明属后续
  里程碑）、三相不平衡潮流缺口盘点（四条验收，待补：实现缺口）。
- `docs/VERIFICATION.md` 新增 §3.1.3（线路对地电容与逐绕组漏阻抗差异），重写
  §3.2 / §6.2 的 pandapower 口径与归因；§6.1 撤销「绕组间漏阻抗差异不建模」这条
  缺口，并把并联电容 / 三角负荷的 CSV 往返标记完成。
- `docs/VERIFICATION.md` §3.5 改为分相闭环实测，新增 §3.6（第五组对照）；§4.2.1
  单次峰值 RSS 补实测表；§5 增加停位容差行；§6 / §6.1 更新未执行项与调压器行。
- `docs/ROADMAP.md` 关闭调压器四项阻塞，单次峰值 RSS 转「已完成」，新增 tag 与
  Release 对齐条目（五个 tag 只在本地，未执行原因写明）。
- `cases/ieee13/README.md` 补两组变体剖面的边界与实测。
- **矛盾对账（本轮无功能改动）**：把「与 pandapower 对照」拆成两层，并只在 `docs/VERIFICATION.md` §3.0 定义一次——IEEE 33 同输入同解（逐母线 `2.247e-9 p.u.`、网损 `9.486e-9 MW`），IEEE 13 星形剖面为已知差异（`1.236e-2 p.u. / 0.548°`，未调容差）；README / README_EN / DELIVERY / CONTRIBUTION / ROADMAP 改为引用该节，不再各自概述。
- 修对撞原文①（调压器「未支持」vs 已实现 +8/+5/+7）：`README.md`「已知边界」、`README_EN.md` 未实现段、`CONTRIBUTION.md` 调压器边界、`docs/VERIFICATION.md` §6.1 调压器行与 §6、`README.md`「固定档位调压器」段、`README.md`「官方完整馈线」段、`cases/ieee13/README.md` 末段，以及 §3.3 的两条「未执行项」（其一仍写「第五组对照未执行」，与 §3.6 的 PASS 直接顶撞）与 §3.6 的「未做」行，共十一处仍写「时间延时 / 最小动作间隔与双向判据未建模」「闭环接入真实 IEEE 13 剖面、分相独立停位仍属未支持缺口」「控制律层（部分未支持）」「第五组对照未执行」，与 `1dc3853` 的实现（`delay_ticks` / `min_interval_ticks` / `with_reverse`、`run_ldc_phases` 停位 a=+8/b=+5/c=+7）及 §3.5 / §3.6 实测矛盾；十一处统一为「已支持（控制拍离散近似，非逐拍精确复现）」，并补 9 → 25 的求解代价说明。
- 修对撞原文②（单次峰值 RSS「未测」vs 已实测）：`CONTRIBUTION.md` 第 4 条写「单次峰值 RSS（未测）」、`README.md`「内存 RSS 基准」段写「本轮各档进程短于采样窗口、`samples=0`，单次峰值记未测」，与 §4.2.1 的 6.621 / 6.637 / 6.645 / 6.824 / 11.754 MiB（`-HoldMs 500`）矛盾；两处改为实测数字，并把「未测」限定在分配器累计分配量与分配次数（证据缺口，不是范围缺口）。
- CT rating 写成能力边界：`RegControls` 不暴露 CT rating 字段，k 由停位反推（区间 4.28–6.85），属推导而非直读（§6.1 行 + §3.6.1 + ROADMAP）；`README_EN.md` 的未实现清单把 CT rating 单列为证据缺口，与真秒级时序（实现缺口）分开；`README.md` 的 LDC 段补同一句口径边界。
- 状态三态收口：ROADMAP 顶部加状态词表（已支持 / 待补（实现缺口）/ 待补（证据缺口）/ 永久不做）与终态声明，逐行改写状态列；IEEE 123 拆成独立行并注明「后续里程碑，不是永久不做」；分配量标「待补（证据缺口）」并说明它是证据缺口而非范围缺口。头部「能力只有三种状态」与表内四行（待补按缺口性质拆两栏）的矛盾一并改掉；`README.md` 的「IEEE 123 仍是 Planned」与 `README_EN.md` 的 `## Planned` 小节标题改为后续里程碑 / 非永久排除，并引用同一词表。
- `PROVENANCE.md` 补 `cases/ieee33/case33bw.json` 条目：Baran & Wu 33 节点经 pandapower 3.5.6 `networks.case33bw()` 导出，记许可、`source` 字段与比对层级（§3.0 第一层）；此前该第三方数据文件不在来源清单里，属数据来源缺口。
- 版本对齐：记录 `v0.3.0` tag 指向 `aa0efbf`、源码树领先 5 个提交，明确 README / README_EN / DELIVERY 的实测数字对应源码树而非 Mooncakes 包；修掉「pandapower 对照仍为 FAIL」这类过期措辞。
- 测试计数：`docs/VERIFICATION.md` 头部与 §6 由 230/230（并残留一句 226/226 的自述）改为本机实测 240/240。

## [0.3.0] - 2026-12-09

### 新增

- xfm1 跨基准变压器声明层：`dist/txbase.mbt` 在既有折算公式之上补齐声明层。
  `ZoneBase::new(v_kv, s_kva)` 显式声明一个电压区的线电压基准与三相容量基准，
  派生 `phase_voltage_kv()`（kV LN）、`current_base_a()`（S/(√3·V_LL)）、
  `impedance_base_ohm()`（V_LL²/S_3φ），并提供 `to_line_kv()` / `to_amp()`
  把 p.u. 读回工程量。`TxNameplate::from_windings(...)` 按 OpenDSS 逐绕组口径
  录入铭牌并求和总 %R。`TxSpec::from_nameplate(np, primary, secondary)` 由铭牌
  与两侧基准推导求解器要的 k 与归算后的 z，两侧容量基准不同直接返回 Err，
  不再让算例作者手算两个数塞进 `TxSpec::new`。
- IEEE 13 xfm1 跨基准剖面：`case_ieee13_xfm1_profile()` 与
  `case_ieee13_xfm1_delta_profile()` 在星形 / 三角基线上追加 634 母线与
  633→634 的 4.16/0.48 kV、500 kVA wye-wye 变压器及 634 三相星形负荷，
  共 14 母线 13 支路。配套 `ieee13_primary_zone()` / `ieee13_secondary_zone()`
  给出 4.16 kV 与 0.48 kV 两个电压区（共用 5000 kVA 容量基准）。
  新增示例 `examples/ieee13_xfm1_demo`、`examples/ieee13_xfm1_delta_demo`，
  除逐母逐相 p.u. 模长 / 相角外，另打印 634 的 kV LN 物理读数与副边电流基准。
- OpenDSS 跨基准对照：新增 `cases/ieee13/IEEE13-series-xfm1.dss`、
  `IEEE13-series-xfm1-delta.dss`（`Set VoltageBases=[4.16, 0.48]`）与
  `scripts/check_ieee13_xfm1_opendss.py`，一条命令跑两个变体。除 35 个带电相的
  模长 / 相角外，另核对 634 三相 kV LN 物理读数——两侧分别用
  `ZoneBase::phase_voltage_kv()` 与 `Bus.kVBase()` 换算，都不写死 0.277 常数。
  本机实测：星形最大模长 4.734e-5 p.u.、相角 1.020e-3°；三角 3.395e-5 p.u.、
  7.148e-4°；634 物理读数最大误差 6.719e-6 / 4.714e-6 kV LN，全部 PASS。
- `dist/txbase_test.mbt` 由 6 条扩到 14 条：铭牌逐绕组求和、基准派生量、
  额定与非额定档位、非额定副边基准归算、容量基准不一致拒绝、非法输入、
  两个剖面端到端求解，以及跨基准剖面的 JSON 往返一致性。

### 修复

- 网络 JSON 序列化丢失母线并联导纳与三角负荷：`dist_net_to_json` 此前只写
  `id` 与 `load`，`dist_net_from_json` 只读这两项，导致带并联电容或三角负荷的
  网络导出再读入后元件被静默丢弃。IEEE 13 xfm1 剖面往返实测电压偏差达
  5.4e-3 ~ 1.5e-2 p.u.。现非零时写出 `shunt`（每相 `{g,b}`）与 `load_delta`
  （每相 `{p,q}`），读入缺键按全零处理，旧档语义不变；往返后逐相电压最大偏差
  降到 4.4e-16 p.u.。CSV 列格式未变，CSV 往返仍不带这两项，已在文档标注。

### 变更

- 台账口径纠正：xfm1 的 `%Rs=[0.55,0.55]` 是**逐绕组**值，串联总电阻为
  **1.1%**，此前 `docs/VERIFICATION.md` 与 `dist/txbase_test.mbt` 注释误记为
  总 %R=0.55。经 OpenDSS 实测确认后改正文档口径；`nameplate_leakage` 的函数
  行为本身无误（它收的就是两绕组之和），错的是把它标成 xfm1 总漏抗的注释。
- 求解器未改动：`tx_secondary_voltage` / `tx_primary_current` 共用同一个 k，
  在「两侧共用容量基准、电压基准各自声明」口径下即跨基准变压器的正确关系；
  恒功率负荷的 S_pu 只与容量基准有关、与电压基准无关，低压侧电流由
  I=conj(S/V) 自动落在副边电流基准上。
- 四后端本机实测由 207/207 增至 215/215（native / wasm / wasm-gc / js 均全过）。

## [0.2.7] - 2026-12-09

- LDC 闭环调档驱动：新增 `dist/ldc_loop.mbt` 与 `dist/ldc_loop_test.mbt`。把上轮的补偿折算 / 判据层接进真实求解迭代——按当前档位算调节器支路变比 `k=1+tap·step` → 前推回代求解 → 读受控母线 a 相电压相量与调节器支路 a 相电流相量 → `LdcCompensator::evaluate` 折算判方向 → 需动作则改一档重解，直到入带、顶限位或用完动作额度；`LdcRun` 记录最终补偿器、末次潮流解、入带标志、`(档位, 补偿点电压模长)` 轨迹、终止状态、求解次数与动作次数。三个防呆：同一档位不重复动作（防抖）；改档后必须重新收敛才允许下一次判定；顶到 ±16 限位即停且不计动作次数。七条单测在合成两节点馈线上锁定：欠压升一档进带（求解 2 次 / 动作 1 次，补偿点 120.397→122.870 V）、过压降两档进带（求解 3 次 / 动作 2 次，121.792→116.903 V）、带内零动作、上下限限位不动、动作额度用尽保留方向终态、普通线路 / 缺节点结构化报错。台账参数补偿器可穿过闭环跑通、电压有限。本轮**未**把闭环接进真实 IEEE 13 剖面：简化剖面上台账参数闭环 16 次动作未入带（终档 +8，仍判降档），根因指向既有缺口（633→634 跨基准变比、线路对地电容、三相共用档位近似）；第五组 OpenDSS RegControl 变体对照仍空缺，不调容差、不把未入带写成通过。既有四组 OpenDSS 对照结论与容差原样保留；四后端测试 200→207。
- LDC 线路压降补偿控制律（补偿折算 + 判据层，不含闭环调档循环）：新增 `dist/ldc.mbt` 与 `dist/ldc_test.mbt`。按 IEEE 13 官方台账 `cases/ieee13/IEEE13-official.dss` 第 44–46 行录入 RegControl 参数：VReg=122 V、Band=2 V（半宽 1 V）、PTRatio=20、CTPrim=700 A、R=3 Ω、X=9 Ω；CTSec=5 A 与档位 ±16 档为 OpenDSS 默认（台账未显式列出，模块注释标注）。折算口径：`V_pt = V_pu·V_nom_LN/PTRatio`，`I_ct = I_pu·(S_phase·1000/V_nom_LN)/(CTPrim/CTSec)`，补偿点 `V_comp = V_pt − I_ct·(R+jX)`，比较 `|V_comp|` 与 [121, 123] V 给出升档 / 降档 / 保持 / 顶上限 / 压下限判据，档位钳到 ±16。八条单测覆盖欠压升档、过压降档、带内保持、边界贴限、上下限限位、档位钳位、补偿阻抗改变动作方向翻转、PT/CT 基准折算。本轮**未**把 LDC 判据接入「求解→判动作→改 tap→重解」闭环迭代，也未接入 IEEE 13 剖面；闭环动作循环、分相独立停位与 RegControl 变体对照（第五组）仍阻塞，前置条件见 `docs/ROADMAP.md` 调压器条目与 `docs/VERIFICATION.md` §3.3、§6.1。既有四组 OpenDSS 对照结论与容差原样保留，未为 LDC 对齐调容差、未改 MoonBit 剖面既有输入；四后端测试 192→200。
- pandapower 第二实现对照首轮：新增 `scripts/check_ieee13_pandapower.py`，在 pandapower `runpp_3ph` 内按同一 IEEE 13 星形基线重建网络（拓扑、逐相 wye 负荷、线路 Ω/mi→Ω/km 与 ft→km 换算逐项对齐 `cases.mbt` 下游输入），源角 30° 回移后逐相比模长 / 相角，容差沿用 3.0e-4 p.u. / 0.02°。本机首轮 **FAIL**：32 个带电相最差模长 7.828e-2 p.u.、最差相角 3.841°，29/32 相超差，电压系统性偏低；该结果未采纳为第二实现证据，脚本退出码 1、未纳入 CI。已定位边界：pandapower 标量序分量线路模型无处录入 3×3 相间互阻抗；无分相不对称 shunt（cap2 611.3 单相 100 kvar 省略）；无开相开关；序分量求解与相域前推回代路径不同。本轮不调容差、不改 MoonBit 剖面输入、不改既有 OpenDSS 星形 / 三角 / 调压器对照结论与容差，也未把超差记为通过；差异明细见 `docs/VERIFICATION.md` §3.2、§6.2。四后端测试维持 192/192。
- IEEE 13 固定档位调压器（不含 LDC 控制律）：新增 `case_ieee13_reg_profile(tap)` 与 `case_ieee13_delta_reg_profile(tap)`，源母线 650 经一条三相同变比 TxSpec 支路到 RG60；三台单相调节器 reg1/2/3（650.x→rg60.x，2.4 kV、1666 kVA、XHL=0.01、%LoadLoss=0.01）在固定档位下合并建模，漏阻抗按铭牌百分比/100 折算到自身基准，tap 作为剖面参数。新增 `dist/regulator_test.mbt` 四条单测：两工况辐射收敛、支路端点/变比/对角阻抗、档位抬高下游电压上升方向、tap=1.0 近似旁路。OpenDSS 侧新增固定 tap 变体 `cases/ieee13/IEEE13-series-reg.dss`、`IEEE13-delta-reg.dss`（两侧不挂 RegControl），对照脚本 `scripts/check_ieee13_reg_opendss.py` 同口径比较两组各 32 个带电相：星形+调压器最大模长 4.050e-5 p.u.、相角 7.930e-4°，三角+调压器 3.046e-5 p.u.、6.320e-4°（容差 3.0e-4 p.u. / 0.02°）。既有星形 / 三角无调压器两组对照结论与容差原样保留。分相独立停位与 LDC 补偿量测（PT/CT 比、R/X 补偿）仍未做，属控制律层缺口；四后端测试 188→192。
- xfm1 跨基准变压器：先落地铭牌→p.u. 折算公式层。新增 `dist/txbase.mbt`：额定线电压比 `nominal_ratio`、非额定电压增益 `off_nominal_gain`（k=(V_B1/V_B2)·(V2_nom/V1_nom)/tap）、铭牌漏阻抗 `nameplate_leakage` 与基准归算 `leakage_on_base`（Z_pu,new=Z_pu,old·(V_nom2/V_B2)²·(S_B/S_tx)）；`dist/txbase_test.mbt` 六条单测按 IEEE 13 xfm1 台账（4.16/0.48 kV、500 kVA、%R=0.55、XHL=2.0、tap=1）手算锁定，覆盖基准比折算、容量基准换算与非法输入拒绝。本轮不改全局 p.u. 基准：网络仍未声明分绕组第二电压基准，633→634 与 634 负荷仍在剖面旁路；真跨基准接入的前置条件见 `docs/ROADMAP.md` xfm1 条目。既有两条 OpenDSS 对照本机重跑不变：星形基线模长 4.028e-5 p.u.、相角 7.921e-4°，三角变体模长 3.027e-5 p.u.、相角 6.277e-4°；四后端测试 182→188。
- IEEE 13 三角接法变体剖面：在既有星形基线剖面之外新增 `case_ieee13_delta_profile()` 与 `examples/ieee13_delta_demo`；671 三相、646 b-c 两相支路、692 c-a 两相支路按官方 `conn=delta` 经 `s_delta` 支路功率接入，不用星形等效冒充。OpenDSS 侧参考 DSS `cases/ieee13/IEEE13-series-delta.dss`，对照脚本 `scripts/check_ieee13_delta_opendss.py` 同口径比较 32 个带电相；本机最大模长误差 3.027e-5 p.u.、最大相角误差 6.277e-4°（容差 3.0e-4 p.u. / 0.02°）。启用前 / 启用后逐相对照表见 `docs/VERIFICATION.md` §3.1.1；调压器控制器、633→634 跨基准变压器与线路对地电容两侧仍旁路，646 model2 / 692 model5 电压敏感特性未建模（两侧恒功率 model=1 展平）。
- 三角（delta）接法负荷进入求解器：`DistNode` 新增三角支路复功率字段 `s_delta`（`a`/`b`/`c` 分量依次为 S_ab / S_bc / S_ca），新增 `make_with_delta` / `make_with_shunt_delta` 与 `delta_branch_power`；`dist/delta.mbt` 按线电压求支路电流 `I_xy = conj(S_xy)/conj(V_xy)`，再以 `I_a = I_ab − I_ca` 等差流换算成三相线注入，回代每轮与星形负荷、并联导纳同方向汇总，断开相经 supplied 置零，支路零功率或线电压接近零时返回零避免 0/0。损耗与需求统计同步计入三角支路（`delta_served_real` 要求支路两端相均合闸）。新增 `dist/delta_test.mbt` 四条单测，解析期望由根母线平衡相量手算，覆盖三相平衡、不平衡、两相（b-c / c-a）与零负荷零线电压边界；四后端 178→182。星形基线剖面保留等总功率星形等效作为对照基准；三角变体剖面的启用与 OpenDSS 对照见上条。调压器控制器与 xfm1 跨基准变比仍为模型层未支持。
- 并联电容（节点对地导纳）进入求解器：`DistNode` 新增三相对地并联导纳字段 `y_shunt`（`make_with_shunt` / `shunt_admittance`），前推回代每轮迭代加入并联电流 `I_shunt = Y_shunt·V`，断开相经 supplied 开关置零；新增 `dist/shunt_test.mbt` 四条单测：仅电容无负荷时感性线路末端电压抬升方向与量级、电容在/不在两工况差值对齐闭式解 `|V2| = 1/sqrt((1−XB)²+(BR)²)`、0 kvar 与负电纳（等效并联电感）有限不崩、单相 c 相电容不影响 a/b。IEEE 13 剖面接入 cap1（675 三相 600 kvar，j0.120）与 cap2（611.3 c 相 100 kvar，j0.060），5 MVA 三相基准、每相 1666.7 kVA；剖面 DSS 同步补两条 Capacitor 命令，两侧同口径对照。重跑四条 OpenDSS 对照：IEEE 4 1.077e-4、tap 9.624e-5 不变；IEEE 13 模长最大误差 4.028e-5 p.u.（32 相，容差 3.0e-4），相角 7.921e-4°（32 相，容差 0.02°）。模长误差由上轮 2.175e-5 变为 4.028e-5 是两侧同口径补入电容后的真实物理变化（611.3 由 0.87271 升至 0.90554 p.u.），不是单侧算例被改动。调压器控制器、xfm1 跨基准变比仍为模型层未支持；三角负荷剖面启用与对照见 0.6.20 首条；线路对地电容与 `y_shunt` 的 JSON/CSV 往返导出未执行。四后端测试 178/178。
- IEEE 13 官方完整参考算例与缺口台账：新增 `cases/ieee13/IEEE13-official.dss`，按 EPRI OpenDSS `IEEE13Nodeckt.dss` 命令文本重建，含三台单相调压器 + RegControl（VReg=122、Band=2、PTRatio=20、CTPrim=700、R=3、X=9）、cap1/cap2 并联电容、671/646/692 三角负荷与 633→634 多基准变压器；`scripts/dump_ieee13_official.py` 编译求解（controlmode=on，4 迭代收敛）后导出逐相模长 / 相角快照 `IEEE13-official.snapshot.txt`。四类元件相对当前内核的缺口落到具体层级（控制律 / 数据结构+回代 / 电流方程 / p.u. 基准），逐项记录在 `docs/VERIFICATION.md` §6.1；本轮均标未执行，未用星形等效或固定变比冒充，也未凭印象估参数。既有简化剖面的四条 OpenDSS 对照脚本本轮同机重跑，数值不变（IEEE 4 1.077e-4、tap 9.624e-5、IEEE 13 模长 2.175e-5、相角 1.077e-3°）。
- 墙钟 / 内存双口径可复现对比表：`docs/VERIFICATION.md` §4.4 把墙钟与内存放进同一张表，写清采样方式（单调时钟 20 轮中位/极值/均值；`WorkingSet64` 紧循环采样）、统计量与指标定义；单次峰值 RSS（repeats=1）本轮进程短于采样窗口、samples=0 记未测，稳态驻留 RSS（repeats=5000）单列口径不混列。OpenDSS / pandapower 一侧无同拓扑同命令 harness，标口径不可比，不硬凑耗时或内存数字。本轮墙钟与稳态驻留 RSS 实测回填 §4.1 / §4.2.2。
- pandapower 环境记录：本机 Python 3.13.16 可装可导入 pandapower 3.5.6（连带 pandas 2.3.3、scipy 1.18.1，numpy 降至 2.4.6）；首轮对照脚本已落地但超差、未采纳为证据，不用 OpenDSS 结论代偿，记录于 `docs/VERIFICATION.md` §6.2。
- 小规模墙钟基准：新增 `examples/bench_wallclock`，在 4 / 13 / 100 / 1000 节点链式馈线上各重复 20 次经校验求解，用单调时钟输出中位数、最小 / 最大值与均值（µs）；环境（CPU、OS、moon 版本）、批次口径与本机实测表记录于 `docs/VERIFICATION.md` §4.1。基准只描述本实现同口径规模趋势，不做跨语言或跨求解器耗时定论；OpenDSS / pandapower 耗时对照本机未执行。
- 网络模型 JSON 读写与严格校验：新增 `dist_net_to_json` / `dist_net_from_json`（确定性序列化与读入校验）、`power_flow_result_to_json`（逐相电压电流模角、迭代数、最大偏差与功率平衡残差）和经拓扑校验的求解入口 `solve_validated`。读入失败一律返回 `Err` 不 abort，覆盖未知节点引用、重复编号、负电阻/全零自阻抗、非法相编号、缺字段、NaN/Inf 非有限值与非 `pu` 单位；补充 import→solve→export→re-import 往返一致性用例与九类非法输入失败路径用例。
- CSV 网络输入：新增 `dist_net_from_csv`，分节式 CSV（`[meta]` / `[nodes]` / `[edges]`）解析后拼成与 JSON 相同的文档形状，复用 `net_from_json_doc` 同一套语义校验与失败路径；含合法馈线与变压器支路解析、CSV→求解→结果 JSON、CSV 导出 JSON 后再次读入的拓扑与电压往返一致用例，以及未知节点、重复编号、负电阻、全零自阻抗、缺分节、列数不符、非数值、非有限值、非法布尔、表头不符等失败路径用例。网络输入 CSV 单元格不支持引号内嵌逗号；结果 CSV 见下条。
- 内存 RSS 采样基准与 5000 节点单次记录：新增 `examples/bench_memory`，按节点数构建同一链式馈线、求解后退出。内存为宿主侧脚本 `scripts/bench_memory_rss.ps1` 紧循环采样进程 `WorkingSet64` 峰值（含运行时与 GC 驻留页，native AOT 无 JIT）；分配器累计分配峰值无进程内接口，记为未测，不用估算填充。`repeats=1` 为单次求解峰值 RSS；4 节点单次进程短于采样窗口，单次峰值记未测，`repeats>1` 进程内重复求解模式补一档稳态驻留 RSS（口径不同，见 §4.2.1）：4 节点重复 5000 次，4 次采样 8.074–8.098 MiB，中位 8.082 MiB。5000 节点为单次、未做统计：迭代 5、max|dV| 8.132e-12 p.u.、单次 68 ms、峰值 RSS 约 11.79 MiB；方法口径与实测表见 `docs/VERIFICATION.md` §4.2、§4.2.1、§4.3。
- N-1 失败分级公开可达：新增 `ContingencyStatus::from_sweep_error`（公开 `SweepErr` → 场景分级映射）与 `contingency_failed`（失败场景行公开工厂）；补充 `Rejected` / `NonConverged` 端到端用例，断言状态分桶、失败档严重度排序位置、CSV/JSON 字段与重复导出一致性。内置扫描在合法径向基准上不逐场景产出这两类失败行，原因与适用边界见 README。
- 修复：JSON 往返用例在 Linux native 上把两份导出文档按序列化文本做字节相等比较；极坐标（mag, angle）重构相量后，根节点 b/c 相电压模长在 1 ULP 末位随 libm 舍入方向不同（0.9999999999999999 与 0.9999999999999998），Windows 与 Linux 文本末位不一致，拓扑与求解值不受影响。断言改为文档级语义比较：结构、键集合、字符串、布尔全等，数值在 1e-12 p.u. 容差内一致，不再要求字节级一致。
- 结果 CSV 导出与回读：新增 `power_flow_result_to_csv` / `power_flow_result_from_csv` 与 `ResultCsv`，分节式（`[meta]` / `[metrics]` / `[nodes]` / `[branches]`）字段与结果 JSON 一一对应；导出后回读与 JSON 在 1e-12 p.u.（相角 1e-12 rad）容差内往返一致。CSV 单元格明确拒绝双引号（不做 RFC 4180 `""` 转义还原），需携带逗号的自由文本走结果 JSON。同步写明口径：功率、电压为标幺值（p.u.），不输出 MW/Mvar；结果 JSON/CSV 相角为弧度，仅变压器 `shift_deg` 输入为角度（度）。
- OpenDSS 对照本机落地：2026-12-08 在 Windows 本机 Python 3.13.16 安装 `opendssdirect.py==0.9.4`（连带 `dss-python` 0.15.7、`dss-python-backend` 0.14.5、`numpy` 2.4.6；pandapower 接入后 numpy 由 2.5.5 降级，见上条），跑通既有三条模长对照：IEEE 4 平衡馈线 12 相最大误差 1.077e-4 p.u.（容差 1.5e-4）、IEEE 4 tap 1.05 12 相 9.624e-5 p.u.（容差 2.0e-4）、IEEE 13 剖面 32 相 2.175e-5 p.u.（容差 3.0e-4）；环境与明细见 `docs/VERIFICATION.md` §3.1，CI examples job 同口径复跑。
- IEEE 13 相角对照：新增 `scripts/check_ieee13_angles_opendss.py`，在同一剖面上比 32 个带电相相角；OpenDSS 源角 30° 先回移到 MoonBit 根相量参考系，容差 0.02°（≈3.5e-4 rad，由模长容差 3.0e-4 p.u. / 标称 |V|≈0.87 p.u. 推导），本机最大相角误差 1.077e-3°，覆盖 611、652 单相节点与 645 两相节点；CI 同步接入该步骤。

## [0.2.6] - 2026-12-07

- 单相 N-1 扫描新增稳定顺序的关键场景筛选，仅保留不收敛或存在电压越限的故障，便于演示和人工复核。
- 单相 N-1 扫描新增汇总指标，区分不收敛场景、发生越限的场景数和越限总数，便于季度赛演示与批量报告。
- 新增 `scan_single_phase_outages`：逐支路、逐相构造独立开相场景，记录电压极值与越限、网损、迭代次数和错误信息；新增稳定 CSV 导出与 3 条回归测试。
- N-1 场景分级：新增 `ContingencyStatus`（`Rejected` / `NonConverged` / `Nominal` / `VoltageViolation` / `DeEnergized`），把「求解失败（配置/拓扑拒绝、未收敛或非有限值）」与「求解成功但越限或失电」分开；`ContingencySummary` 按状态分桶，并汇总受影响节点、失电相、整节点断电与失供有功。
- 每条场景补充受影响节点数、失电相数、整节点断电数、失供有功（标幺）和严重度评分；`rank_phase_contingencies` 按严重度降序、同分按支路号与相号升序排序，比较器为全序，结果与后端和重复运行无关；新增 `phase_contingencies_to_json` 确定性导出，CSV 同步补充上述列。
- 扫描前先求解基准工况，以其逐相供电状态作为影响范围比较基准；基准不收敛时整个扫描返回错误，不再逐场景生成不可比结果。
- 基准工况边界测试补强：单节点零支路、空负荷馈线、高/近零阻抗、多跳上游断相传播、基准预置多处开相、变压器与 OLTC 缺相馈线下游 N-1；新增 7 条回归测试。
- 权威算例数值自检：IEEE 4（两种变比）、IEEE 13 剖面与原创平衡/耦合算例纳入收敛、有限值、有功平衡残差与电压区间断言；新增 `docs/VERIFICATION.md`，记录数据来源、许可证、单位换算、容差依据、本机实测指标、规模行为与未执行项清单。
- 本机未安装 OpenDSSDirect / pandapower / numpy，外部对照在 CI 环境执行；报告明确标注本机未执行项，不填外部参考数值。
- 四后端测试计数按本机实测同步为 161/161（2026-12-07）。

## [0.2.5] - 2026-12-05

- 新增 `run_load_profile` 批量负荷工况求解，逐步记录电压极值、有功损耗、根节点注入、越限数与迭代次数；失败信息保留工况步号，并可导出稳定表头的 CSV。
- 新增 `run_node_load_profile` 带时间标签的节点级负荷快照；每个快照可独立调整不同母线，未指定母线保持基准负荷，未知或重复节点及非法倍率均给出快照序号。
- 新增 `summarize_profile` / `summarize_timed_profile` 运行风险摘要，统计越限采样点、累计节点/相越限、最长连续越限、最低电压工况和峰值损耗工况，并支持单行 CSV 导出。
- `examples/profile_demo` 同时展示统一倍率、节点级时间快照、逐步明细 CSV 与风险摘要 CSV。
- 四后端严格检查通过，Native、JavaScript、Wasm、Wasm-GC 均为 138/138。
- 新增 IEEE 4-bus Y-Y 标准馈线与 OpenDSSDirect 自动对照：同一线路几何、变压器和负荷下比较 12 个母线相电压，并在 CI 中执行。
- `examples/reject_demo` 增加上下界倒置的电压限值演示，让参数校验可由验收命令直接复现。
- 新增 `voltage_violations_checked`，在生成越限清单前拒绝非有限、负数及上下界倒置的电压限值，避免错误阈值生成看似有效的报告。
- 变压器相移复用公共 `symmetrical_components` 分解，不再维护第二份 Fortescue 公式，避免相移、VUF 与公开序分量接口在后续修改中产生口径漂移。
- 前推回代与中性点电压计算共用拓扑校验，拒绝错序、重复节点及不一致的父子索引。
- 变压器组别相移按 360° 周期归约后再换算弧度，整圈旋转直接返回原相量。

## [0.2.4] - 2026-11-22

### Added

- `TxSpec` 增加组别相移 `shift_deg`（度，默认 0）：`with_phase_shift(deg)` 设置、`phase_shift_deg()` 读取，非有限角度直接忽略。相移按对称分量逐序旋转，正序 +θ、负序 −θ、零序不动，落在新文件 `dist/txshift.mbt`（`sym_parts` / `sequence_rotate` / `tx_secondary_voltage` / `tx_primary_current`）。前推 `V_sec = k·T(θ)·V_pri − Z_t·I_sec`、回代 `I_pri = k·T(−θ)·I_sec`，`root_injection_power` 同步换成同一个折算函数，逐序复功率守恒。零序通路未建模，含零序的不平衡工况下零序不随组别旋转是近似，README 已写明。回归六条：平衡集 +30° 各相模长不变、相角整体前移；+θ 再 −θ 复原（平衡与不平衡集都测）；零相移与旧解逐位一致；±30° 两台同参数变压器副边相角差 60°、模长相同；带相移时根注入 = 负荷 + 损耗；OLTC 的 `with_ratio` 保留相移、非有限角度不写入。
- `dist::case_tx_open_phase()`：变压器支路 b 相断开的两节点算例（变压器按串联支路建模，不区分高压 / 低压侧），补上此前只覆盖线路侧单相断开的缺口。断点落在变压器支路上，副边该相电压与支路电流为零，a/c 两相经变比与漏阻抗继续供负荷，根注入按导通两相与损耗平衡。回归一条：检查副边 b 相电压与支路 b 相电流为零、a/c 两相仍供电，并按导通两相校验根注入；算例同时纳入「全部内置算例可解且收敛」的自洽性检查。

### Changed

- README 中英文与 DELIVERY 的测试计数同步为本轮实测：四后端各 125。

## [0.2.3] - 2026-11-19

### Added

- `dist::OltcRun::tap_hunting()`：末三次求解档位回到起点（A → B → A）即判为相邻档往返，用来识别窄死区引起的反复调档。`examples/oltc_zip_demo` 增加目标 0.997 ± 0.001 pu、最多调档两次的展示，把往返路径打出来。
- `scan_taps_zip_worst_phase` 与 `run_oltc_zip_worst_phase` 增加可选参数 `supplied_only~`：最差相判据只统计带电相，远端母线缺一相时不再一律拒绝，按剩余带电相继续调压。回归用 `case_tx_oltc_open` 与测点 4 验证两件事：不开该参数报错，开参数后进带、档位为 1、末次读数与判据同源。

### Changed

- 远端调压的三相电压改用独立节点参考值校核（+1 档端点 1.006278310612 pu、缺相为 0、C 相 1.007530631601 pu），不再只与 `moves()` 自比。
- README 中英文与 DELIVERY 的测试计数同步为本轮实测：四后端各 118。

## [0.2.2] - 2026-11-19

### Added

- `dist::Oltc::with_sensing_bus(node_id)` 与 `Oltc::sensing_bus()`：分接头的电压反馈点可以设在变压器副边或更下游的母线，`node_id()` 仍是副边母线。扫描与闭环调压都按这个测点判据，测点越界或不在实际网络里会被拒绝。
- `dist::SweepOk::supplied_phases(node_index)`：按根出发逐相追踪的开关连通状态，下标与 `voltages()` 一致，越界返回 `None`。连通性由支路开关决定，空载相电流为零也算连通，缺相判断不再靠「电压是不是 0」。
- `dist::OltcRun::solved_network()`：返回调档结束后真正解过的那张网络，`oltc()` 报的档位与这份读数同档。
- `dist` 功率平衡校核：`total_loss_power`（各支路复功率之和）、`root_injection_power`（根母线注入）、`served_load_demand_active`（实际供电的非根负荷有功）与 `load_demand_power_zip`。`examples/oltc_zip_demo` 的收尾改成用最终档网络核对「根注入 = 非根需求 + 损耗」。

### Fixed

- 分接头变比不校验：0 或负数变比直接进方程，极限档位还会让档位索引溢出；现在校验变比，档位钳在 `min_tap..max_tap`。
- 调压扫描与闭环运行接受尺寸不匹配的拓扑：节点/支路数与网络对不上时照样往下算，读出越界；现在先比尺寸再解。
- 负数调档次数上限被当成「无限调」：`max_moves < 0` 现在直接拒绝。
- 单相潮流接受错配的导纳矩阵与非有限参考电压：矩阵维度不对、`V_ref` 为 NaN 时仍会解出数；现在两处都拒绝。
- 单相非有限电压被误判为收敛：判据只看残差，`NaN`/`Inf` 比较恒假，扫描报「已收敛」；现在收敛后逐点判有限。
- 极大、极小复数的模长在中间平方时溢出或下溢，`Cx::abs` 报 0 或 Inf；改用带缩放的模长算法，保留可表示的幅值。
- `dist::run_oltc_with` 调档次数用尽时返回的档位与电压不同档：旧实现最后一步 `raise_tap` / `lower_tap` 做完就退出循环，`oltc()` 报的是还没解过潮流的新档，`result()` 与 `moves` 末项却还是旧档读数。改为「解当前档 → 记录读数 → 判断状态 → 再决定是否调档」，`max_moves` 明确为允许的调档次数，`moves` 最多 `max_moves + 1` 条；`max_moves = 0` 也会解一次。
- 调压的「求解次数」与「实际分接头动作次数」混在一起报：`max_moves = 0` 时明明没动档，读数却说调过；现在分开统计。
- 上游缺相不向下游传播：断相支路下游各相仍按三相求解，功率平衡对不上；现在缺相沿馈线逐段传导，下游该相电流置零。
- 缺相算例的功率平衡用三相需求校核：断相后仍拿三相负荷总额比对，恒等式必然不平；现在按实际供电负荷统计。
- 规模对照的馈线总阻抗随支路数变化：4 节点和 5000 节点的算例其实不是同一张网的放大，读数无法横向比；改为按实际支路数固定总阻抗再分配。
- 主馈线示例在拓扑构建或潮流求解失败时直接 panic，看不出是哪一步拒绝的；现在返回错误信息。

### Performance

- 辐射馈线拓扑构建按母线编号建索引，不再逐支路线性找节点，5000 节点算例的建网时间明显下降。

### CI

- wasm 后端进 CI 矩阵，中英文说明同步。
- ZIP 调压示例进 CI，并先跑 `scripts/check_combo_reference.py` 用 Python 独立重算组合馈线逐档电压做对照。

## [0.2.1] - 2026-11-17

### Added

- `dist::VoltageCriterion` 与最差相调档：判据可选 `PhaseA`（只看受控母线 a 相，旧行为）或 `WorstPhase`（取三相模长最小的一相）。新增 `run_oltc_zip_worst_phase`、`scan_taps_zip_worst_phase`，`run_oltc_with` 多一个判据参数，旧入口 `run_oltc` / `run_oltc_zip` / `scan_taps_zip` 行为不变。原实现只读 a 相，不平衡负荷下 a 相进带就停，b/c 相可能停在带外，且 a 相为 0 时直接报错、其余相无从上场。回归里不平衡算例（a 相 0.06+j0.02、b 相 0.52+j0.17、c 相 0.22+j0.07，目标 0.99 ± 0.01、每档 2%）：a 相判据停 0 档，最低相 0.975 仍在带外；最差相判据升到 1 档，最低相 0.996 进带。平衡算例下两种判据读数一致（浮点末位有差），某相断开时最差相判据照样报 `Control`。计数 100 → 103（四后端一致）。
- `examples/web_demo` 与 `docs/demo`：`build_topology` + `sweep` 的结果打印成 `META` / `DATA`
  JSON 行，页面画柱状图与折线图。四个面板是四节点算例逐相电压幅值与 VUF（母线 3 的 VUF 0.1187%）、
  缺相支路三相电压（下游 b 相 0 pu、VUF 50%），以及两个带滑块的面板。
  带滑块的面板走**预计算网格**：构建时逐档求解，页面只切档。负荷倍率 5 档
  （0.5 / 1.0 / 1.5 / 2.0 / 2.5），每档用 `DistNode::make` + `Phasor::scale` 换注入功率后
  `DistNet::make` 重建再求解，2.5 倍时 3 号母线 a 相 0.9909 pu、VUF 0.2997%、迭代 5 次；
  分接头 9 档（−4..+4，步进 1.25%），`|V2_a|` 0.9466 → 1.0469 pu。选预计算是因为 js 产物
  无导出、wasm-gc 只导出 `_start`，页面拿不到可调用的句柄。
  配 `scripts/build-demo.ps1` 构建 js 产物并复制到 `docs/demo/`。

- `examples/dist_demo` 末尾补分接头扫描：`1 -变压器-> 2` 两节点网，档位 −4 到 +4、步进
  1.25%，只改变比，逐档打印受控母线电压。本机 native 实测 `|V2_a|` 从 `tap -4` 的
  `0.94661 pu` 单调升到 `tap 0` 的 `0.99678`、`tap 4` 的 `1.04694 pu`，每档约 1.25% 变比对应
  约 1.27% 电压。OLTC 段答的是「怎么调到目标」，这段答的是「档位与电压的对应关系」。
- `examples/reject_demo`：把每条拒绝路径打印出来——重复母线编号、未知端点、环网、不连通、
  根不存在、`tol=0`/`+inf`、迭代上限为 0、拓扑来自另一张网、ZIP 系数和不为 1。
  校验逻辑一直存在，但只在测试与源码里能看见；这个示例让「拒绝」也变成可演示的证据。
- `DELIVERY.md`：记录该版本的功能、验证方式与模型边界。
- `dist` 变压器支路：`TxSpec` 非额定变比 + 归算副边漏阻抗；k=1 退化成普通线路；原边电流按 k 折算，复功率守恒，损耗按副边漏阻抗算。
- `dist` OLTC 分接头调压：整数档位与上下限、每档步进、目标电压 + 死区；`run_oltc` 闭环调档入带，控制输入错误返回结构化 `OltcErr::Control`。
- `dist` ZIP 负荷下的 OLTC 闭环与逐档扫描：`run_oltc_zip` 与 `run_oltc` 共用一套控制律，每拍按 α + β·V + γ·V² 缩放负荷再解潮流，于是「调档改电压、电压又改负荷取用」这层耦合进了闭环；`scan_taps_zip` 从 `tap_min` 扫到 `tap_max`，返回每一档的受控相电压。受控支路校验抽成私有 `controlled_indices`，驱动与扫描共用；`Oltc` 补 `step` / `tap_min` / `tap_max` / `target` / `band` 只读访问器。恒功率 ZIP 与旧驱动逐位一致，混合负荷照样进带；同一档位下恒阻抗负荷在额定电压下方少取、上方多取，修正方向随电压翻转。新增 `examples/oltc_zip_demo`（同一馈线上三种静特性对照），本机 native 与 js 输出一致，四后端 95 → 100。
- `dist` 逐相投切 / 缺相支路：`Switch` 标记断开相，断开相电流置零、下游该相电压为零，平衡按导通相成立。
- 新增变压器、缺相两个内置算例；新增 `tx_test` / `oltc_test` / `open_test` 对照测试。2026-11-13 四后端 `moon test` 89/89，`--deny-warn` 0 警告。

### Added

- `dist` 组合算例 `case_tx_oltc_open`：线路 → 变压器 → 缺相线路，节点 3 作 OLTC 受控母线。
  变压器、调档、缺相原先各自只在两节点小网里验证过，这张网把它们放在同一条馈线上，
  并用 `dist/combo_test.mbt` 锁两条性质 - 调档能进带，且缺相零电流是开关状态决定的
  （合上后 b 相电流重新出现）。`dist_demo` 后半段打印这条算例的调档轨迹与断开相读数。
- 测试数 92 → 94。
- `examples/dist_demo` 末尾补负荷静特性对比：重载三节点链上同一组负荷换四种 ZIP 构成
  （恒功率 / 恒电流 / 恒阻抗 / 5:3:2 混合），打印末端 `|V3_a|` 与实际取用有功。
  实测 0.96877 / 0.96965 / 0.97046 / 0.96939 p.u.，有功 1.8 / 1.7544 / 1.7123 / 1.7681 p.u.。
  ZIP 一直在库里（`model/zip.mbt` + `dist/zip.mbt`），但示例之前只用恒功率算例，
  审阅时看不出负荷模型确实参与求解；这条把差别摆到输出里。

### Changed

- `run_oltc` 在受控母线 a 相电压为 0 时直接返回 `OltcErr::Control`，不再继续调档。a 相被
  变压器支路断开（缺相）时这一相没有可读电压，旧实现会把它当成欠压、一路升档到上限，
  产出一条看起来正常的调档轨迹。**这是行为变更**：同一张网里受控 a 相断开，以前返回
  `Ok` 且 `tap` 顶到上限，现在返回 `Err`。补一条回归锁住「报错而不是跑满调档次数」。

### Fixed

- 变压器不在根边上时，回代累加漏了原边折算：变压器支路存的是副边侧电流 `I_sec`，
  父节点在原边，累加子支路电流时要按 `I_pri = k·I_sec` 折回。漏掉这一步时上游线路
  电流少一个 `k` 倍，电压迭代照样收敛、损耗照样非负，但根注入与「负荷 + 损耗」对不上
  （`k = 1.05` 时差几个百分点），功率平衡自检才会暴露。已补折算，并加一条
  「线路 → 变压器 → 负荷」的守恒回归（原有变压器用例都挂在根边上，覆盖不到这条路径）。
- 文档的基准容量与源码自相矛盾：README 写 `S_B = 100 MVA`，三相内置算例的注释写 100 kVA。库里没有 Ω→p.u. 折算函数，用户只能照文档算，两种读法的 `Z_B` 差 1000 倍——按 MVA 折算会把真实阻抗算小 1000 倍，压降、损耗、VUF 一起变成 0，而收敛、功率平衡、越限检查全部通过。现在 README（中英）写清两侧各自的基准、两者不共用，并给出折算公式。
- `sweep` 的拓扑守卫只查 `parent_edge >= m`，挡不住「同规模但根下标不同的另一张网的 Topology」：本网根节点拿到的 `parent_edge` 是 -1，回代里 `i_branch[-1]` 直接 panic——而这正是文件头注释承诺「库不该用 panic 报错」要防的那类错。现在逐节点校验「-1 只允许出现在本网根上」。
- 顺着上一条：同规模、同根、但父子关系不同的拓扑仍能通过（根下标一样，只查范围查不出来），回代会沿错误的边累加电流，电压与损耗都错而功率平衡自检照样成立（两边用的是同一份错）。现在逐节点校验父边确实连接 `parent[u]` 与 `u` 的母线编号。
- `tol` 没有校验：`tol = 0` 时判据 `max_dv < 0` 永远不成立（报 `NotConverged`，而实际偏差已经是 0）；`tol = +inf` 时第一轮就判收敛，返回一个明显没收敛的解。`dist/sweep` 与 `solver/gauss_seidel` 现在都拒非正、非有限的 tol（`InvalidConfig`）。
- `Zip::new` 放行 NaN：NaN 与任何数比较恒假，`alpha < 0.0` 与 `(sum-1).abs() > 1e-9` 两条检查都失效，于是构造出一个 `alpha = NaN` 的「合法」Zip，一路带到求解器才炸。现在先挡非有限值。
- 逐相损耗的语义补文档：`(Z·I)_p·conj(I_p)` 的三项之和才是该支路有功损耗（恒非负），**单项可以是负数**——相间互阻抗把耦合功率记到了某一相上，总功率对、分相不对。分相线损考核不能直接拿这三个数。
- `load_demand_active` 补文档：根母线（Slack）上填的负荷不计入，它的电流不经过馈线、求解器也不注入，所以「根注入 = 非根需求 + 损耗」仍然成立，自检看不出异常。
- `SweepErr::describe` / `SolveErr::describe` 的 `InvalidConfig` 仍只写「max_iter must be > 0」：本轮把 tol 也归进同一变体后，`tol=0` 的报错会指向错误的参数。现在两个参数都写进去。
- `solver/flow` 按端点编号查内部下标，查不到时原先回退下标 0，会静默接到首条母线；与 `ybus.bus_index` 的 abort 口径不一致。合法网络端点由 `validate` 规则 3 保证存在，查不到说明 model 层有 bug，现在直接 abort，不再静默错接。

## [0.2.0] - 2026-11-11

### Added

- `dist/zip_test.mbt` 补失败分支：ZIP 路径遇 NaN 负荷同样返回 `NonFinite`、迭代上限过小返回 `NotConverged(1)`、`max_iter=0` 返回 `InvalidConfig`；另断言 α=1 时 `load_demand_active_zip` 与 `load_demand_active` 相等。

### Changed

- 测试数 70 → 73。

### Added

- `model/zip.mbt`：ZIP 负荷系数与缩放规则提到共享的 model 包，三相与单相求解器共用。
- `solver/gauss_seidel_zip`：单相侧也支持负荷静特性（按节点电压缩放净注入）。α=1 时与 `gauss_seidel` 同解，交通测试逐位比对；恒阻抗负荷在电压低于 1 p.u. 时取用更少，求解出的母线电压高于恒功率情形。

### Changed

- **API 变更**：`Zip` 类型从 `@dist.Zip` 移到 `@model.Zip`（`dist/zip.mbt` 里的三相缩放函数改为接受 `@model.Zip`）。0.1.x 允许破坏性变更，下一次发布需在版本说明里点出。
- 测试数 68 → 70。

### Added

- `dist/neutral_voltages_per_edge`：逐支路给定中性导体阻抗。真机上各段导线截面不同，统一阻抗只是特例（`neutral_voltages` 现在就是「全相同」的包装）。阻抗数组长度与支路数不符时返回空数组——同样是「数据无效」而不是「不漂」。
- 3 条测试：逐支路全相同与统一版本逐位一致、两段阻抗下末端位移等于逐段压降之和（定义式）、长度不匹配返回空。

### Changed

- 测试数 65 → 68。

### Added

- `dist/cases_invariant_test.mbt`：内置算例的自洽性断言。四个算例必须都能过拓扑校验并收敛、根电压保持给定值、收敛后电压有限；`case_four_node` 必须真的三相不平衡、`case_balanced` 必须三相负荷模长一致。算例本身也是代码——它们悄悄变对称之后，不平衡度/损耗/中性点位移的测试就都在验证一个不存在的场景。

### Changed

- 测试数 62 → 65。

## [0.1.12] - 2026-11-11

### Added

- `dist/zip.mbt`：负荷静特性 ZIP。`S(V) = S0·(α + β·|V| + γ·|V|²)`，逐相按各自电压模长缩放；`Zip::new` 校验非负且和为 1；`sweep_zip` 与 `sweep` 并存（α=1 时同解）；`load_demand_active_zip` 统计按最终电压缩放后的实际取用，功率平衡恒等式照旧成立。
- 5 条测试：α=1 与旧 sweep 同解、γ=1 功率平衡、混合系数平衡、非法系数拒绝、缩放系数在 |V|=1 处为 1。

### Changed

- 测试数 57 → 62。
- `sweep` 内部改为带可选 ZIP 参数的主体函数，对外签名不变。

### Added

- `scripts/check-release.ps1` + CI 的 `release-meta` job：校验 `moon.mod` 的 version、CHANGELOG 最新版本段标题、README 里所有 `<模块>@x.y.z` 与 `Latest x.y.z` 三处一致，并拒绝重复的版本段。发布时漏改任何一处都不会报错，只会让文档慢慢变成谎话；现在它们对不上就红。

## [0.1.11] - 2026-11-11

### Changed

- `run_oltc` 在受控母线 a 相电压为 0 时直接返回 `OltcErr::Control`，不再继续调档。a 相被
  变压器支路断开（缺相）时这一相没有可读电压，旧实现会把它当成欠压、一路升档到上限，
  产出一条看起来正常的调档轨迹。**这是行为变更**：同一张网里受控 a 相断开，以前返回
  `Ok` 且 `tap` 顶到上限，现在返回 `Err`。补一条回归锁住「报错而不是跑满调档次数」。

### Fixed

- `dist/neutral_voltages` 对错配输入（拓扑或支路电流不是这张网的）返回空数组，而不是按错误下标取数；「没有漂移」和「数据无效」不再混成一个零数组。
- `dist/neutral_voltages` 遍历时跳过父边下标非法的节点：拓扑被外部构造得不完整时宁可少算一个节点，也不越界 panic。

### Changed

- 新测试里的同包名改为显式限定（`@dist.`），此前会让 CI 的 `check --deny-warn` 变红。
- 测试数 56 → 57。

## [0.1.10] - 2026-11-11

### Added

- `dist/neutral.mbt`：中性点位移（四线制一阶近似）。中性导体与相导体同拓扑，支路中性电流取三相电流之和的相反数，逐支路中性阻抗由调用方给定；`neutral_voltages` 给逐节点中性点电压，`phase_to_neutral` 给负荷端「相对中性点」的相电压。补 4 条测试（平衡不漂、单相负荷的位移方向与解析式、定义式逐相比对、零中性阻抗不漂）。

### Changed

- 测试数 52 → 56。
- `examples/dist_demo` 打印中性点位移与相对中性点的三相电压幅值。

## [0.1.9] - 2026-11-10

### Changed

- `run_oltc` 在受控母线 a 相电压为 0 时直接返回 `OltcErr::Control`，不再继续调档。a 相被
  变压器支路断开（缺相）时这一相没有可读电压，旧实现会把它当成欠压、一路升档到上限，
  产出一条看起来正常的调档轨迹。**这是行为变更**：同一张网里受控 a 相断开，以前返回
  `Ok` 且 `tap` 顶到上限，现在返回 `Err`。补一条回归锁住「报错而不是跑满调档次数」。

### Fixed

- `ybus/bus_index` 查不到端点时不再静默返回 0：`Network` 只能由 `model.validate` 构造，端点必然存在；查不到说明 model 层有 bug，此时立刻失败比把非法支路静默接到母线 0 上好。
- `sweep` / `gauss_seidel` 的 `max_iter <= 0` 现在返回新增的 `InvalidConfig`，此前返回 `NotConverged(0, 1.0)`，那个 1.0 是初始化占位值、不是真实偏差。
- `gauss_seidel` 缺 Slack 时返回 `NoSlack`（此前借用 `NotConverged(0, 1.0)`）。
- `voltage_violations` 对非有限电压单独报 `ViolationKind::NonFinite`：NaN 与上下限比较恒为 false，旧实现会把它当成合格电压。
- `voltage_extremes` 改为返回 `(Double, Double)?`：空数组或存在非有限值时返回 `None`，不再返回 `(1e9, -1e9)` 这种会被下游当真值使用的哨兵。

### Changed

- 测试数 50 → 52。

## [0.1.8] - 2026-11-10

### Changed

- `run_oltc` 在受控母线 a 相电压为 0 时直接返回 `OltcErr::Control`，不再继续调档。a 相被
  变压器支路断开（缺相）时这一相没有可读电压，旧实现会把它当成欠压、一路升档到上限，
  产出一条看起来正常的调档轨迹。**这是行为变更**：同一张网里受控 a 相断开，以前返回
  `Ok` 且 `tap` 顶到上限，现在返回 `Err`。补一条回归锁住「报错而不是跑满调档次数」。

### Fixed

- NaN 不再被当成「已收敛」：`sweep` 与 `solver.gauss_seidel` 的收敛判据都靠 `dv > max`，而 `NaN > x` 恒为 false，于是 NaN 那轮的 max 停在 0、**第一轮就判收敛并返回 Ok + NaN 电压**。现在逐轮检查偏差是否为 NaN，命中即返回新增的 `SweepErr::NonFinite(iter)` / `SolveErr::NonFinite(iter)`。补两条回归测试（NaN 负荷 / NaN 注入）。

### Changed

- 测试数 48 → 50。

## [0.1.7] - 2026-11-11

### Changed

- `run_oltc` 在受控母线 a 相电压为 0 时直接返回 `OltcErr::Control`，不再继续调档。a 相被
  变压器支路断开（缺相）时这一相没有可读电压，旧实现会把它当成欠压、一路升档到上限，
  产出一条看起来正常的调档轨迹。**这是行为变更**：同一张网里受控 a 相断开，以前返回
  `Ok` 且 `tap` 顶到上限，现在返回 `Err`。补一条回归锁住「报错而不是跑满调档次数」。

### Fixed

- `root_injection_active` 与支路存储方向无关：`i_branch` 的语义是「BFS 父→子」，早期实现只匹配 `from_id == root`，把支路写成子→父的网络会算出注入 0——电压与损耗都正常，只有功率平衡静默失效。现在按「任一端是根」匹配，并补方向无关性回归测试。
- `sweep` 对错配拓扑不再越界 panic：拓扑数组长度或 `parent_edge` 下标与网络不符时返回新增的 `SweepErr::TopologyMismatch`。库不该用 panic 报错。
- `voltage_violations` 在电压数组与母线表长度不一致时只比对能对上的部分，不越界。

### Changed

- 测试数 44 → 48。
## [0.1.6] - 2026-11-10

### Added

- `dist/limits.mbt`：电压越限检查。`voltage_violations(r, net, vmin, vmax)` 返回逐（母线, 相）的越限记录（含方向与实测值），限值为闭区间，恰好贴限不算越限；`voltage_extremes(r)` 给全网三相电压幅值的最值。库内不写死任何规程限值。
- `SweepOk::trace()`：每轮收敛偏差轨迹（长度 = 迭代次数，末项 = `max_dv`）。不收敛时用来看是振荡还是单调逼近——只看最后一次偏差区分不出来。
- `examples/dist_demo` 打印越限条数与收敛轨迹。

### Changed

- 测试数 39 → 44。
## [0.1.5] - 2026-11-10

### Added

- `dist/loss.mbt`：支路损耗与功率平衡。`branch_losses` 给每条支路三相复功率损耗
  （`S_p = (Z3·I)_p · conj(I_p)`，含相间互阻抗耦合），`total_loss_active` 给全网有功损耗，
  `load_demand_active` 与 `root_injection_active` 供守恒律校验。
- 4 条测试用「根注入 = 负荷需求 + 损耗」做判据（平衡算例、不平衡四节点、带互阻抗两节点、
  逐支路有功非负）：漏算相间互阻抗时这条立刻失衡。

### Changed

- 测试数 35 → 39。

## [0.1.4] - 2026-11-10

### Added

- 10 节点链式网络测试：验证拓扑与迭代在较长链上正常，电压沿链单调下降。
- `dist/unbalance.mbt`：对称分量（Fortescue）与三相电压不平衡度。
  `symmetrical_components(Phasor) -> Seq` 给出零序 / 正序 / 负序，
  `voltage_unbalance_percent(Phasor)` 按 `|V2|/|V1| × 100%` 给出 VUF，
  `unbalance_profile(Array[Phasor])` 按母线顺序批量算。
  正序模长小于 1e-12 p.u. 时返回 0（此时比值没有定义，浮点残差会放大到 1e17 量级）。
- `examples/dist_demo` 每条母线打印 VUF：根母线 ≈ 1.2e-14%，母线 2/3/4 ≈ 0.076% / 0.119% / 0.075%，
  让「平衡假设会抹掉什么」在同一张输出里可对比。
- 6 条单测覆盖：平衡正序（负序为零）、纯负序（正序为零）、单相有压（VUF = 100%）、
  一相跌落（手算 VUF = 20%）、三相相等（纯零序）、profile 顺序。

### Changed

- 测试数 29 → 35。
- 测试数 28 → 29：新增 10 节点链式网络测试（见上）。
- CI 从「只跑 wasm-gc」扩成矩阵：`wasm-gc` / `js` / `native` 三个目标各自 `check --deny-warn` + `build` + `test`，另加一个 job 把 `examples/dist_demo` 与 `examples/demo` 用 native 真跑一遍。求解器不含 C FFI，三目标数值行为一致（浮点末位差异已由容差断言吸收）。
- README 订正：删掉「js 后端 CI 尚未接入」这条计划项（已接入）；本机验证口径改为「2026-11-10 复跑 native / wasm-gc 29/29，js 因本机没有可用 node 交给 CI」。

## [0.1.3] - 2026-11-10

### Added

- `dist/case_scrambled_ids`：编号乱序、根不在首位的算例，验证拓扑与求解按 BFS 走而不是依赖数组顺序；测试数 27 → 28。

### Changed

- `moon fmt` 全仓格式化；CI 增加 `moon fmt --check` 步骤。

## [0.1.2] - 2026-11-09

### Added

- `dist/closed_form_test.mbt`：两节点纯电阻负荷的二次方程闭式解基准（`V2² − V1·V2 + R·P = 0`），与迭代实现构成两条独立路径；另有零负荷电压恒等测试。

### Changed

- 测试数 25 → 27；`moon fmt` 全仓格式化；CI 增加 `moon fmt --check`。

## [0.1.1] - 2026-11-09

### Added

- `dist/` 三相不平衡配电网前推回代：三相相量、3×3 相间耦合阻抗矩阵、辐射状拓扑校验（编号唯一、根存在、边数 = 节点数 − 1、根可达）、BFS 序与父子表。
- 三个内置算例与 `examples/dist_demo`；`scripts/gen_dist_fixtures.py` 用 Python 独立实现前推回代，产出 18 个电压分量基准。

### Changed

- `moon.mod` 描述从单相 GS 改为三相不平衡主线；keywords 同步；CI 补 `moon build` 步骤。

## [0.1.0] - 2026-11-08

### Added

- 首次发布：单相平衡高斯-赛德尔潮流、Ybus 组装、三节点算例、`examples/demo`。
