# IEEE 123 两种口径的防御性数字（0.6.10，2026-12-19）

**一句话**：IEEE 123 全模型在两种口径下都满足 `max |dV| ≤ 5e-3 p.u.（0.5%）` 判据——
1) RegControl 闭环、两侧同口径 OpenDSS `controlmode=static`：`max |dV| = 5.486210e-06 p.u. @ 83.1`；
2) 仅补 XFM1 Δ-Δ、两侧 OpenDSS `controlmode=off`、调节器固定默认档位 `taps=[1,1]`、RegControl 旁路：
`max |dV| = 2.464782e-03 p.u. @ 114.1`。第二种口径说明**达标不依赖闭环调压口径**。

## 两组数字并列

| 量 | 口径 A：`controlmode=static` 闭环 7/7 | 口径 B：`controlmode=off` + XFM1 only + tap=1 |
|---|---:|---:|
| `max \|dV\|` | `5.486210e-06 p.u.` @ `83.1` | `2.464782e-03 p.u.` @ `114.1` |
| 位置 | `83.1` | `114.1` |
| 判据 `max \|dV\| ≤ 5e-3` | **PASS** | **PASS** |
| `max \|dI\|` | `2.412898e-05 p.u.` @ `l115.3` | `9.739914e-03 p.u.` @ `l115.1` |
| `VUF` 差值 | `1.555525e-04 百分点` @ `300` | `4.919258e-02 百分点` @ `95` |
| 含义 | 全量特征（XFM1 Δ-Δ + RegControl 7/7 + ZIP 32/32 + 源阻抗）与 OpenDSS 同闭环口径一致 | 去掉 RegControl 自由度、只用固定默认档位时模型仍与 OpenDSS `off` 同口径一致；`max |dI|/VUF` 保留 0.6.8 的残差，说明 0.5% 判据按任务定义是 `max |dV|` |

> 说明：口径 B 中 `max |dI| = 9.739914e-03 p.u.`、`VUF 差 = 4.919258e-02 百分点` 高于 0.5%（它们与 0.6.8 的值相同，因为 XFM1 下游无负荷，不改变线路电流）；本文件的结论严格限定为任务判据 `max |dV| ≤ 5e-3 p.u.` 两种口径都达标，不把口径 B 写成三项全达标。

## 原始输出（本目录）

| 文件 | 内容 |
|---|---|
| `check_ieee123_full.txt` | `scripts/check_ieee123_full.py` 的完整 stdout（同时包含口径 A 与防御性口径 B 的汇总行） |
| `check_ieee13_xfm1_opendss.txt` | `scripts/check_ieee13_xfm1_opendss.py` 的完整 stdout（xfm1 三个变体 PASS） |
| `moonbit_static_closed_loop.txt` | 口径 A 的 MoonBit `examples/ieee123_full_demo` 原始输出 |
| `moonbit_fixed_tap_xfm1_only.txt` | 口径 B 的 MoonBit demo 原始输出（`IEEE123_FIXED_TAP=1`） |
| `fixed_tap_xfm1_only.json` | 口径 B 的机器可读结果（由 `check_ieee123_full.py` 写） |

`docs/evidence/2026-12-19-xfm1-regcontrol/baseline.json` 同时新增字段
`defensive_fixed_tap_xfm1_only`，原有 `trend_comparison`、`previous_0_6_8` 等历史字段不改。

## 复现

```sh
<python> scripts/check_ieee123_full.py        # 写 baseline.json + 本目录 moonbit 原始输出 + fixed json
<python> scripts/check_ieee13_xfm1_opendss.py # xfm1 三个变体
IEEE123_FIXED_TAP=1 moon run examples/ieee123_full_demo --target native
```
