# M8 第五组对照的同馈线变体证据（0.6.17，2026-12-31）

## 目的与结论

目标：按 `docs/SCOPE.md` §5 M8 原验收判据——构造与 MoonBit 侧**同一张网**的 OpenDSS
变体（同样旁路 xfm1 与 634 负荷、三角负荷展平为星形），两侧同口径重跑，要求停位差
**0 档**、受控母线 `|dV| ≤ 3.0e-4 p.u.`。

**结论：M8 原判据达标（PASS），M8 达标关闭并移入 `docs/SCOPE.md` §3 第 18 项。**

环境：Windows 本机，Python 3.13.5，`opendssdirect.py 0.9.4`（DSS C-API 0.14.5 /
OpenDSS SVN 3723）；日期 2026-12-31。

## 同馈线变体

新增 `cases/ieee13/IEEE13-series-regcontrol.dss`。它与固定档位变体
`cases/ieee13/IEEE13-series-reg.dss` 是同一张网：源在 650、三台单相调节器
650.x→rg60.x（2.4 kV / 1666 kVA，XHL=0.01、%LoadLoss=0.01、初始档位 1.0）、
xfm1 与 634 负荷旁路、671/692 三角负荷按等总功率展平为星形、646 与星形基线一致
不挂负荷、线路对地电容不投。相对固定档位变体，差异仅为新增三行台账参数
`RegControl`（`VReg=122 Band=2 PTRatio=20 CTPrim=700 R=3 X=9`）与
`controlmode=static` 控制块（以及说明注释、Circuit 名），统一差异见
`variant_diff_vs_series_reg.txt`。

这正是 MoonBit 侧 `case_ieee13_reg_profile(1.0)` 的网络（固定档位同输入对照
`scripts/check_ieee13_reg_opendss.py` 已以 32 相 `4.050e-5 p.u.` / `7.930e-4°` 通过，
§3.1）。本变体三台控制器参数与旧全馈线对照一致；`controlmode=static` 与 MoonBit
稳态闭环同口径。

## 实测（原始输出见 `check_ieee13_regcontrol_samefeeder_opendss.txt`）

`scripts/check_ieee13_regcontrol_samefeeder_opendss.py`（opendssdirect 0.9.4 实测，无桩，
exit 0）：

| 侧 | 停位（a,b,c） | rg60（a,b,c）p.u. | 求解 / 备注 |
|---|---|---|---|
| OpenDSS 同馈线 RegControl（`controlmode=static`） | +8, +5, +7 | 1.049900, 1.031186, 1.043655 | 收敛 |
| 本库 LDC 分相闭环（`examples/ieee13_ldc_demo`） | +8, +5, +7 | 1.049909, 1.031190, 1.043662 | 9 次求解，3 相全部入带 |

- 停位差：3 相均为 **0 档**（判据 0 档）；
- 受控母线 rg60 max `|dV| = 9.251e-06 p.u.` ≤ `3.0e-4 p.u.`（判据取自 SCOPE §5 M8
  原文，未放宽容差，也不是按实测另定的阈值）；
- 末行：`M8 same-feeder RegControl criterion: PASS - stop-tap diff=0 taps (criterion 0),
  max |dV| at rg60=9.251e-06 pu (criterion 0.0003 pu), all 3 phases in band, 9 MoonBit sweeps`。

## 文件

| 文件 | 内容 |
|---|---|
| `check_ieee13_regcontrol_samefeeder_opendss.txt` | `scripts/check_ieee13_regcontrol_samefeeder_opendss.py` 完整原始输出 |
| `variant_diff_vs_series_reg.txt` | `IEEE13-series-regcontrol.dss` 相对 `IEEE13-series-reg.dss` 的 unified diff（证明仅新增 RegControl / 控制块与注释） |
| `regression_rerun.txt` | 0.6.17 门禁复跑：`moon fmt --check`、`moon check --target all --deny-warn`、四后端测试各 282/282、`check-release.ps1`、新脚本、旧全馈线 `check_ieee13_regcontrol_opendss.py`（数字与判定不变）、`check_ieee13_reg_opendss.py`、`check_ieee123_full.py`、`check_ieee34_opendss.py`、`check_ieee13_zip_opendss.py`、`check_regcontrol_ct_rating_opendss.py` |

旧证据目录原样保留；若复跑旧脚本改写了旧 `baseline.json` 的 Python 版本字段，已用
精确路径 `git restore` 还原。

## 复现

```sh
python scripts/check_ieee13_regcontrol_samefeeder_opendss.py
python scripts/check_ieee13_regcontrol_opendss.py   # 旧全馈线对照，仍 KNOWN-DIFFERENCE
```

新脚本 exit 0 表示 M8 判据（停位 0 档差、rg60 `|dV| ≤ 3.0e-4 p.u.`）通过；CI examples
job 已加入该步骤。

## 边界

- 本变体只覆盖 `controlmode=static` 稳态停位，不覆盖 M2 真秒级时序（M2 仍留 SCOPE §5）。
- 旧的全馈线第五组对照 `scripts/check_ieee13_regcontrol_opendss.py` 与它的
  `KNOWN-DIFFERENCE` 判定、2 档 / `1.239e-2 p.u.` 数字、2 档 / 0.02 p.u. 回归上界
  **全部不改**（§3.6）；本证据只关闭 M8 的替代判据。
- 未改求解器核心、容差、旧算例输入、旧 check 脚本判定数字或旧证据；本版无库代码与
  白盒测试改动，四后端仍 282/282。
