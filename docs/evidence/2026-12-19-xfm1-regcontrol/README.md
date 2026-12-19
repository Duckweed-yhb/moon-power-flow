# IEEE 123 全模型 M1b 达标：XFM1 Δ-Δ + RegControl 7/7 闭环（0.6.9，2026-12-19）

**一句话**：0.6.9 按 OpenDSS 报告接入 `XFM1` 的 Δ-Δ 接线与零序阻断，并把
7 个 `RegControl` 做成闭环抽头步进（PT/CT/R/X/Vreg/Band/winding 取自 opendssdirect）；
MoonBit 与 OpenDSS 在同一闭环模式（`controlmode=static`）下对比，
**max |dV| = `5.486210e-06 p.u.` @ `83.1` ≤ `5e-3`（0.5%）——按本版判据 M1b 达标**；
max |dI| `2.412898e-05 p.u.` @ `l115.3`，VUF 差 `1.555525e-04 百分点` @ `300`；
7 个调节器最终抽头与 OpenDSS 逐项一致：`creg1a=6, creg2a=0, creg3a=2, creg3c=0,
creg4a=10, creg4b=4, creg4c=6`。

## 新旧对照（均如实实跑，未改容差）

> **参考模式说明**：0.6.8 及之前两侧都是 OpenDSS `controlmode=off`（调节器固定在
> 默认档位 `taps=[1,1]`）；0.6.9 起 MoonBit 端启用 RegControl 闭环，因此 OpenDSS
> 参考也使用同一闭环模式 `controlmode=static`（本机 `opendssdirect 0.9.4` 静默拒绝
> `controlmode=on`，与 §3.6 / IEEE 13 台账结论一致）。`baseline.json` 的
> `previous_0_6_8` 保留 0.6.8 的旧值（`off` 模式）并列，便于追溯。

| 量 | 0.6.8（off 参考，固定 tap） | 0.6.9（static 参考，闭环 7/7） | 0.6.9 位置 |
|---|---:|---:|---|
| `max |dV|` | `1.695597e-02 p.u.` @ 610.1 | **`5.486210e-06 p.u.`** | `83.1` |
| `max |dI|` | `9.739914e-03 p.u.` @ l115.1 | **`2.412898e-05 p.u.`** | `l115.3` |
| `VUF` 差值 | `4.919258e-02 百分点` @ 95 | **`1.555525e-04 百分点`** | `300` |

补充观察（调试过程实跑，非最终 baseline）：仅接入 XFM1 Δ-Δ、尚未启用 RegControl
（两侧仍 `controlmode=off`、固定 tap=1）时，`max |dV|` 已从 `1.695597e-02 p.u.`
@ `610.1` 降到 `2.464782e-03 p.u.` @ `114.1`（max |dI| / VUF 不变，因 XFM1 下游
无负荷）；随后 7/7 RegControl 与 OpenDSS `static` 并进后得到上表最终值。

> 0.6.10（2026-12-19）已将这条防御性口径提升为正式结论（与上表并列达标），
> 见 `docs/evidence/2026-12-19-defensive-xfm1-off/README.md` 与本目录 `baseline.json`
> 新增字段 `defensive_fixed_tap_xfm1_only`（历史字段不改）。

## XFM1 Δ-Δ 相量映射与零序阻断

从 `opendssdirect` 读到的 `XFM1`：`buses=[61s, 610]`、`conns=[delta, delta]`、
`kVs=[4.16, 0.48]`、`kVAs=[150, 150]`、`taps=[1,1]`、`XHL=2.72%`、
`%Rs=[0.635, 0.635]`（串联 `1.27%`）；折算到 0.48 kV / 5 MVA 侧
`z = 0.423333 + j0.906667 p.u.`、`k = 1.0`（p.u. 两侧相电压基准比同线电压比，
空载 `V_sec_pu = V_pri_pu`）、相移 `0°`。

实现（`dist/model.mbt` 的 `TxSpec.zero_seq_blocked`、`dist/txshift.mbt`）：
令 `P(x) = x − avg(x)·1`（去掉零序分量的投影），对任意三相相量：

```
V_sec   = k · P( sequence_rotate(V_pri, +θ) )
I_pri   = k · P( sequence_rotate(I_sec, −θ) )
```

- Δ-Δ 两侧都没有中性点/零序通路：零序电压不传、零序电流不传（`P` 同时作用于
  电压与电流，功率守恒 `ΣV_sec·conj(I_sec) = ΣV_pri·conj(I_pri)`）；
- 白盒单测（`dist/txshift_test.mbt` 新增 2 条）锁定：任意不平衡 + 零序输入下
  `V_sec` 逐相等于 `P(V_pri)`、线电压不受零序移除影响、纯零序输入输出为零、
  `k=0.5` 时线电压按 0.5 缩放；电流侧零序阻断与复功率守恒；
- 全模型单测锁定 `XFM1` 是唯一 `zero_sequence_blocked` 变压器，边 `61s → 610`
  确实启用（`dist/ieee123_full_test.mbt` 新增 1 条）。

## RegControl 7/7 闭环（`dist/regcontrol.mbt`）

`scripts/ieee123_full_loader.py` 从官方 DSS 逐项读取（不手填）：
`vreg / band / ptratio / ctprim / R / X / winding / delay / tapdelay`、
变压器 `numtaps / maxtap / mintap` 与档距 `0.00625`、限位 `[-16, +16]`；
7 个控制器分属 4 条调节器支路：

| RegControl | 变压器 | 所在支路 | 受控相 | Vreg / Band | PT / CT | R / X | Winding | Delay / TapDelay |
|---|---|---|---|---:|---|---:|---:|---|
| `creg1a` | `reg1a`（3 相） | 150→150r | a/b/c 联动 | 120 / 2 | 20 / 700 | 3 / 7.5 | 2 | 15 s / 2 s |
| `creg2a` | `reg2a` | 9→9r | a | 120 / 2 | 20 / 50 | 0.4 / 0.4 | 2 | 15 s / 2 s |
| `creg3a` | `reg3a` | 25→25r | a | 120 / 1 | 20 / 50 | 0.4 / 0.4 | 2 | 15 s / 2 s |
| `creg3c` | `reg3c` | 25→25r | c | 120 / 1 | 20 / 50 | 0.4 / 0.4 | 2 | 15 s / 2 s |
| `creg4a` | `reg4a` | 160→160r | a | 124 / 2 | 20 / 300 | 0.6 / 1.3 | 2 | 15 s / 2 s |
| `creg4b` | `reg4b` | 160→160r | b | 124 / 2 | 20 / 300 | 1.4 / 2.6 | 2 | 15 s / 2 s |
| `creg4c` | `reg4c` | 160→160r | c | 124 / 2 | 20 / 300 | 0.2 / 1.4 | 2 | 15 s / 2 s |

闭环算法：
- 每轮按各控制器当前档位重建网络（每相变比 `k_p = base_k · (1 + tap·0.00625)`），
  调用一次前推回代（`tol=1e-10` 未改）；量测受控绕组侧（`winding=2` 取副边母线
  电压与支路电流；`winding=1` 取原边 + `tx_primary_current` 折算）的 PT/CT 二次侧
  补偿电压 `V_comp = V_pt − (I_CT)·(R+jX)`，按 `Vreg ± Band/2` 判升/降/保持；
- 首轮按约 1% 目标电压 / 档估算一次动作档数（与 OpenDSS `static` 观察轨迹
  `0→10→14→15`、`0→4→6` 一致，单次不超过 `MaxTapChange=16` 与上下限），之后
  每轮重新求解再判，直至全部入带/顶限位或达到 `max_control_steps`；
- 最终档位与 OpenDSS `controlmode=static` 逐项一致（见上）；MoonBit 5 轮控制求解
  （最后一轮潮流 10 迭代），OpenDSS `ControlIterations=6`、潮流总迭代 18；
- 控制拍延时参数 `delay_ticks` / `min_interval_ticks` 保留，稳态静态对照取 0；
  OpenDSS 原始 `Delay=15 s` / `TapDelay=2 s` 随配置记录；真秒级时序属 M2；
- 白盒单测（`dist/regcontrol_test.mbt` 4 条）：抽头步进入带且变比一致、目标不可达
  时停在上限 `+16` / `AtUpperLimit`、`max_control_steps=1` 时不改档且结果与最后
  解一致、非法 spec/支路下标被结构化拒绝（不 panic）。

## 根母线 150 与最终抽头

| 项 | MoonBit 0.6.9 | OpenDSS static 参考 |
|---|---:|---:|
| 根母线 150 相 1/2/3 `|V|` p.u. | `0.999989973372 / 0.999994169631 / 0.999993120330` | `0.999989973163 / 0.999994169620 / 0.999993120687` |
| 最终抽头 (1a/2a/3a/3c/4a/4b/4c) | `6 / 0 / 2 / 0 / 10 / 4 / 6` | `6 / 0 / 2 / 0 / 10 / 4 / 6` |
| `max |I0|`（67 条三相 line） | `58.849010 A @ l115` | `58.851012 A @ sw1` |
| `VUF max`（71 个三相母线） | `1.061458 % @ 160` | `1.061497 % @ 160` |

## 部分接入表（`baseline.json` 的 `partial`）

| 类别 | 0.6.8 | 0.6.9 | 说明 |
|---|---:|---:|---|
| `XFM1` Δ-Δ 接线 / 零序阻断 | 0 / 1 | **1 / 1** | 相量映射 + `P` 零序投影；星形等值 0/1 |
| `RegControl` 闭环 | 0 / 7 | **7 / 7** | 7/7 参数、最终抽头与 OpenDSS static 逐项一致 |
| 调节器动态（非固定默认档） | 0 / 7 | **7 / 7** | 固定默认档计数 0/7 |
| 负荷 ZIP 电压敏感（Model=2/5） | 32 / 32 | 32 / 32 | 0.6.8 已接入 |
| 源串联阻抗 | 1 / 1 | 1 / 1 | 0.6.8 已接入 |
| 元件计数（母线 / line / 开关 / 变压器 / 负荷 / 电容） | 132 / 126 / 8 / 8 / 91 / 4 | 同左 | 未改官方模型与计数 |

**校准与诚实要求**：容差未改（1e-10 潮流；`check_ieee123_full.py` 不设宽松阈值），
官方 DSS 未改；对比模式从 `off` 改为两侧同口径的 `static` 已在上面与
`baseline.json` 写明；0.6.8 旧值与旧证据目录保持不变。按本版判据
**max |dV| ≤ 0.5%（5e-3 p.u.）= 达标**，且 max |dI| 与 VUF 差也远低于 0.5%。

## 文件与复现

| 文件 | 内容 |
|---|---|
| `baseline.json` | 计数、partial、OpenDSS static 参考、MoonBit 基线、7 个最终抽头、新趋势对照、`previous_0_6_8` |
| `opendss_elements.json` | 加载器逐元件清单（含 XFM1 Δ-Δ 参数、每条 RegControl 参数与延时、每条变压器档距/上下限） |
| `README.md` | 本文件 |

```sh
# 仓库根目录，用带 opendssdirect 0.9.4 的 Python（3.13.16）：
<python> scripts/gen_ieee123_full.py       # 官方 DSS -> dist/ieee123_full.mbt + opendss_elements.json
<python> scripts/check_ieee123_full.py    # XFM1 + RegControl 闭环，对照 OpenDSS static -> baseline.json
moon test --target native                 # 269 tests（含 Δ-Δ / RegControl 白盒）
moon run examples/ieee123_full_demo --target native
```

## 边界与没做

- 仍需真实秒级 `Delay` / `TapDelay` 时序与分接头机械约束（SCOPE M2）；本轮闭环按
  稳态控制拍（`delay_ticks` 可配，静态对照 0），OpenDSS 的 `Delay`/`TapDelay`
  仅记录并写明。
- `controlmode=on` 在本机 `opendssdirect 0.9.4` 静默拒绝；参考取同口径
  `controlmode=static`，`ControlIterations=6` 的结果与 `on` 的稳态停位口径一致。
- 本模型仍是官方**三线**模型（不是四线制）；未改官方 DSS、未改容差与既有
  `KNOWN-DIFFERENCE`，未改变 0.5% 缺口的 A/B 选择。
