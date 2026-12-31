# M2 秒级定时控制与分接头动作上限证据（0.6.13，2026-12-31）

本轮新增 `dist/regcontrol_timing.mbt` 的定时闭环入口 `run_regcontrol_timed`
（`TimedRegControlRun` / `TimedTapEvent` / `TimedControlStop`）：

- 按采样步长 `dt_sec = Δt` 与总时长 `horizon_sec` 推进离散事件；把
  `RegControlSpec` 上记录的 `delay_sec` / `tap_delay_sec` 用
  `ceil(seconds / Δt)` 落到采样拍；
- 每次动作只改一档，动作之间受 `TapDelay` 约束；同一方向连续越界满
  `Delay` 后才首次动作；
- 每个控制器累计分接头动作次数（每次档位变化 +1），达到
  `max_tap_operations` 后不再动作并返回显式 `OperationLimitReached`；
- 未到 horizon 时全部进入 `InBand` / `AtUpperLimit` / `AtLowerLimit` /
  `OperationLimitReached` 记为 `finished=true`，否则剩余控制器为 `Pending`。

未改求解器、容差、算例或既有检查脚本判定；原有 `run_regcontrol` 与
`run_regcontrol_opendss_static` 保持不变。

## 本目录原始材料

| 文件 | 内容 |
|---|---|
| `whitebox_test_output.txt` | `moon test --target native` 完整输出（277/277；新增 4 条白盒测试见 `dist/regcontrol_timing_test.mbt`） |
| `ieee34_timed_run.txt` | IEEE 34 Mod 2（`case_ieee34()` + `ieee34_regcontrol_specs()`，`dt=1s`、`horizon=120s`、`max_tap_operations=100`、`tol=1e-10`）的定时闭环原始输出 |
| `opendss_timing_probe.txt` | 本机 opendssdirect 0.9.4 对 IEEE 34 Mod 2 的控制模式 / 时序探测输出 |
| `regression_rerun.txt` | `check_ieee123_full.py` 与 `check_ieee34_opendss.py` 复跑输出（数字与 0.6.12 完全一致；旧 `baseline.json` 的 Python 版本字段差异已恢复，未改旧证据） |

## 白盒测试（4 条，四后端计入 277/277）

测试文件 `dist/regcontrol_timing_test.mbt`：

1. `timed regcontrol delay shifts events but keeps final taps`：同一算例
   `delay_sec=0` 与 `delay_sec=5s`（`Δt=1s`、`TapDelay=2s`）对比，最终档位
   相同、动作序列逐项相同，所有事件时刻整体 +5s——延时只推迟不改停位。
2. `timed regcontrol TapDelay orders tap events`：`Delay=3s`、`TapDelay=4s`，
   事件时刻为 `3, 7, 11, ...`，每事件升一档且严格递增——TapDelay 事件顺序。
3. `timed regcontrol stops at tap operation limit`：`max_tap_operations=2`，
   只产生 2 个事件、最终 tap=2、状态 `OperationLimitReached`，之后的采样拍
   不再动作。
4. `timed regcontrol rejects invalid timing parameters`：`dt_sec<=0` /
   `horizon_sec<0` / `max_tap_operations<0` 返回结构化 `Control` 错误。

## IEEE 34 定时运行结果（库内确定性时序，不是 OpenDSS 已对照结论）

`ieee34_timed_run.txt`：`dt=1s`、`horizon=120s`、`max_tap_operations=100`：

- `finished=true`，`elapsed_ticks=69`（69s），`sweeps=28`；
- 最终抽头 `creg1a=13, creg1b=5, creg1c=5, creg2a=12, creg2b=13, creg2c=12`；
- 全部控制器 `in compensation band`，动作次数
  `13 / 5 / 5 / 12 / 13 / 12`（共 60 个事件）；
- 首个事件发生在 t=15s（reg1 组 `Delay=15`），reg2 组首个事件在 t=30s
  （`Delay=30`），相邻动作间隔 2s（`TapDelay=2`）；
- 该结果与 OpenDSS `controlmode=static` 的 `13/5/5/12/12/12` 不完全相同
  （`creg2b` 多 1 档）：静态队列没有真实时间轴，不能当作同口径时序验证。

## OpenDSS 时序对照：**未完成**

`opendss_timing_probe.txt` 记录本机 `opendssdirect 0.9.4` 实测：

- `controlmode=static`（readback=0）可复现静态终态
  `13/5/5/12/12/12`（35 迭代 / ControlIterations 9），但没有秒级时间轴；
- `controlmode=on`（readback=-1）被静默拒绝（与既有记录一致）；
- `controlmode=time`（readback=2）配 `mode=daily, stepsize=1s, number=1`
  连续 `Solve()` 120 次，tap 变化序列为：
  16s 时 reg1 组到 1 档，18/20/22/24/26s 时 `creg1a` 到 6 档，31s 起 reg2
  组动作，47s 后停在 `6/1/1/9/9/9`（与 static 终态、库内定时结果均不同）；
- `controlmode=dynamic`（readback=0）与 `controlmode=event`（readback=1）
  在 snapshot 下不产生时间推进的动作序列。

因此**未能建立稳定同参数的 OpenDSS 秒级动作序列对照**；按任务约定，本轮
只把库内确定性时序白盒测试与 IEEE 34 定时输出作为证据，并如实记录
「OpenDSS 对照未完成」，**不写成已验证**。M2 在 `docs/SCOPE.md` 仍保留为
后续里程碑（验收判据未全部拿到），不写成已支持。
