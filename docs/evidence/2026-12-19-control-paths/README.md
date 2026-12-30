# 控制语义的两个入口：实测对照（0.6.11，2026-12-19）

本目录记录 `dist/regcontrol.mbt` 两条控制入口在 IEEE 123 全模型与 IEEE 34 Mod 2
上的分接头实测。两条路径不合并：`run_regcontrol` 是库对外声明的控制行为；
`run_regcontrol_opendss_static` 只为对齐 OpenDSS `controlmode=static` 的静态控制
队列，服务于跨实现对照（IEEE 34）。详见 `docs/VERIFICATION.md` §3.9「控制语义的两个入口」。

## 实测命令（临时探针，每个组合独立运行；`max_control_steps=100`，`tol=1e-10`）

| 算例 | 路径 | 原始输出 |
|---|---|---|
| IEEE 123 全模型 | `run_regcontrol`（库对外声明行为，`case_ieee123_full_regulated` 使用） | `ieee123_run_regcontrol.txt` |
| IEEE 123 全模型 | `run_regcontrol_opendss_static`（对照路径） | `ieee123_run_regcontrol_opendss_static.txt` |
| IEEE 34 Mod 2 | `run_regcontrol`（原路径；该算例的 `case_ieee34_regulated` 未调用） | `ieee34_run_regcontrol.txt` |
| IEEE 34 Mod 2 | `run_regcontrol_opendss_static`（跨实现对照适配，`case_ieee34_regulated` 使用） | `ieee34_run_regcontrol_opendss_static.txt` |

## 分接头对照表

| 算例 | 控制器 | `run_regcontrol`（原路径） | `run_regcontrol_opendss_static` | 是否一致 |
|---|---|---:|---:|---|
| IEEE 123 | creg1a | 6 | 6 | 一致 |
| IEEE 123 | creg2a | 0 | 0 | 一致 |
| IEEE 123 | creg3a | 2 | 2 | 一致 |
| IEEE 123 | creg3c | 0 | 0 | 一致 |
| IEEE 123 | creg4a | 10 | 10 | 一致 |
| IEEE 123 | creg4b | 4 | 4 | 一致 |
| IEEE 123 | creg4c | 6 | 6 | 一致 |
| IEEE 34 | creg1a | 14 | 13 | **差 +1** |
| IEEE 34 | creg1b | 5 | 5 | 一致 |
| IEEE 34 | creg1c | 5 | 5 | 一致 |
| IEEE 34 | creg2a | 13 | 12 | **差 +1** |
| IEEE 34 | creg2b | 13 | 12 | **差 +1** |
| IEEE 34 | creg2c | 12 | 12 | 一致 |

- IEEE 123：两条路径给出相同最终抽头（`6/0/2/0/10/4/6`），但控制轮数不同
  （`run_regcontrol` 5 轮 / `run_regcontrol_opendss_static` 6 轮）。**结论不依赖路径选择**；
  最终潮流解也一致（10 迭代、`solver_max_dv = 1.3730556169927322e-11`）。
- IEEE 34：两条路径**不同**——原路径 `run_regcontrol` 给出 `14/5/5/13/13/12`
  （7 轮），OpenDSS 静态队列路径给出 `13/5/5/12/12/12`（9 轮，与 OpenDSS
  `controlmode=static` 逐项一致，见 `docs/evidence/2026-12-19-ieee34/baseline.json`）。
  差异来自控制时序语义：原路径所有控制器同轮按 1% 目标电压/档估算动作；OpenDSS
  静态队列按 `BoostNeeded=(Vreg−Vcomp)·PTRatio/BaseVoltage` 与 `AtLeastOneTap`
  0.7 步长计算，并按 `delay_sec` 分组（IEEE 34 中 reg1 `Delay=15 s`、reg2 `Delay=30 s`）。
  因此 **IEEE 34 的跨实现对照必须使用 `run_regcontrol_opendss_static`**，不能把原路径
  的数字当作 OpenDSS 对照结果。
- 两条路径都只做档位上下限钳制与 `max_control_steps` 上限，均不建模分接头机械寿命 /
  动作次数约束（属 ROADMAP M2）；`run_regcontrol` 另有控制拍级 `delay_ticks` /
  `min_interval_ticks`，`run_regcontrol_opendss_static` 没有这两个参数，只有 `delay_sec`
  最近组队列。
