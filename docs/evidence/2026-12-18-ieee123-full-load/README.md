# IEEE 123 全模型 M1b 阶段 1：全量载入 + 自洽求解基线（0.6.7，2026-12-18）

> 0.6.8 更新（ZIP 32/32 + 源串联阻抗 1/1 接入后的新趋势与根母线电压）见
> [`../2026-12-18-ieee123-zip-source/README.md`](../2026-12-18-ieee123-zip-source/README.md)。

**一句话**：用 `scripts/ieee123_full_loader.py` 从官方 `cases/ieee123/IEEE123Master.dss`
逐元件读取全模型（`opendssdirect 0.9.4`，不手抄任何数字、不改官方 DSS），
`scripts/gen_ieee123_full.py` 生成 `dist/ieee123_full.mbt`，本库解出 132 母线 / 131 支路
（126 条 line 元件 + 4 条合并调节器支路 + 1 台 XFM1）的自洽基线（12 次迭代），
并与 OpenDSS 同模型做**趋势对照**。**本阶段只是「载入正确 + 自洽收敛 + 元件计数一致」；
趋势对照未达 0.5%，M1b 未完成，不写成已通过。**

## 口径与边界

- 官方 IEEE 123 是**三线模型**（无中性导体）；本目录只是全模型载入的阶段 1，不是四线制证据。
- **M1b 阶段 1 已载入并自洽求解，阶段 2 对照未达**：趋势对照只报 `max|dV|`、`max|dI|`、
  `VUF` 差值，不作为通过性证据，也不改变 0.5% 缺口的 A/B 选择。
- 官方 DSS 文件未改；容差与既有 `KNOWN-DIFFERENCE` 未改；`dist/` 未清理。
- **部分接入**（不把未接入的元件静默当成理想元件）：
  | 类别 | 已载入 | 未接入 / 部分 |
  |---|---:|---|
  | 母线 | 132 / 132 | — |
  | 线路 `Line.*` | 126 / 126（含 `linecode` 线路 118 + 开关 8） | —（R/X/C 3×3 矩阵按活跃相嵌入 3×3，线路充电 CMatrix 3×3 已并入；118 条 CMatrix 非零） |
  | 开关 `Sw1..Sw8` | 8 / 8 | 官方即 `Length=0.001` 短线路（`IsSwitch=False`），本库按短线路载入；`Sw7/Sw8` 接 `300_open`/`94_open` 叶节点，与 OpenDSS 同为闭合、电流 0 |
  | 调节器 | 7 / 7 变压器单元（合并为 4 条变压器支路） | 档位固定为官方默认 `taps=[1,1]`（与 OpenDSS `controlmode=off` 同口径）；`RegControl` 闭环动态 **0 / 7**（7 / 7 参数已读入 `opendss_elements.json`） |
  | `RegControl` | 7 / 7 参数 | 闭环动作 0 / 7 |
  | 负荷 | 91 / 91（Wye 84 经 `s`，Delta 7 经 `s_delta`） | Model=1 59 / 59 为恒功率；Model=2 17 条 + Model=5 15 条**按额定 S 恒功率载入**，电压敏感 ZIP 特性 **0 / 32** |
  | `XFM1` | 1 / 1 变压器支路（4.16/0.48 kV，150 kVA，XHL=2.72%，%Rs 合计 1.27%） | **Δ-Δ 接线 / 零序阻断 0 / 1 未建模**，以星形等值支路表示（`ratio=1.0` 在 4.16/0.48 两个电压区之间，漏抗归算到 0.48 kV / 5 MVA 基准 `0.423333 + j0.906667 p.u.`） |
  | 并联电容 | 4 / 4（`c83` 三相 0.12 p.u./相；`c88a/c90b/c92c` 单相 ≈0.0299944 p.u.） | — |
  | 源 | 根母线 `150` 理想 1.0 p.u. | 官方 `Vsource` 串联阻抗 `R1=0, X1=0.0001 Ω` **未建模** |

## 元件计数（单测强制，缺一类即失败）

`dist/ieee123_full_test.mbt` 的 `ieee123 full: element counts match official DSS`
与基线脚本都强制断言（MoonBit 生成清单与 Python 加载清单逐项相等）：

| 计数 | 值 | 细分 |
|---|---:|---|
| 母线 | **132** | 71 个三相母线（OpenDSS 量测口径） |
| 线路 `Line.*` 元件 | **126** | `linecode` 线路 118 + 开关 8 |
| 开关 | **8** | `sw1..sw8` |
| 变压器 | **8** | 调节器 7 + `xfm1` 1 |
| 调节器 | **7** | 合并为 4 条支路：`reg1a`（3 相）、`reg2a`（1 相）、`reg3a+reg3c`（1/3 相）、`reg4a+reg4b+reg4c`（3 相） |
| `RegControl` | **7** | `creg1a..creg4c` |
| 负荷 | **91** | Wye 84 / Delta 7；Model 1=59 / 2=17 / 5=15；单相 89 / 三相 2 |
| 电容 | **4** | `c83, c88a, c90b, c92c` |
| 网络支路 | **131** | 126 line + 4 调节器支路 + 1 XFM1；132 节点 / 131 支路为一棵树 |
| 线路充电 CMatrix 支路 | 126 | 118 条非零（线码线路），8 个开关为 0 |

## 基线（本库 12 次迭代）

| 量 | MoonBit 本库（全模型） | OpenDSS 参考（同模型 `controlmode=off`） |
|---|---:|---:|
| 收敛 / 迭代 | true / **12** | true / 3 |
| solver 最后偏差 `max|dV|` | `7.079e-11 p.u.` | — |
| `max |I0|`（67 条三相 line） | **63.460822 A @ l115** | 56.388417 A @ l115 |
| `VUF max`（71 个三相母线） | **1.292173 % @ 300** | 1.143379 % @ 300 |

> `max |I0|` 与 `VUF max` 的位置两侧一致（`l115`、母线 `300`）；数值差异来自上表
> 明确列出的部分接入项（尤其 Model=2 17 条与 Model=5 15 条按恒功率载入、XFM1
> 星形等值、源阻抗理想化）与调节器固定默认档位，不是按官方 ZIP/Δ-Δ 特性的求解结果。

## 与 OpenDSS 的趋势对照（只报差值，不是通过）

| 量 | 最大差 | 位置 |
|---|---:|---|
| `max |dV|` | **2.089094e-02 p.u.** | `610.1`（XFM1 0.48 kV 侧；Δ-Δ 未建模） |
| `max |dI|` | **5.017342e-02 p.u.** | `l115.1` |
| `VUF` 差值 | **1.487944e-01 百分点** | `300` |

**结论口径：趋势对照，未达 0.5%，M1b 未完成；不是通过性证据。**
`610.1` 的最大电压差与 XFM1 Δ-Δ 星形等值直接对应；`l115.1` 的电流差与 32 条
Model=2/5 负荷按恒功率展平、源阻抗理想化等因素对应；不声称落在 0.5% 内。

## 文件与复现

| 文件 | 内容 |
|---|---|
| `baseline.json` | 元件计数、部分接入计数、MoonBit 基线、OpenDSS 参考、趋势对照（由 `check_ieee123_full.py` 写） |
| `opendss_elements.json` | 加载器从官方 DSS 逐元件读出的清单与参数（不手抄；由 `gen_ieee123_full.py` 写） |
| `README.md` | 本文件 |

```sh
# 在仓库根目录，用带 opendssdirect 的 Python（3.13.16 / opendssdirect 0.9.4）：
<python> scripts/gen_ieee123_full.py       # 读官方 DSS -> dist/ieee123_full.mbt + opendss_elements.json
<python> scripts/check_ieee123_full.py    # 基线 + 趋势对照 -> baseline.json
moon test --target native                 # 含 2 条全模型计数/自洽求解单测
moon run examples/ieee123_full_demo --target native
```

## 没做 / 边界

- **M1b 阶段 2（与 OpenDSS 0.5% 对照）未达**；本库不声称全模型已支持或完成，ROADMAP 行写
  「阶段 1 已载入并自洽求解，阶段 2 对照未达」。
- `RegControl` 闭环（7/7 仅参数）、Model=2 17 条与 Model=5 15 条的 ZIP 电压敏感特性、
  `XFM1` Δ-Δ 接线、源串联阻抗均未接入；见上表与 `baseline.json` 的 `partial`。
- 不改变 0.5% 缺口的 A/B 选择；未改容差与既有 `KNOWN-DIFFERENCE`；未改官方 DSS。
