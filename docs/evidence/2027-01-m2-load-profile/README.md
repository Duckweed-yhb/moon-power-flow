# M2 时变负荷曲线（P1）证据（Unreleased，待发 0.6.20；基于 0.6.19；验证日期 2027-01-01）

## 目的与结论

为 `run_regcontrol_timed` 增加显式、可配置的时变负荷剖面，并在真实的非恒定负荷曲线上与
OpenDSS 0.9.4 + opendssdirect 做同 Δt、同采样原点的严格对照（判据沿用 SCOPE §5 M2 的
零偏移、逐项一致，不放宽成近似一致）。

**结论：P1 完成，外部严格对照 46/46 事件零偏移一致，终态抽头一致。**

- 库内（`examples/ieee34_timed_profile_demo`，`run_regcontrol_timed_with_profile`）：
  IEEE 34 Mod 2、`dt=1 s`、`horizon=120 s`、`max_tap_operations=100`、
  `tol=1e-10`、`max_iter=300`；剖面为线性插值：`t=0 s` 倍率 1.0 → `t=60 s` 倍率 0.85，
  之后保持 0.85 到 120 s。结果：**46 个事件**、`finished=true`、`elapsed_ticks=120`、
  `elapsed_seconds=120`、`sweeps=141`；终态抽头
  `creg1a=10, creg1b=4, creg1c=3, creg2a=10, creg2b=9, creg2c=10`；
  末事件 `creg2c 9->10` 在 t=48 s。
- OpenDSS 侧（opendssdirect 0.9.4，无桩，DSS C-API 0.14.5 rev 87d85c26 / OpenDSS SVN 3723）：
  预置 t=0 采样（`SolveNoControl()` + `SampleDoControlActions()`，不推进时间）后跑 120 步
  1 s daily 循环；t=0 预采样总有功 `-1801.747190 kW`（与恒定快照一致）。结果：46 个事件、
  终态抽头同上；`prearmed t=0 strict exact (time + controller + from/to tap, zero offset):
  True (46/46 events)`，`final taps identical: True`。
- 新脚本末行（终档从两侧实测动态格式化，仅在 events_ok 且 taps_ok 后打印）：`M2 IEEE 34
  timing profile criterion: PASS - 46/46 events identical (time + controller + from/to tap,
  zero offset, prearmed t=0 daily timeline, linear load profile 1.0->0.85 over 60 s then
  hold), final taps 10/4/3/10/9/10 (library) / 10/4/3/10/9/10 (OpenDSS) identical`。
- 既有 0.6.19 恒定快照严格对照未改：`check_ieee34_timing_opendss.py` 复跑仍 60/60 零偏移一致
  （见 `regression_constant_timing.txt`）。

## 环境与时间原点

- 环境：2027-01-01，Windows 本机，Python 3.13.5，`opendssdirect.py 0.9.4`；OpenDSS 版本见原始输出首行；
  模型 `cases/ieee34/ieee34Mod2.dss`（经 `scripts/ieee34_loader.py` 临时目录编译，不改官方文件）。
- 时间原点：与 0.6.19 相同，脚本用 t=0 预采样（`SolveNoControl` + `SampleDoControlActions`，
  不推进时间）对齐库内 `tick · dt` 口径，再跑 `Solve()` 120 次（t=1..120 s）；`set mode=daily`
  → `set stepsize=1s` → `set number=1` → `set controlmode=time`，并回读断言
  `mode=1 / controlmode=2 / stepsize=1.0 / number=1`。
- **OpenDSS daily LoadShape 索引陷阱（实测）**：IEEE 34 官方 DSS 的每条负荷都写了
  `daily=default`。默认 `LoadShape.default` 为 24 点、`sinterval=3600`（1 h）；daily 时间轴
  在小时 `hour` 处按 `Round(hour / HrInterval)` 取 1 基索引（t=0 读到**末点**，t=k 秒读到
  `PMult[(k-1) mod Npts]`，即 t=1 s 用第 1 个点）。脚本把 `LoadShape.default` 改为
  `npts=121`、`sinterval=1`，并令 `PMult = [f(1), ..., f(120), f(0)]`（f(t) 为上述线性
  剖面），从而 t=0..120 s 的 daily 倍率精确等于 f(t)；脚本回读 npts/sinterval 并打印
  t=0 总有功与 46/46 严格比对结果。

## 库内 API 契约（P1）

- 新类型 `TimedLoadInterp::{PiecewiseConstant, Linear}`、`TimedLoadPoint`、
  `TimedLoadProfile`（`dist/timed_load_profile.mbt`）：
  - `TimedLoadPoint::new(time_sec, multiplier)`：校验时间非负有限、倍率非负有限；
  - `TimedLoadProfile::new(interp, points)`：至少 1 点、最多 100000 点、点时间严格递增、
    每点时间/倍率合法；非法输入返回带原因的错误字符串；
  - `multiplier_at(time_sec)`：首点之前取首点、末点之后保持末点；`PiecewiseConstant`
    取时间不大于当前时刻的最后一个点（段起点生效，左闭右开）；`Linear` 在相邻点间线性插值。
- 新入口 `run_regcontrol_timed_with_profile(..., profile)`（`dist/regcontrol_timing.mbt`）：
  - 每个采样拍 `tick` 先取 `factor = profile.multiplier_at(tick · dt_sec)`，用 factor 缩放
    每条母线的星形负荷 `s` 与三角支路负荷 `s_delta`，然后重解潮流并评估控制器；
  - 保留 0.6.19 的同拍控制迭代 / 重采样与 Delay 起算语义；同一拍内动作后以本拍负荷重解并
    重新采样；最后一个采样拍仍只评估不动作；
  - 带剖面运行不因某一拍全部入带而提前结束，而是走完 `horizon_sec`（负荷后续变化可再次把
    控制器推出带）；`finished` 表示最后一个采样拍全部控制器处于终止状态；
  - 未传剖面的旧入口 `run_regcontrol_timed` 保持恒定负荷快照 1.0、旧 API 与旧结果不变
    （`dist/regcontrol_timing_test.mbt` 原 5 条测试仍全过）。

## 覆盖的负荷类型与限制

- 倍率作用于：每条母线的星形负荷 `s` 与三角支路负荷 `s_delta`（均含其上的 `LoadZip`
  电压静特性：只缩放其 nominal `s`，`load_zip` 系数与 `v0` 不变）。
- 不作用于：并联导纳 / 电容（`y_shunt`、`y_shunt_matrix`）、线路、变压器、开关、根电压与
  源阻抗（与 OpenDSS LoadShape 只缩放负荷 kW/kvar、不缩放 capacitor/shunt 一致）。
- 限制：全局统一倍率，不是逐负荷 / 逐相分配；不含单负荷级别的时间表、事件级投切、
  时变电容 / 源、EMT 或动态模型；外部对照仅 IEEE 34 Mod 2 恒定网络参数下的 120 s、Δt=1 s
  线性剖面；分段常数与线性边界由白盒测试锁定（含简单网 2.0→0.6 台阶与 2.0→0.5 斜坡）。
- 本次外部对照未发现模型差异；若以后出现差异，按既有规则定位根因，不回改旧证据或放宽判据。

## 文件

| 文件 | 内容 |
|---|---|
| `check_ieee34_timing_profile_opendss.txt` | 新脚本 `scripts/check_ieee34_timing_profile_opendss.py` 原始输出（环境、剖面、库内运行、OpenDSS LoadShape 信息、46/46 严格对照、PASS 行，exit 0） |
| `ieee34_timed_profile_run.txt` | `moon run examples/ieee34_timed_profile_demo --target native` 输出：6 个终档、`meta`、46 条 `event` |
| `whitebox_tests.txt` | `moon test --target native --filter "*timed load profile*"` 输出（4 条白盒：参数校验、分段 / 线性边界、非平凡负荷改变事件与确定性、IEEE 34 线性剖面回归） |
| `regression_constant_timing.txt` | 旧脚本 `scripts/check_ieee34_timing_opendss.py` 复跑输出（仍 60/60 零偏移一致） |
| `regression_timed_control_tests.txt` | 旧 5 条定时控制白盒测试复跑输出 |

## 复现

```sh
python scripts/check_ieee34_timing_profile_opendss.py
moon run examples/ieee34_timed_profile_demo --target native
moon test --target native --filter "*timed load profile*"
```

旧证据 `docs/evidence/2026-12-31-m2-timing-strict/` 等原样保留，未修改。
