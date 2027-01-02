# M2 维护加固证据（Unreleased，候选 0.6.21；基于 0.6.20；验证时间 2027-01-02）

> **更正指路（2027-01-02 晚，审核修复后补注）**：本目录文件保留修复前快照原样，下列
> 第 27–28 行“在补偿带边界”的旧归因已作废。根因已定位为 OpenDSS TIMEDRIVEN 队列语义
> 实现缺陷（旧队列模型漏掉无句柄的 TapDelay 后续项），修复后探索性升台阶剖面 A/B 与
> 受控扰动均与 OpenDSS 逐事件一致。详见 [`upstep-probe/README.md`](upstep-probe/README.md)
> 与 `docs/VERIFICATION.md` §3.14；原验收曲线 53/53 与其余数字保持原样。

## 目的与结论

0.6.20 只对**线性**剖面（`1.0 → 0.85 / 60 s` 后保持）做过 OpenDSS 严格外部对照
（46/46 事件零偏移一致），分段常数（阶跃）剖面只有白盒。本轮在 0.6.20 已发布后做维护加固：
① 新增一个有工程意义的非恒定分段常数（阶跃）剖面并做真实外部严格对照；
② 补新 API 的边界与鲁棒性白盒；
③ 接入 CI 并更新文档。不新增故障类型 / 网络算法 / 外部模型导入，不重开已关闭里程碑，
不调容差，不改旧算例输入 / 旧判定 / 旧证据，不打 tag、不 push、不 publish、不建 Release。

**结论：分段常数（阶跃）剖面外部严格对照 53/53 事件零偏移一致、终态抽头一致；
新增 6 条边界白盒后四后端各 300/300；旧恒定 60/60 与线性 46/46 判定/证据不变；
未发现需要修改实现代码的真实缺陷。**

## 1. 分段常数（阶跃）剖面与严格外部对照

- 库内示例：`examples/ieee34_timed_step_demo`（`run_regcontrol_timed_with_profile`）：
  IEEE 34 Mod 2、`dt=1 s`、`horizon=120 s`、`max_tap_operations=100`、
  `tol=1e-10`、`max_iter=300`、`ieee34_regcontrol_specs()`；
  剖面为分段常数（`TimedLoadInterp::PiecewiseConstant`）：
  `t=0..40 s` 倍率 `1.0` → `t=40..80 s` 倍率 `0.93` → `t=80..120 s` 倍率 `0.86`。
  两个阶跃时刻都落在采样整秒上（40 s / 80 s），验证段起点生效的边界语义。
- 选择理由：两步降负荷使 0–40 s 保留升档动作、40 s / 80 s 两次降负荷触发降档动作，
  事件序列（53 事件）与终态 `11/4/4/9/10/11` 均不同于恒定快照基线
  （60 事件，终态 `13/5/5/12/13/12`）与线性斜坡（46 事件，终态 `10/4/3/10/9/10`）。
  边界：本次只声称该已测试曲线；探索性试跑的升台阶曲线在补偿带边界曾出现 1–4 个事件差
  （未作为验收曲线、未提交）。不声称任意阶跃曲线逐事件一致。
- 库内实测（`ieee34_timed_step_run.txt`）：53 事件、`finished=true`、`elapsed_ticks=120`、
  `elapsed_seconds=120`、`sweeps=147`；终态抽头 `creg1a=11, creg1b=4, creg1c=4,
  creg2a=9, creg2b=10, creg2c=11`；末事件 `creg1a 12->11` 在 t=97 s
  （`creg1a 13->12` t=95 s）。
- 严格外部对照脚本：`scripts/check_ieee34_timing_step_opendss.py`（opendssdirect 0.9.4，
  无桩，exit 0；`check_ieee34_timing_step_opendss.txt`）：
  - 环境：2027-01-02，Windows 本机，Python 3.13.5，`opendssdirect.py 0.9.4`
    （DSS C-API 0.14.5 rev 87d85c2622c8281b92255335bc7c09b11191b21d / OpenDSS SVN 3723，
    DSS-Python 0.15.7）；模型 `cases/ieee34/ieee34Mod2.dss`（经 `scripts/ieee34_loader.py`
    临时目录编译，不改官方文件）。
  - OpenDSS 侧把 `LoadShape.default` 改为 `npts=121`、`sinterval=1`，并令
    `PMult=[f(1),…,f(120),f(0)]`（实测 daily LoadShape 索引：t=0 读末点、t=k 秒读第 k 点，
    因此预采样 t=0 读到 f(0)=1.0，整秒阶跃落点正确）；逐点回读校验 PMult，并断言
    `t=40 -> 0.93`、`t=80 -> 0.86`；按 `set mode=daily → set stepsize=1s → set number=1
    → set controlmode=time` 设置并回读断言 `mode=1 / controlmode=2 / stepsize=1.0 / number=1`；
    t=0 预采样（`SolveNoControl()` + `SampleDoControlActions()`，不推进时间）总有功
    `-1801.747190 kW`（与恒定快照、线性剖面对照一致）；采样总有功
    `t=1 s -1801.757306 kW`、`t=40 s -1841.387790 kW`、`t=80 s -1751.210541 kW`、
    `t=120 s -1742.814276 kW`，确认阶跃曲线已生效。
  - OpenDSS 结果：53 事件、终态 `11/4/4/9/10/11`；输出
    `prearmed t=0 strict exact (time + controller + from/to tap, zero offset): True (53/53 events)`、
    `final taps identical: True`；末行
    `M2 IEEE 34 timing step criterion: PASS - 53/53 events identical (time + controller +
    from/to tap, zero offset, prearmed t=0 daily timeline, piecewise-constant load profile
    1.0 -> 0.93 at 40 s -> 0.86 at 80 s), final taps 11/4/4/9/10/11 (library) /
    11/4/4/9/10/11 (OpenDSS) identical`。
- 旧对照与回归（`regression_opendss.txt`，均 exit 0、数字不变）：
  `check_ieee34_timing_opendss.py`（恒定 60/60 零偏移一致，终态 13/5/5/12/13/12）、
  `check_ieee34_timing_profile_opendss.py`（线性 46/46，终态 10/4/3/10/9/10）、
  `check_oltc_opendss.py`、`check_ieee13_regcontrol_samefeeder_opendss.py`、
  `check_ieee13_regcontrol_opendss.py`（KNOWN-DIFFERENCE）、
  `check_regcontrol_ct_rating_opendss.py`、`check_ieee34_opendss.py`、
  `check_ieee123_full.py`。跑完已 `git restore --` 两个可能被改写 Python 版本字段的旧
  `baseline.json`（`docs/evidence/2026-12-19-ieee34/baseline.json`、
  `docs/evidence/2026-12-19-xfm1-regcontrol/baseline.json`）。

## 2. 新 API 边界与鲁棒性白盒（294 → 300）

本轮未发现需修改实现代码的真实缺陷，实现文件行为不变；新增 6 条白盒测试：

- `dist/regcontrol_load_profile_test.mbt` 4 条：
  - `timed load profile single point clamp and extreme inputs`：单点（分段/线性）与
    首尾钳制（含首点不在 0、负时间、±Inf 时间按首尾钳制、NaN 时间确定性钳到首点且不 panic）；
    0 倍率与 `1e308` / `1e-300` 合法倍率原样返回；
  - `timed load profile rejects infinities and oversized tables`：`±Inf` 时间/倍率拒绝
    （错误含 `time_sec` / `multiplier`）；100001 点表拒绝（错误含 `100000`）；
  - `timed load profile extreme factors and input immutability`：简单网 `horizon=30 s` 下
    零倍率与 `1e-300` 极小倍率均可完成闭环（事件数 > 0、`elapsed_ticks=30`），输入网络
    `s` 分量不被改写，解网络负荷按末点倍率缩放；`1e308` 极大倍率返回结构化错误而非
    panic / NaN；
  - `legacy run_regcontrol_timed regression unchanged`：旧入口锁定终态 `[4]`、4 事件
    （t=0..3）、`elapsed_ticks=3`、`sweep_count=5`、`operations=[4]`。
- `dist/tap_life_test.mbt` 2 条：
  - `tap life rejects infinities and handles tiny or near-budget wear`：`±Inf` 预算 /
    `+Inf` / 负每次磨损拒绝；`budget=3e-300, per=1e-300` 上界与第 4 次拒绝、状态不变；
    `budget=1.0, per=0.999999999999` 一次后仅剩 ≤1e-12、第二次拒绝；单次
    `1.0 + 5e-13` 在相对容差 `1e-12 * budget` 内允许并钳制到预算；
  - `tap life accumulation tolerance state immutability and priority`：`budget=0.3,
    per=0.1` 三次累计浮点误差 `0.30000000000000004` 在相对容差内钳到 `0.3` 并耗尽；
    同一初始状态重复申请互不改写（纯值状态不变）；`life_operations=0` / `wear_budget=0` /
    两者皆 0 的拒绝优先级（次数优先）。
- 白盒输出（`whitebox_profile_tests.txt` / `whitebox_legacy_tests.txt` /
  `whitebox_tap_life_tests.txt`）：`*timed load profile*` 7/7、`*legacy run_regcontrol_timed*`
  1/1、`*tap life*` 8/8；四后端各 **300/300**（`tests_four_backends.txt`）。

## 3. 门禁与文件

- `gates.txt`：`moon fmt --check` exit 0、`moon check --target all --deny-warn` exit 0、
  `scripts/check-release.ps1` exit 0（`Duckweed/moon-power-flow@0.6.20 [README.md, README_EN.md]`，
  `moon.mod` 保持 `0.6.20`）。
- 环境快照（`environment.txt`）：`moon 0.1.20261207 (454d7df 2026-12-07)`，Windows 本机，
  Python 3.13.5，`opendssdirect.py 0.9.4`；`git rev-parse HEAD` 为生成证据时的代码提交
  `0bc3d915982a210c3a89deec74facb9b1be9916c`（`test(m2): 补齐时变负荷剖面与分接头寿命边界白盒`）。

| 文件 | 内容 |
|---|---|
| `check_ieee34_timing_step_opendss.txt` | 新脚本 `scripts/check_ieee34_timing_step_opendss.py` 原始输出（环境、剖面、库内运行、LoadShape 回读校验与总有功、53/53 严格一致、PASS 行，exit 0） |
| `ieee34_timed_step_run.txt` | `moon run examples/ieee34_timed_step_demo --target native` 输出：6 终档、`meta`、53 条 `event` |
| `whitebox_profile_tests.txt` | `moon test --target native --filter "*timed load profile*"` 输出（7/7） |
| `whitebox_legacy_tests.txt` | `moon test --target native --filter "*legacy run_regcontrol_timed*"` 输出（1/1） |
| `whitebox_tap_life_tests.txt` | `moon test --target native --filter "*tap life*"` 输出（8/8） |
| `regression_opendss.txt` | 旧恒定/线性对照与 6 个受影响 OpenDSS 回归脚本复跑输出（全部 exit 0、数字不变） |
| `tests_four_backends.txt` | 四后端 `moon test` 摘录：native / js / wasm-gc / wasm 各 300/300 |
| `gates.txt` | `moon fmt --check`、`moon check --target all --deny-warn`、`check-release.ps1` 输出（exit 0） |
| `environment.txt` | 验证时间、环境版本、HEAD/log/status、moon 版本 |

## 4. 复现

```sh
python scripts/check_ieee34_timing_step_opendss.py   # 或 Git Bash 用 python3；PowerShell 可用 py
moon run examples/ieee34_timed_step_demo --target native
moon test --target native --filter "*timed load profile*"
moon test --target native --filter "*legacy run_regcontrol_timed*"
moon test --target native --filter "*tap life*"
moon fmt --check
moon check --target all --deny-warn
moon test --target all
```

旧证据目录 `docs/evidence/2027-01-m2-load-profile/`、`docs/evidence/2027-01-m2-tap-life/`、
`docs/evidence/2027-01-quarter-final/`、`docs/evidence/2026-12-*` 等原样保留，未修改。
