# IEEE 123 全模型 M1b 阶段 2 第一块：ZIP 电压特性 + 源串联阻抗（0.6.8，2026-12-18）

**一句话**：在 0.6.7 的全模型（132 母线 / 131 支路）自洽基线上，把
Model=2（17 条）与 Model=5（15 条）共 32 条负荷按 OpenDSS 报告的 Model/ZipV
系数接入 `S(V)=S0·(a0+a1·|V|/v0+a2·(|V|/v0)²)`，并把官方 `Vsource`
串联阻抗按序阻抗公式折算后串入根母线 150；重新生成 `dist/ieee123_full.mbt`、
重跑 `scripts/check_ieee123_full.py`。
**结果：趋势差值较 0.6.7 缩小，但仍在 0.5% 之外，M1b 未完成；本目录只是趋势
对照，不是通过性证据。**

## 口径与边界

- 官方 IEEE 123 是**三线模型**（无中性导体）；不是四线制证据。
- 官方 DSS 文件未改；容差、既有 `KNOWN-DIFFERENCE` 未改；`dist/` 未清理。
- **本轮不碰** `XFM1` Δ-Δ 接线（0/1）与 `RegControl` 闭环（0/7）；未改
  0.5% 缺口的 A/B 选择。
- 全模型仍为**部分接入**：ZIP 32/32 与源阻抗 1/1 已接入，剩余未接入项见下表。

## ZIP 负荷模型（`dist/model.mbt`、`dist/zip.mbt`、`dist/delta.mbt`）

**公式**（与单相 `model/zip.mbt` 共用 `LoadZip`）：

```
S(V) = S0 · (a0 + a1·|V|/v0 + a2·(|V|/v0)²)
```

- 三类模型：Model=1 恒功率 `(a0,a1,a2)=(1,0,0)`；Model=2 恒阻抗
  `(0,0,1)`；Model=5 恒电流 `(0,1,0)`。三相不平衡网逐相用各相（Delta 为各
  线电压）模长缩放，不取平均电压。
- **系数来源**：`scripts/ieee123_full_loader.py` 通过 `opendssdirect 0.9.4`
  逐条读取 `Loads.Model()` 与 `Loads.ZipV()`。官方 91 条负荷的 `Loads.ZipV()`
  全部为 `[0,0,0,0,0,0,0]`（`ZipV` 仅 OpenDSS Model=8 ZIPV 使用），因此本算例
  的系数按 `Model` 映射：1→`(1,0,0)`、2→`(0,0,1)`、5→`(0,1,0)`；每条负荷在
  `opendss_elements.json` 中记录 `model / zipv_raw / zip_coeff_source / a0 /
  a1 / a2 / v0_pu`。若 `ZipV` 非零则原样使用其 P 权重（并要求 P/Q 权重一致，
  否则报错），本官方模型不触发该分支。P 与 Q 共用同一系数（模型约定）。
- **`v0` 定义**（标幺于相电压 / 相容量基准 `5000 kVA / 4.16 kV`，
  `kvbase_ln = 4.16/√3 = 2.4018 kV`）：
  - 星形单相：`v0 = kV / kvbase_ln`（OpenDSS `Load.kV` 为相对地电压）；
  - 星形三相：`v0 = (kV/√3) / kvbase_ln`（`Load.kV` 为线电压，逐相用相电压）；
  - 三角单相：`v0 = kV / kvbase_ln`（本库 `|v_ab|` 为相基准标幺，额定幅值
    `√3`；`kv·√3/(√3·kvbase_ln) = kV/kvbase_ln ≈ 1.732`）。7 条 Delta 中
    Model=1 1 条（`s35a`）、Model=2 3 条（`s65a/b/c`）、Model=5 3 条
    （`s76a/b/c`）。
- **求解口径**：前推回代每轮回代按**当前电压**更新负荷注入（`load_current` /
  `delta_line_current_model`），收敛判据 `tol = 1e-10` 未改，迭代次数记入
  `baseline.json`。Model=1 的 59 条仍走恒功率路径（`LoadZip::is_constant_power`）。

## 源串联阻抗（`dist/sweep.mbt`、`dist/model.mbt`）

官方 `Vsource.source`：`basekv = 4.16 kV`、`pu = 1`、`angle = 0`、`bus1 = 150`、
`R1 = 0 Ω`、`X1 = 0.0001 Ω`、`R0 = 0 Ω`、`X0 = 0.0001 Ω`（逐项读自 opendssdirect）。

**折算公式**（`Z_base = V_LL_base² / S_base = 4.16² / 5 = 3.46112 Ω`）：

```
z0 = (R0 + jX0) / Z_base
z1 = z2 = (R1 + jX1) / Z_base
zaa = (z0 + z1 + z2) / 3
zab = (z0 + a²·z1 + a·z2) / 3      ,  a = e^{j2π/3}
Z_s = [[zaa, zab, zab], [zab, zaa, zab], [zab, zab, zaa]]
```

代入本算例：`z0 = z1 = z2 = j2.889238e-5 p.u.`，`zaa = j2.889238e-5 p.u.`，
`zab ≈ 0`（仅浮点噪声 `1e-21`）。
前推每轮的根电压由 `V_150 = E_source − Z_s · I_source` 更新（`I_source` 为根
节点出口各子支路电流之和，变压器支路经 `tx_primary_current` 折算到原边），
`Z_s` 为零时保持旧的理想根电压行为；根节点电压变化计入每轮 `max_dV`。
因此**根母线 150 不再是理想 1.0 p.u.**：

| 相 | MoonBit 0.6.8（根母线 150） | OpenDSS 参考（根母线 150） |
|---|---:|---:|
| 1 | 0.999989617451022 | 0.9999897822781194 |
| 2 | 0.9999938807419898 | 0.9999938776441388 |
| 3 | 0.999992803375597 | 0.9999927965450621 |

## 实测结果（`check_ieee123_full.py`，`controlmode=off`）

| 量 | MoonBit 0.6.8 | OpenDSS 参考 |
|---|---:|---:|
| 收敛 / 迭代 | true / **10**（tol `1e-10`） | true / 3 |
| solver 最后偏差 `max|dV|` | `5.890828e-11 p.u.` | — |
| `max |I0|`（67 条三相 line） | `58.269580 A @ l115` | `56.388417 A @ l115` |
| `VUF max`（71 个三相母线） | `1.191434 % @ 300` | `1.143379 % @ 300` |

### 与 0.6.7 的趋势对照（只报差值，**未达 0.5%，M1b 未完成**）

| 量 | 0.6.7（恒功率 + 理想源） | 0.6.8（ZIP + 源阻抗） | 0.6.8 位置 | 变化 |
|---|---:|---:|---|---|
| `max |dV|` | `2.089094e-02 p.u.` @ 610.1 | **`1.695597e-02 p.u.`** | `610.1` | 缩小 |
| `max |dI|` | `5.017342e-02 p.u.` @ l115.1 | **`9.739914e-03 p.u.`** | `l115.1` | 约 5.1 倍 |
| `VUF` 差值 | `1.487944e-01 百分点` @ 300 | **`4.919258e-02 百分点`** | `95` | 约 3.0 倍 |

- `max |dV|` 1.70% 与 `max |dI|` 0.974% 仍大于 0.5%，整体**未达 0.5%**（VUF 差值
  `0.049 百分点`也无条件记录，不据此宣布通过），**不是通过**；
  `baseline.json` 的 `within_0_5_percent` 为 `false`，`status_note` 写明
  「趋势对照：仍在 0.5% 之外，M1b 未完成；不是通过性证据」。
- 差值来源（本轮未接入项）：`610.1` 是 `XFM1` 0.48 kV 副边侧，最大电压差仍由
  `XFM1` 以星形等值代替 Δ-Δ（零序阻断 0/1）主导；`VUF` 最大差移至母线 `95`，
  与 `RegControl` 闭环 0/7（7 台调节器固定默认档位，与 OpenDSS `controlmode=off`
  同口径）及 `XFM1` 星形等值相关；不声称落在 0.5% 内。

## 部分接入表（`baseline.json` 的 `partial`）

| 类别 | 0.6.7 | 0.6.8 | 说明 |
|---|---:|---:|---|
| 负荷 ZIP 电压敏感（Model=2/5） | 0 / 32 | **32 / 32** | Model=1 59 条恒功率；已按 OpenDSS Model/ZipV 系数缩放 |
| 源串联阻抗 | 0 / 1 | **1 / 1** | 序阻抗折算，根母线 150 由 `E − Z·I` 求得 |
| `RegControl` 闭环 | 0 / 7 | 0 / 7 | 本轮不碰；7/7 参数已入清单，固定默认档位 |
| `XFM1` Δ-Δ 接线 / 零序阻断 | 0 / 1 | 0 / 1 | 本轮不碰；星形等值支路（`xfm1_modeled_as_wye_equivalent=1`） |
| 调节器动态 | 0 / 7 | 0 / 7 | 固定默认档位 `taps=[1,1]` |
| 部件计数（母线 / line / 开关 / 变压器 / RegControl / 负荷 / 电容） | 132 / 126 / 8 / 8 / 7 / 91 / 4 | 同左 | 未改官方模型与计数 |

## 文件与复现

| 文件 | 内容 |
|---|---|
| `baseline.json` | 计数、部分接入、MoonBit 基线、OpenDSS 参考、新趋势对照、`previous_0_6_7` 旧值（由 `check_ieee123_full.py` 写） |
| `opendss_elements.json` | 加载器逐元件清单（含每条负荷 ZIP 系数与 `v0_pu`、源 `z0/z1/z_pu`）；由 `gen_ieee123_full.py` 写 |
| `README.md` | 本文件 |

```sh
# 在仓库根目录，用带 opendssdirect 的 Python（3.13.16 / opendssdirect 0.9.4）：
<python> scripts/gen_ieee123_full.py       # 官方 DSS -> dist/ieee123_full.mbt + opendss_elements.json
<python> scripts/check_ieee123_full.py    # 新基线 + 新旧趋势对照 -> baseline.json
moon test --target native                 # 含 ZIP / 源阻抗 / 全模型计数与自洽单测
moon run examples/ieee123_full_demo --target native
```

## 没做 / 边界

- **M1b 未完成**：与 OpenDSS 0.5% 对照未达；本库不写成已支持或已完成。
- 本轮未做：`XFM1` Δ-Δ 接线 / 零序阻断（1 台）、`RegControl` 闭环（7 台）、
  调节器动态调档。
- 未改容差与既有 `KNOWN-DIFFERENCE`；未改官方 DSS；未改变 0.5% 缺口的 A/B 选择。
