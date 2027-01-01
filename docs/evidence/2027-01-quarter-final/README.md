# 2026-11 至 2027-01 季度收口最终验证证据（Unreleased，基于 0.6.19）

本目录记录 2027-01-01 季度收口（含 tap_life 边界修复与动态 PASS 行复核）在当前源码树内容上的
本机完整验证原始日志。版本号按任务要求保持 `0.6.19` 未改（Unreleased；建议下一版 0.6.20
待用户确认）；未 push / tag / publish。M2 两项实现完成但 0.6.19 已发布包不含，暂留
SCOPE §5，待 0.6.20 发布后移入 §3 第 20 项；机械寿命模型为独立纯值模型，需调用方手动
逐个动作接入。

## 环境

- 验证日期：2027-01-01
- OS：Windows 本机
- Python：3.13.5（`E:/py/anconda_download/python.exe`）
- OpenDSS：`opendssdirect.py 0.9.4`；DSS C-API 0.14.5 rev
  87d85c2622c8281b92255335bc7c09b11191b21d，OpenDSS SVN 3723（[FPC 3.2.2] 64-bit build）；
  完整版本行见 `opendss_checks.txt` 首段
- js 后端测试需把本机 node 目录加入 PATH（脚本内已注入）
- 最终验证运行时的 git HEAD / 时间 / 工作区状态记录在 `environment.txt`（验证在最终代码
  提交 `b15c333` 之上执行；本次提交只更新文档与证据记录，代码与脚本不变）

## 结果摘要

| 检查项 | 结果 |
|---|---|
| `moon fmt --check` | exit 0（`fmt_check.txt`） |
| `moon check --target all --deny-warn` | exit 0（`check_all.txt`） |
| `moon test --target native` | **294/294**，exit 0（新增 10 条：profile 4 + tap_life 6） |
| `moon test --target js` | **294/294**，exit 0 |
| `moon test --target wasm-gc` | **294/294**，exit 0 |
| `moon test --target wasm` | **294/294**，exit 0 |
| `scripts/check-release.ps1` | `release consistency OK: Duckweed/moon-power-flow@0.6.19`，exit 0（`check_release.txt`） |
| `scripts/check_ieee34_timing_opendss.py` | exit 0（恒定快照 60/60 事件零偏移一致、终态 13/5/5/12/13/12） |
| `scripts/check_ieee34_timing_profile_opendss.py` | exit 0（时变负荷线性剖面 46/46 事件零偏移一致、终态 10/4/3/10/9/10） |
| `scripts/check_oltc_opendss.py` | exit 0（M5 旧判定与数字不变） |
| `scripts/check_ieee13_regcontrol_samefeeder_opendss.py` | exit 0（M8 旧判定与数字不变） |
| `scripts/check_ieee13_regcontrol_opendss.py` | exit 0（旧 `KNOWN-DIFFERENCE` 判定不变） |
| `scripts/check_regcontrol_ct_rating_opendss.py` | exit 0（M3 旧结果不变） |
| `scripts/check_ieee34_opendss.py` | exit 0（旧判定与数字不变；baseline.json 已还原） |
| `scripts/check_ieee123_full.py` | exit 0（旧判定与数字不变；baseline.json 已还原） |
| `examples/ieee34_timed_demo` | exit 0（60 事件 / 终态 13/5/5/12/13/12） |
| `examples/ieee34_timed_profile_demo` | exit 0（46 事件 / 终态 10/4/3/10/9/10） |
| `examples/tap_life_demo` | exit 0（模型 A 7 允许/6 拒绝、模型 B 10/3；demo 数字未因边界修复变化） |

## 文件

| 文件 | 内容 |
|---|---|
| `fmt_check.txt` | `moon fmt --check` 原始输出与退出码 |
| `check_all.txt` | `moon check --target all --deny-warn` 原始输出与退出码 |
| `tests_four_backends.txt` | 四后端 `moon test` 的 `Total tests` 行与退出码摘要 |
| `check_release.txt` | `scripts/check-release.ps1` 原始输出（版本一致性 OK） |
| `opendss_checks.txt` | 8 个受影响/回归 OpenDSS 脚本完整原始输出与退出码（新脚本 + 旧脚本 + OLTC/RegControl/CT/IEEE34/IEEE123） |
| `examples_run.txt` | 三个 M2 示例原样输出（旧定时、时变剖面、机械寿命） |
| `environment.txt` | 运行时 git HEAD / 最近提交 / 工作区状态 / `moon version` |

说明：运行 `check_ieee34_opendss.py` 与 `check_ieee123_full.py` 会改写旧证据目录
`docs/evidence/2026-12-19-ieee34/baseline.json` 与
`docs/evidence/2026-12-19-xfm1-regcontrol/baseline.json` 的 Python 版本字段；本脚本运行后
已执行精确 `git restore --` 还原，旧证据原文未改。旧证据目录全部保留原样。
