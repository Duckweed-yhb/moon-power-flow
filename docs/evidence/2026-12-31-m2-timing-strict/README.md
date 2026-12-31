# M2 IEEE 34 秒级时序根因修复与严格 60/60 对照证据（0.6.19，2026-12-31）

## 目的与结论

目标：针对 0.6.15 探查留下的 2 个早 1 s 事件（`creg1c 4->5`：OpenDSS 49 s vs 库内 50 s；
`creg1b 4->5`：OpenDSS 67 s vs 库内 68 s），定位根因并构造与 OpenDSS 完全同口径的时间轴，
按 `docs/SCOPE.md` §5 M2 原判据（给定时长与 Δt 下与 OpenDSS 调节器动作序列
**动作时刻 + 档位逐次一致**，不放宽容差）做严格对照。

**结论：原「动作时刻 + 档位逐次一致」严格判据已达到 —— 60/60 事件（时刻 + 控制器 + from/to
档位）零偏移严格一致，终态抽头 `13/5/5/12/13/12` 一致。**

但按本轮约定：**真实负荷曲线 / 事件级负荷变化与分接头机械寿命模型未做**，所以 M2 **仍留
`docs/SCOPE.md` §5、未移入 §3、不写成已支持**；本证据只覆盖恒定负荷快照（`LoadShape.default`
24 点 PMult 全设为 1.0）、单一 120 s 时间轴、Δt=1 s、IEEE 34 Mod 2。

## 根因

- OpenDSS `TSolutionObj.SolveSnap`（`Common_Solution.pas`）在同一时间步内循环控制迭代：
  每轮 `SolveCircuit` 后 `CheckControls` → `Sample_DoControlActions`（采样全部控制器 +
  执行 `actionTime <= t` 的到期动作，`Common_ControlQueue.pas` `DoActions` →
  `DoPendingAction`）。动作后同一 t 重新求解并**再次采样全部控制器**；某控制器因另一控制器
  动作而刚出带时，其 `ComputeTimeDelay`（`Controls_RegControl.pas`；`IsInverseTime=false`
  返回 `TimeDelay`）推入 `t + Delay`，**从该 t 起算**。
- 旧 `run_regcontrol_timed` 每 tick 只在动作前采样一次（动作后到下一 tick 才重新评估），
  这类重新武装的 Delay 从 `t+1` 起算，于是这两个事件晚 1 s（50 s / 68 s）。

## 修复

`dist/regcontrol_timing.mbt` 的 `run_regcontrol_timed` 主循环内加同 tick 控制迭代：一个
`while !tick_done` 内循环重复「评估全部控制器 → 执行本拍到期的动作（事件仍记该 tick）→
若发生动作则 `regcontrol_apply_taps` + `sweep`（`sweeps += 1`）并再次评估；无动作则结束本拍」；
同一拍迭代超过 10000 次报错。原有语义（`max_tap_operations`、`blocked_until` / TapDelay、
`pending_since` / Delay、`in_band` / `stop` / `v_comp`、`finished`、`elapsed_ticks`、
`elapsed_sec`）不变，未改求解器核心、容差、旧算例输入或旧判定。

## 时间原点约定

`SolveDaily` 在 `SolveSnap` 之前调用 `IncrementTime()`，因此标准 daily 循环第一次 `Solve()`
已在 t=1 s（所有时间戳整体 +1 s）。脚本主对照先做 t=0 预采样
（`SolveNoControl()` + `SampleDoControlActions()`，不推进时间），与库内 `tick * dt` 口径
对齐；同时把标准 daily 循环作为第二项检查：在统一 -1 s 时间原点差下必须同样 60/60 一致
（这只是时间戳定义差，不是事件差）。

## 实测结果

原始输出见 `check_ieee34_timing_opendss.txt`、`ieee34_timed_run_0619.txt`。

- 环境：Windows 本机，Python 3.13.5，`opendssdirect.py 0.9.4`（DSS C-API 0.14.5 rev
  87d85c26, OpenDSS SVN 3723）；日期 2026-12-31。模型 `cases/ieee34/ieee34Mod2.dss`
  （经 `scripts/ieee34_loader.py` 编译）。
- 库内（修复后，`examples/ieee34_timed_demo`，`dt=1s`、`horizon=120s`、
  `max_tap_operations=100`、`tol=1e-10`、`max_iter=300`）：60 事件；
  `finished=true`、`elapsed_ticks=67`、`elapsed_seconds=67`、`sweeps=29`；
  终态抽头 `creg1a=13, creg1b=5, creg1c=5, creg2a=12, creg2b=13, creg2c=12`；
  `creg1c 4->5` 在 49 s、`creg1b 4->5` 在 67 s。
- 修复前（0.6.13–0.6.18）：`elapsed_ticks=69`、`sweeps=28`、50 s / 68 s。旧证据
  `docs/evidence/2026-12-31-m2-timing/`、`docs/evidence/2026-12-31-m2-timing-probe/` 原样保留。
- OpenDSS prearmed t=0 daily 时间轴：60 事件、终态抽头同上；
  `prearmed t=0 strict exact (time + controller + from/to tap, zero offset): True (60/60 events)`。
- OpenDSS 标准 daily 时间轴（首次 `Solve` 在 t=1 s）：
  `standard daily strict exact after uniform -1.0 s time-origin shift ...: True (60/60 events)`。
- 终态抽头：`final taps identical: True ({'creg1a': 13, 'creg1b': 5, 'creg1c': 5,
  'creg2a': 12, 'creg2b': 13, 'creg2c': 12})`。
- 末行：`M2 IEEE 34 timing strict criterion: PASS - 60/60 events identical (time + controller
  + from/to tap, zero offset, prearmed t=0 daily timeline), final taps 13/5/5/12/13/12
  identical; standard daily matches with uniform +1.0 s SolveDaily timestamp origin`。
- 白盒回归：新增 1 条 `dist/regcontrol_timing_test.mbt` 测试
  `timed regcontrol resamples same tick like OpenDSS SolveSnap`（283 → 284），
  断言 60 事件、终态 13/5/5/12/13/12、`elapsed_ticks=67`、`sweep_count=29`、
  `creg1c 4->5` t=49 s、`creg1b 4->5` t=67 s；四后端 284/284。

## 文件

| 文件 | 内容 |
|---|---|
| `check_ieee34_timing_opendss.txt` | `scripts/check_ieee34_timing_opendss.py` 完整原始输出（库内摘要、OpenDSS 两次时间轴、严格对照判定、PASS 行，exit 0） |
| `ieee34_timed_run_0619.txt` | `moon run examples/ieee34_timed_demo --target native` 原始输出：6 个终档、`meta`、60 条 `event` |
| `regression_rerun.txt` | 0.6.19 门禁复跑：`moon fmt --check`、`moon check --target all --deny-warn`、四后端 `moon test`（各 284/284）、`scripts/check-release.ps1`，以及 `check_ieee123_full.py`、`check_ieee34_opendss.py`、`check_ieee13_zip_opendss.py`、`check_ieee13_regcontrol_samefeeder_opendss.py`、`check_ieee13_regcontrol_opendss.py`、`check_oltc_opendss.py`、`probe_ieee34_timing_opendss.py`（旧 0.6.15 探查脚本，原样保留）与新脚本复跑，全部 exit 0 |

旧证据目录 `docs/evidence/2026-12-31-m2-timing/`、`docs/evidence/2026-12-31-m2-timing-probe/`
未修改；复跑时旧 `baseline.json` 被脚本改写的 Python 版本字段已 `git restore` 还原。

## 复现

```sh
python scripts/check_ieee34_timing_opendss.py
moon run examples/ieee34_timed_demo --target native
```

脚本 exit 0 表示严格判据通过（60/60 事件零偏移一致且终态抽头一致），否则 exit 1。

## 边界

- 仅覆盖恒定负荷快照（`LoadShape.default` 全 1.0）、单一 120 s 时间轴、Δt=1 s、IEEE 34 Mod 2；
- 真实负荷曲线 / 事件级负荷变化未做；
- 分接头机械寿命模型未做（仍只有 `max_tap_operations` 动作次数上限）；
- 本证据不把 M2 移入 `docs/SCOPE.md` §3，不写成已支持；M2 继续留在 §5 并写明剩余项。
