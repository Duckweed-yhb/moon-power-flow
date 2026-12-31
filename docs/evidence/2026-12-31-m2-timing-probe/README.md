# M2 IEEE 34 秒级时序 OpenDSS 重新探查证据（0.6.15，2026-12-31）

## 目的与结论

目标：用本机 `opendssdirect 0.9.4`（不使用桩）建立与库内
`run_regcontrol_timed` 同参数（IEEE 34 Mod 2、`dt=1s`、`horizon=120s`、
`max_tap_operations=100`、`tol=1e-10`、`max_iter=300`、同 `RegControl` 参数）的
OpenDSS 秒级时间轴动作序列对照，并按 `docs/SCOPE.md` §5 M2 原文判据
（给定时长与 Δt 下与 OpenDSS 调节器动作序列 **动作时刻 + 档位逐次一致**，
不放宽容差）判定。

**结论：未达标，M2 继续留在 `docs/SCOPE.md` §5，不写成已验证、不关闭。**
本轮拿到了有效且可复现的 OpenDSS 时间轴动作序列，最终档位与 60 个抽头变化
序列（控制器 + 起止档位）两侧完全一致；差异只剩 **2/60 个事件的时刻早 1 s**
（`creg1c 4->5`：OpenDSS 49 s vs 库内 50 s；`creg1b 4->5`：OpenDSS 67 s vs
库内 68 s）。严格「动作时刻 + 档位逐次一致」未满足，所以不关闭 M2，并如实
记录差值、时间原点口径与卡点。

本轮未改求解器核心、容差、既有算例输入、既有 check 脚本判定数字；未删旧证据；
单元测试仍四后端各 281/281（本版无新增测试）。

环境：Windows 本机，Python 3.13.5，`opendssdirect.py 0.9.4`；日期 2026-12-31。
模型：`cases/ieee34/ieee34Mod2.dss`（经 `scripts/ieee34_loader.py` 暂存暂存目录
编译，不改官方文件）。

## 先前探测的问题与官方源码确认的正确时间步用法

0.6.13 的旧探查（`docs/evidence/2026-12-31-m2-timing/opendss_timing_probe.txt`）
用 `controlmode=time` + `mode=daily, stepsize=1s, number=1` 得到
`6/1/1/9/9/9`，与 static / 库内不一致，因而记为未完成。本轮核对 OpenDSS 源码
（`dss-extensions/dss_capi` master，`src/Controls/RegControl.pas`、
`src/Common/Solution.pas`、`src/Common/SolutionAlgs.pas`、
`src/Common/ControlQueue.pas`，2026-12-31 查阅）后确认：

1. **命令顺序**：`TSolutionObj.Set_Mode` 会把 `ControlMode := DefaultControlMode`
   重置；因此必须先 `set mode=daily`，再 `set stepsize=1s`、`set number=1`，
   最后 `set controlmode=time`。脚本在设置后回读断言
   `mode=1 (daily)`、`controlmode=2 (time)`、`stepsize=1.0s`、`number=1`。
2. **默认日负荷曲线不是 1.0**：`SolveDaily` 每次求解前执行
   `ckt.DefaultHourMult := ckt.DefaultDailyShapeObj.GetMultAtHour(dblHour)`；
   OpenDSS 内置 `LoadShape.default`（`DefaultDailyShapeObj`）的 24 点 `PMult`
   首值为 **0.677**（完整数组见原始日志）。旧探查没有覆盖它，实际是在
   ~0.677 倍负荷下跑时间轴，因此终态是 `6/1/1/9/9/9`，与静态快照不同口径。
   本轮显式把 `LoadShape.default.PMult` 的 24 点全部设为 `1.0`（并打印覆盖前后
   数组），使时间轴运行与库内定时运行使用同一恒定负荷快照；
   首步总功率也从旧口径的 -1395.5 kW 回到静态快照 -1801.7 kW。
3. **时间原点**：`SolveDaily` 在 `SolveSnap` 之前调用 `IncrementTime()`，因此
   标准 daily 循环第一次 `Solve()` 已在 t=1 s，`Delay=15` 的首次动作出现在
   t=16 s；库内 `run_regcontrol_timed` 在 tick=0 首次评估，首个事件在 t=15 s。
   脚本另测了 t=0 预采样（`SolveNoControl()` + `SampleDoControlActions()`，
   不推进时间）作为时间原点对齐选项，对应首次动作 t=15 s。
4. **控制动作语义**：`RegControl.Sample` 计算 LDC 补偿电压，按
   `ComputeTimeDelay` 推入控制队列；TIMEDRIVEN 下 `DoPendingAction` 每次只走
   一档，仍有 pending 时按 `TapDelay` 推下一次动作。`Solution.SolveSnap` 在同一
   时间步内循环控制迭代：动作后会重新求解并在**同一时刻再采样一次**；库内定时
   闭环是每 tick 采样一次（动作后到下一 tick 再采样）。这正是下面 2 个边界事件
   相差 1 s 的原因。

## 同参数口径

`scripts/probe_ieee34_timing_opendss.py` 固定并打印：

- 模型：IEEE 34 Mod 2，6 个 RegControl（creg1a/b/c、creg2a/b/c），参数由
  `scripts/ieee34_loader.py` 从 opendssdirect 读取：`Vreg=122/124`、
  `Band=2`、`PTRatio=120`、`CTPrim=100`、`R/X=2.7/1.6`（reg1）与 `2.5/1.5`
  （reg2）、`Delay=15/30 s`、`TapDelay=2 s`、档距 `0.00625`、档位 `±16`；
- 库内：`run_regcontrol_timed(dt=1s, horizon=120s, max_tap_operations=100,
  tol=1e-10, max_iter=300)`，库内原始输出
  `docs/evidence/2026-12-31-m2-timing/ieee34_timed_run.txt`（0.6.13 产生，
  本轮以同一 API 复核事件完全一致）；
- OpenDSS：`scripts/ieee34_loader.py::compile_official()` 后在独立调用中
  编译；静态参考 `set controlmode=static; Solve()`；时间轴见上节。

## 实测结果（原始输出见 `probe_ieee34_timing_opendss.txt`）

- **OpenDSS 静态参考**（`controlmode=static`）：35 迭代、9 控制迭代，最终
  抽头 `13/5/5/12/12/12`（与既有 `check_ieee34_opendss.py` 一致）。
- **OpenDSS 时间轴，标准 daily 循环**（首次 `Solve` 在 t=1 s）：
  60 个事件，最终抽头 `13/5/5/12/13/12`（与库内相同）。
  与库内序列（60 事件）比较：控制器/起止档位序列完全一致（60/60）；时间整体
  +1 s 对齐后 58/60 一致，剩余 2 个事件各早 1 s：
  - `event[51]`：`creg1c 4->5`，OpenDSS t=49 s（对齐后）vs 库内 t=50 s；
  - `event[59]`：`creg1b 4->5`，OpenDSS t=67 s（对齐后）vs 库内 t=68 s。
  `strict exact match (time + tap, zero offset): False`。
- **OpenDSS 时间轴，t=0 预采样对齐**：同样 60 事件、最终抽头
  `13/5/5/12/13/12`；无时间偏移下 58/60 一致，同样这 2 个事件早 1 s。
- **库内 `run_regcontrol_timed`**：`finished=true`、`elapsed_ticks=69`、
  `sweeps=28`、最终抽头 `13/5/5/12/13/12`、60 事件。
- 结论：**M2 判据（动作时刻 + 档位逐次一致）未达**。差异已定位为
  OpenDSS 同一时间步动作后再次采样导致的 2 个边界事件 1 s 提前；不是档位序列
  或终态差异。未通过改容差、改算例或改旧判定掩盖，M2 保持 §5。

## 文件

| 文件 | 内容 |
|---|---|
| `probe_ieee34_timing_opendss.txt` | `scripts/probe_ieee34_timing_opendss.py` 完整原始输出：环境（Python 3.13.5 / opendssdirect 0.9.4）、库内事件、静态参考、LoadShape 覆盖前后、两次 OpenDSS 时间轴全事件、对比与结论 |
| `regression_rerun.txt` | 0.6.15 门禁复跑：`check_ieee123_full.py`、`check_ieee34_opendss.py`、`check_ieee13_zip_opendss.py` 与本探查脚本（全部 exit 0；前两项数字与 0.6.14 一致：5.486210e-06 / 1.730434e-05 等） |

旧证据 `docs/evidence/2026-12-31-m2-timing/` 原样保留，未修改；复跑时旧 `baseline.json` 被脚本改写的 Python 版本字段已 `git restore` 还原。

## 复现

```sh
python scripts/probe_ieee34_timing_opendss.py
```

脚本 exit 0 表示探查流程完成并成功取得两端序列（不等于 M2 通过）；其末尾
`verdict` 行明确输出 `NOT met strictly`。

## 边界

- 仅探查单一恒定负荷快照下的时序（`LoadShape.default` 覆盖为 1.0），不含真实
  负荷曲线/事件级负荷变化；
- 未改分接头机械寿命模型（仍只有动作次数上限）；
- 本证据只用于如实记录 M2 当前卡点，不构成关闭 M2 的通过性证据。
