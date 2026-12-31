# M5 OLTC 控制器外部对照证据（0.6.18，2026-12-31）

## 目的与结论

目标：按 `docs/SCOPE.md` §5 M5 原验收判据——受控母线电压与最终档位与 OpenDSS 一致
（**档位差 0，电压 `0.02 p.u.` 以内**）——构造挂了 OLTC 控制器的 OpenDSS 算例，
与 `dist/oltc.mbt` 的控制逻辑同口径比较。

**结论：M5 原判据达标（PASS），M5 达标关闭并移入 `docs/SCOPE.md` §3 第 19 项。**

环境：Windows 本机，Python 3.13.5，`opendssdirect.py 0.9.4`（DSS C-API 0.14.5 /
OpenDSS SVN 3723）；日期 2026-12-31。

## 算例与口径

- 新增原创合成两母线算例 `cases/oltc/oltc_*.dss`（非 IEEE 标准数据；来源为本仓
  为 M5 构造的同口径算例，参数与 `examples/oltc_opendss_demo` 一致）：
  - p.u. 基准 100 kVA（三相）、230 V LN（OpenDSS `basekv=0.39837168` kV LL）；
  - 变压器漏阻抗 `0.03 + j0.05 p.u.` → OpenDSS `XHL=5.0`、`%Rs=[1.5, 1.5]`
    （逐绕组 1.5%，串联总 3%）；
  - 三相平衡恒功率负荷 `0.28 + j0.09 p.u.` = 28 kW + j9 kvar（`conn=wye model=1`）；
  - OLTC 档位 −6…+6、每档 2%（变比 0.88…1.12），初始 0 档
    （OpenDSS `NumTaps=12 MinTap=0.88 MaxTap=1.12 taps=[1.0, 1.0]`）；
  - OpenDSS 侧 `RegControl.oltc`：`winding=2`、`PTRatio=1`、`R=X=0`（无 LDC）、
    `MaxTapChange=1`（每次控制动作一档，对应 MoonBit 每次 `raise_tap` / `lower_tap` 一步）、
    `controlmode=static`；`VReg=target×230 V`、`Band=2×band×230 V`
    （OpenDSS 判据为 `|V − VReg| > Band/2`，故总宽是 2 倍）；
  - MoonBit 侧：`examples/oltc_opendss_demo` 用 `run_oltc`、
    `Oltc::new(2, 0, -6, 6, 0.02, target, band)`，同网同参数、恒功率负荷。
- `max_moves` 是 MoonBit 侧调档次数护栏；OpenDSS `RegControl` 没有等价的
  「累计调档次数上限」属性（靠死区 / 档位限位 / `maxcontroliter` 停止）。对照中
  足够时设 12，`raise_one_move` 场景恰好设 1（两侧都在 +1 档入带）；额度耗尽
  语义由 `dist/oltc_test.mbt` 白盒锁定。

## 实测（原始输出见 `check_oltc_opendss.txt`）

`scripts/check_oltc_opendss.py`（opendssdirect 0.9.4 实测，无桩，exit 0）：

| 场景 | 源 pu | 目标 ± 死区 p.u. | max_moves | OpenDSS 终档 | 本库终档 | OpenDSS 电压 p.u. | 本库电压 p.u. | \|dV\| p.u. | 结论 |
|---|---:|---|---:|---:|---:|---:|---:|---:|---|
| raise | 1.00 | 1.03 ± 0.01 | 12 | +2 | +2 | 1.026336814 | 1.027385697 | 1.049e-03 | PASS |
| raise_one_move | 1.00 | 1.01 ± 0.01 | 1 | +1 | +1 | 1.006599572 | 1.007129609 | 5.300e-04 | PASS |
| lower | 1.05 | 0.99 ± 0.01 | 12 | −2 | −2 | 0.996009754 | 0.994970813 | 1.039e-03 | PASS |
| limit_high | 1.00 | 1.15 ± 0.01 | 12 | +6 | +6 | 1.105285781 | 1.108314294 | 3.029e-03 | PASS |
| limit_low | 1.05 | 0.80 ± 0.01 | 12 | −6 | −6 | 0.913008933 | 0.909736579 | 3.272e-03 | PASS |

- 停位差：5 个场景均 **0 档**（判据 0 档）；
- 受控母线最大电压差 `|dV| = 3.272e-03 p.u.` ≤ `0.02 p.u.`（判据取自 SCOPE §5 M5
  原文，未放宽容差）；
- 覆盖控制器语义：死区（带内停止）、上下限（limit_high/low 顶 +6/−6）、每档 2%
  步进（`MaxTapChange=1`）、最大动作次数（raise_one_move 恰好 max_moves=1）、
  终档与受控母线电压；
- 末行：`M5 OLTC criterion: PASS - 5 scenarios, max |dtap|=0 (criterion 0),
  max |dV|=3.272e-03 pu (criterion 0.02 pu); deadband / limits / max-moves scenario
  exercised, MaxTapChange=1`。

白盒测试新增 1 条（`dist/oltc_test.mbt`，四后端 282 → **283**）：同参数五场景的
终档、入带 / 限位与求解次数。

## 文件

| 文件 | 内容 |
|---|---|
| `check_oltc_opendss.txt` | `scripts/check_oltc_opendss.py` 完整原始输出（OpenDSS 版本、MoonBit demo 行、5 场景逐项 tap/电压/差值与末行） |
| `regression_rerun.txt` | 0.6.18 门禁复跑：`moon fmt --check`、`moon check --target all --deny-warn`、四后端测试各 283/283、`check-release.ps1`、`check_oltc_opendss.py`、既有对照脚本（M8 同馈线、ZIP、IEEE 34、IEEE 123）复跑 |

旧证据目录原样保留；若复跑旧脚本改写了旧 `baseline.json` 的 Python 版本字段，已用
精确路径 `git restore` 还原。

## 复现

```sh
python scripts/check_oltc_opendss.py
```

脚本 exit 0 表示 M5 判据（档位差 0、受控母线 `|dV| ≤ 0.02 p.u.`）在 5 个场景全部
通过；CI examples job 已加入该步骤。

## 边界

- 合成平衡两母线算例、恒功率负荷、无 LDC（`R=X=0`）、`controlmode=static`。
- OpenDSS 无与 MoonBit `max_moves` 等价的累计调档次数上限；额度耗尽、ZIP 静特性、
  `WorstPhase` 判据与缺相拒绝属库内控制扩展，由 `dist/oltc_test.mbt` 白盒锁定，
  不在本次外部对照范围；不覆盖 M2 真秒级时序。
- 未改求解器核心、容差、旧算例输入、旧 check 脚本判定数字或旧证据。
