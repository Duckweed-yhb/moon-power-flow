# IEEE 123 缺口清单（M1 ②③）

**一句话**：本库要对照的是 `cases/ieee123/IEEE123Master.dss` 这份**官方三线模型**
（`tshort/OpenDSS` 的 `Distrib/IEEETestCases/123Bus/`，无第 4 根导体）。第 2 段在
「路线 A：官方节点子集两侧对照」与「路线 B：把全模型搬进本库」之间选了 A，并且
**路线 A 已拿到 E1 PASS**（子集 `{150, 150r, 149, 1}`，数字见
`docs/evidence/2026-12-16-ieee123-baseline/README.md`）。本文件只记录**全模型
（M1b）还缺什么**与补齐代价的粗估——**估算不实现**，也不把任何条目写成「部分支持」。

口径先定死：

- **官方 IEEE 123 是三线模型**；②③ 写成「同一份三线模型两侧对照」，不得写成
  「与官方 IEEE 123 的四线制一致」。
- ① 的参考是另一个算例：**本仓自建的显式四线制算例**（3 母线 × 4 导体、根中性点
  单点直接接地），见 `docs/evidence/2026-12-16-four-wire-reference/`；不能与官方
  123 混写。
- 不得用 IEEE 33 或星形等效代替（SCOPE §5 M1 验收 ④）。
- M1 在 SCOPE §5 拆成 **M1a**（① + 官方节点子集 ②③，**已完成并拿到 E1**）与
  **M1b**（全模型 132 母线：0.6.7 阶段 1 载入、0.6.8 ZIP 32/32 + 源阻抗 1/1、0.6.9 XFM1 Δ-Δ 1/1 + RegControl 7/7 闭环达标，max |dV| 5.486210e-06 p.u.@83.1 ≤5e-3）。M1a + M1b 均完成，对外能力状态升级为「已支持」（SCOPE §3 第 14 项）；以下保留历史缺口与完成记录。2026-12-19（0.6.10）补充：两种口径并列达标（口径 A 闭环 `controlmode=static` max |dV| `5.486210e-06 p.u.@83.1`；口径 B 防御性 `controlmode=off` + 仅补 XFM1 Δ-Δ + 固定 tap=1 max |dV| `2.464782e-03 p.u.@114.1`，均 ≤5e-3；口径 B 的 max |dI|/VUF 仍是 0.6.8 残差，结论严格限定为 max |dV| 判据；证据 `docs/evidence/2026-12-19-defensive-xfm1-off/`）；第二参照保持 OpenDSS（`docs/PANDAPOWER-123.md`）。

## 1. 官方模型清点（只读文件，注释行不计）

| 类别 | 数量 | 备注 |
|---|---:|---|
| 母线 | 132（OpenDSS 基线） | 71 个带齐三相（1,2,3）；含常开备用母线 `300_OPEN`、`94_OPEN` |
| 线路 `New Line.` | 126 | 118 条带 `LineCode=` 的线路 + 8 个开关（`Sw1`..`Sw8`） |
| 线码 `New linecode.` | 29 | 17 个三相、4 个两相、8 个单相；各有 `rmatrix` / `xmatrix` / `cmatrix` |
| 变压器 | 8 个对象 | `reg1a`（master 内，3 相 5000 kVA）+ `reg2a`、`reg3a`、`reg3c`、`reg4a`、`reg4b`、`reg4c`（Regulators 文件，单相 2000 kVA）+ `XFM1`（master 内，150 kVA） |
| 调压器控制器 `RegControl` | 7 | master 1 个（`creg1a`）+ Regulators 文件 6 个；参数含 `vreg=120/124`、`band=1/2`、`ptratio=20`、`ctprim=50/300/700`、`R/X` |
| 并联电容 | 4 | `C83`（三相 600 kvar 4.16 kV）、`C88a` / `C90b` / `C92c`（单相 50 kvar 2.402 kV） |
| 负荷 `New Load.` | 91 | 89 单相 + 2 三相；84 Wye + 7 Delta；`Model=1` 59 / `Model=2` 17 / `Model=5` 15 |

开关细节：`Sw1`..`Sw6` 是**常合**短线路（`r1=r0=1e-3`、`x1=x0=0`、`Length=0.001`）；
`Sw7`/`Sw8` 是**常开**开关，DSS 写成通往 `300_OPEN` / `94_OPEN` 的短线路（`Sw8` 单相）。

`XFM1` 铭牌（master 189–191 行）：`Phases=3`、`Xhl=2.72`、两个绕组 `kV=4.16` 与
`kV=0.48`、`kva=150`、`conn=Delta`、`%r=0.635`（每绕组 0.635，串联总 1.27%）。

## 2. 元件 → 本库支持 → 缺什么 → 补齐代价

代价是**粗估（未实施）**，写成人日量级只用于判断路线 A / B，不是排期承诺。

| # | 元件 / 能力 | 本库现状（证据） | 缺什么（M1b） | 补齐代价（粗估） |
|---|---|---|---|---|
| 1 | 三线线路与 3×3 线阻抗矩阵（118 条线码线路，含 1/2 相） | **支持**：3×3 复阻抗矩阵、逐相状态与缺相传播；IEEE 13 星形 / 三角 / 固定档位 / xfm1 四组对照 E1 已过（§3.1）。单/两相支路用 3×3 补零 + `Switch::open_phase` 表达（IEEE 13 已有两相支路） | 118 条线路 + 29 个线码的 DSS→`DistNet` 生成脚本（`rmatrix`/`xmatrix` 每英里值 × `Length` 换算到 p.u.；1/2 相矩阵嵌入 3×3）；132 母线拓扑（含两个 `_OPEN` 备用母线） | 低–中：约 1–2 人日（生成器 + 逐支路核对；求解器不用改） |
| 2 | 线路充电 C 矩阵 | **支持（0.6.5 已接入）**：`dist/model.mbt` 增 `Y3` 3×3 对称复导纳矩阵与 `DistNode.y_shunt_matrix`；`dist/charging.mbt` 的 `with_line_charging_matrix` 按 pi 模型折半把含相间互容的 CMatrix 并入两端母线；`dist/sweep.mbt` 回代 `I_shunt = Y_diag·V + Y3·V`。官方 123 的平衡子集 / 多负荷不平衡子集上 OpenDSS/本库 cmatrix ON/OFF 四组 PASS（tol `1e-3` 未改，见 `docs/evidence/2026-12-17-ieee123-cmatrix-solver/`）；`dist/charging_matrix_test.mbt` 锁定 `l115` 电容导纳值；IEEE 13 的逐相对角 `with_line_charging` 旧路径不变 | **全模型搬运已于 0.6.7 完成（132 母线 / 118 线码线路 + 8 开关），充电模型在 0.6.8 全模型求解中生效；0.6.9 M1b 达标** | 充电模型与三线子集对照已完成（0.6.5）；全模型数据搬运另计，见第 1、8 项 |
| 3 | 8 个开关 `Sw1`..`Sw8` | **已覆盖的机制**：短线路可当小阻抗支路；逐相 `Switch::open_phase` 与开相传播有单测（IEEE 13 的 `603/604/605/606/607` 已用开相开关表达） | 逐个映射：`Sw1`..`Sw6` 作常合短线路；`Sw7`/`Sw8` 按官方口径保留备用母线或置开（并说明与 `300_OPEN`/`94_OPEN` 电压口径一致）；基线里两条常开开关是「短线路接到备用母线」，不是 `open` 元件 | 低：约 0.5 人日 |
| 4 | 调压器（7 台调节器 + 7 个 `RegControl`，4 组 bank） | **部分**：固定档位 / 逐相变比 E1（IEEE 13 reg 两组 32 相 PASS）；LDC 控制律 E2（真实剖面停位 a=+8/b=+5/c=+7、9 次求解）；第五组对照是 `KNOWN-DIFFERENCE`（2 档 / 1.239e-2 p.u.，回归上界，不作通过证据） | 官方 123 的 7 台调节器（`reg1a` 3 相 5000 kVA 4.16/4.16、`reg2a..reg4c` 单相 2000 kVA 2.402/2.402，`XHL=.01`、`%LoadLoss=.00001`）与 7 个 `RegControl` 的 ldb 参数（`vreg/band/ptratio/ctprim/R/X`）映射；控制动态两侧同口径有一个已知环境障碍：本机 `opendssdirect` 0.9.4 **静默拒绝 `controlmode=on`**（IEEE 13 台账与 123 基线都记录），只能 `controlmode=off` 或 `static` 后对照固定/静态停位；真秒级动态属 M2 | 中：约 2–3 人日建模 + 1–2 人日对照（控制动态另算 M2）。**0.6.7 已载入 7/7（4 条合并支路）；0.6.9 已实现 RegControl 闭环 7/7（dist/regcontrol.mbt，7 抽头与 OpenDSS static 逐项一致 `6/0/2/0/10/4/6`）** |
| 5 | `XFM1`（150 kVA，Δ-Δ，4.16/0.48 kV，XHL 2.72%，`%r=0.635×2`） | **部分**：跨基准 `ZoneBase`、`TxNameplate::from_windings`、`TxSpec::from_nameplate` 与相移已有 E1（IEEE 13 xfm1 星形 / 三角 / 逐绕组 %R 不等三个变体，35 相 PASS，634 物理读数 3 相）；但那是**星形等值支路**口径，官方 13 的 xfm1 是 wye-wye，123 的 `XFM1` 是 **Δ-Δ** | Δ-Δ 接线组（线电压驱动、零序阻断）与三线制下 `XFM1` 的建模；漏抗 0.48 kV 侧基准归算（`V_B2=4.16`? 不，侧基准 0.48 kV 与 4.16 kV 两个电压区，容量 150 kVA 自身基准归算到 5000 kVA 网络基准乘 33.33） | 中–高：约 3–5 人日（接线 / 零序表达 + 单测 + 对照）。**0.6.9 已实现 Δ-Δ 相量映射/零序阻断 1/1（`zero_sequence_blocked`，星形等值 0/1）** |
| 6 | 4 组并联电容 | **支持**：`DistNode` 逐相对地 `y_shunt`，IEEE 13 cap1/cap2 已入解算并与 OpenDSS 对照 PASS（§3.1） | `C83`（三相对称 600 kvar@4.16 kV）、`C88a`/`C90b`/`C92c`（单相 50 kvar@2.402 kV）按母线相映射 | 低：约 0.5 人日 |
| 7 | 91 条负荷（89 单相 + 2 三相；84 Wye + 7 Delta；Model 1/2/5） | **部分**：恒功率星形 `load` 与三角 `s_delta` 有 E1（IEEE 13 基线 / 三角变体）；ZIP 于 0.6.14 取得外部 E1（SCOPE §3 第 16 项：IEEE 13 官方 ZIP 剖面 32 相 max |dV| 3.476e-5 p.u.@611.3 ≤3.0e-4） | 91 条负荷逐条映射（1/2 相节点、Wye/Delta、Model）；官方 `Model=2` 17 条与 `Model=5` 15 条是电压敏感（ZIP）负荷——要照原样解必须先补 M6（ZIP 的外部对照）；若不补 M6，只能两侧统一展平为恒功率（model=1）并明确写进对照口径，**不得**把展平后的结果说成「按官方 model 求解」 | 中–高：约 2–3 人日映射 + M6 约 2–4 人日。**0.6.7 已逐条映射 91/91；0.6.8 按 opendssdirect 报告的 Model（官方 91 条 ZipV 全零）接入 Model=2 17 + Model=5 15 共 32/32，Model=1 59 恒功率** |
| 8 | 132 母线拓扑与 4.16 kV 源 | **支持**：单源辐射前推回代、3×3 支路、根电压给定 | 132 母线（含 `300_OPEN`/`94_OPEN`）、118+8 支路、与官方同口径的源（`4.16 kV`、`pu=1.0`、短阻 1e-4 Ω 量级）；全量对照脚本与容差（不能直接把 1e-3 子集容差套到全模型，需重新定口径） | 中：约 1–2 人日；依赖上表其余条目。**0.6.7 已载入 132 母线拓扑；0.6.8 已接入源串联阻抗 1/1（R1/X1/R0/X0 序→相折算，根母线 150 不再理想 1.0）** |
| 9 | 四线制中性线（M1 的原始关键词） | **第 1 段内核已交付**（`Z4`/`Quad`/`FwNet`、`sweep4`、`sequence.mbt`）；① 显式四线制参考 3 母线 × 4 导体 PASS（max \|dV\| 2.864e-05、max \|dI\| 1.262e-04 p.u.，tol 3e-4） | 官方 123 模型**本身是三线**（`nphases=4`/`phases=4` 全文 0 次），没有中性导体可对照；四线制的 ① 只能另建算例（已建）。全模型 123 不提供四线制参考，不能拿三线 123 冒充四线制 | 不在 M1b 范围；口径见证据 README |

## 3. 为什么走路线 A，不走路线 B

- **路线 A（已做）**：官方节点子集 `{150, 150r, 149, 1}` — 用官方 `reg1a`、`sw1`、
  `l115`、`S1a` 四个官方元件，两侧都禁用其余 `line/load/transformer/capacitor/regcontrol`；
  同一份官方三线数据、同一组方程，得到 ②③ 的 E1：
  max \|dV\| `7.919e-07 p.u.`、max \|dI\| `7.091e-07 p.u.`、max \|dI0\| `2.363e-07 p.u.`、
  max \|dVUF\| `2.586e-05` 百分点（cmatrix ON，容差 `1e-3`），`check_ieee123_subset.py` exit 0 PASS
  （0.6.5 接入 CMatrix 3×3 后；cmatrix OFF 同模式为 `7.920e-07` / `7.089e-07` / `2.363e-07` /
  `2.586e-05`，接入前 0.6.4 无充电为 `7.910e-07` / `1.967e-06` / `2.063e-07` / `2.586e-05`，
  ON/OFF 四组与前后变化见 `docs/evidence/2026-12-17-ieee123-cmatrix-solver/README.md`；
  0.6.4 修复 `sw1` 放大 1000 倍 bug 见 `docs/evidence/2026-12-17-ieee123-cmatrix/README.md`）。
  它把「官方三线模型的两侧表达」与「②③ 的量测口径（I0/VUF）」立住，不改求解器。
- **路线 B（不做）**：上表逐项合计约 **10–18 人日**，并且真实卡点不止数据搬运：
  ①相间充电 C 矩阵已在 0.6.5 接入（子集 ON/OFF PASS），但全模型 118 线码线路映射与全量对照仍未做；②`XFM1` 是 Δ-Δ，比 13 的 wye-wye 多一层接线/零序；
  ③91 条负荷里 32 条是 Model=2/5，不同口径直接改参考解，要先把 M6（ZIP 外部证据）补上（2026-12-31 0.6.14 已关闭：IEEE 13 官方 ZIP 剖面 32 相 max |dV| 3.476e-5 p.u.@611.3 ≤3.0e-4，SCOPE §3 第 16 项）；
  ④`controlmode=on` 在本机 `opendssdirect` 0.9.4 被静默拒绝，控制动态对照受环境限制；
  ⑤官方 123 没有中性导体，**不能**作为四线制证据。任何「只搬数据不动模型」的说法都会
  把已知差异藏进容差里，本轮不放宽容差、不这么做。
- 2026-12-18（0.6.7）起：**M1a 完成；M1b 阶段 1 已载入并自洽求解，阶段 2 对照未达**（未达 0.5%，M1b 未完成）。全模型已通过 `scripts/ieee123_full_loader.py` 从官方 DSS 载入 132 母线 / 126 line 元件（118 线码 + 8 开关）/ 8 变压器（7 调节器 + XFM1）/ 7 RegControl / 91 负荷 / 4 电容，MoonBit 12 迭代（solver max |dV| 7.079e-11 p.u.）、max |I0| 63.460822 A@l115、VUF max 1.292173%@300；OpenDSS 参考 3 迭代 56.388417 A@l115 / 1.143379%@300；趋势 max |dV| 2.089094e-2 p.u.@610.1、max |dI| 5.017342e-2 p.u.@l115.1、VUF 差 1.487944e-1 pp@300。**部分接入**：RegControl 闭环 0/7、Model=2 17 + Model=5 15 按额定 S 恒功率（ZIP 0/32）、XFM1 星形等值（Δ-Δ 0/1）、源串联阻抗 0/1；阶段 2 的 0.5% 对照、M6 ZIP 证据与上述未接入项仍未完成。2026-12-19（0.6.9）起：XFM1 Δ-Δ 1/1 与 RegControl 7/7 闭环已接入，两侧同口径 OpenDSS `controlmode=static` 下 max |dV| `5.486210e-06 p.u.@83.1`（≤5e-3 达标）、max |dI| `2.412898e-05 p.u.@l115.3`、VUF 差 `1.555525e-04 百分点@300`，7 个最终抽头 `6/0/2/0/10/4/6` 与 OpenDSS 逐项一致；**M1b 达标，M1 完成并移入 SCOPE §3 第 14 项**；证据 `docs/evidence/2026-12-19-xfm1-regcontrol/`。剩余限制：真秒级 `Delay`/`TapDelay` 时序（M2），官方 123 仍为三线模型（不是四线制）。2026-12-31（0.6.14）M6 已关闭：IEEE 13 官方 ZIP 剖面（646/652 model=2、692/611 model=5）32 相 max |dV| 3.476e-5 p.u.@611.3 ≤3.0e-4，证据 `docs/evidence/2026-12-31-ieee13-zip-m6/`。
- 2026-12-18（0.6.8）起：**M1b 阶段 2 第一块 ZIP 32/32 + 源阻抗 1/1 已接入，趋势差值缩小但仍在 0.5% 之外，M1b 未完成**。系数与 R1/X1 逐项取自 opendssdirect；`S(V)=S0·(a0+a1·|V|/v0+a2·(|V|/v0)²)`（Delta `v0=kV/kvbase_ln≈1.732`）；源 `Z_base=4.16²/5=3.46112 Ω`、`z0=z1=z2=j2.889238e-5 p.u.`、`V_150=E_source−Z_source·I_source`；`tol=1e-10` 未改，MoonBit 10 迭代（solver max |dV| 5.890828e-11 p.u.）、max |I0| 58.269580 A@l115、VUF max 1.191434%@300（OpenDSS 3 迭代 56.388417 A@l115 / 1.143379%@300）；根母线 150 三相 0.999989617/0.999993881/0.999992803；趋势 max |dV| 1.695597e-2 p.u.@610.1、max |dI| 9.739914e-3 p.u.@l115.1、VUF 差 4.919258e-2 pp@95（0.6.7：2.089094e-2 / 5.017342e-2 / 1.487944e-1）。**剩余部分接入**：RegControl 闭环 0/7、XFM1 Δ-Δ 0/1（本轮不碰）；证据 `docs/evidence/2026-12-18-ieee123-zip-source/`。

## 4. 相关文件

- 官方模型与来源：`cases/ieee123/`（四份 DSS + README，来源 `tshort/OpenDSS`
  `Distrib/IEEETestCases/123Bus/` @ `f5ed1d8`，2017-11-06，BSD-3-Clause）。
- 阶段 1 基线：`scripts/check_ieee123_opendss.py` →
  `docs/evidence/2026-12-16-ieee123-baseline/01_opendss_baseline.txt`；
  实测 `converged=True`、`iterations=3`、132 母线（71 个三相）、126 线路（67 个三相）、
  `max |I0| = 56.388417 A @ l115`、`VUF max = 1.143379 % @ 300`（`controlmode=off`，
  本机 opendssdirect 0.9.4 静默拒绝 `controlmode=on`，调节器停默认档）。
- 阶段 2 路线 A：`scripts/check_ieee123_subset.py`、
  `scripts/gen_ieee123_subset.py` → `dist/ieee123_subset.mbt`、
  `examples/ieee123_subset_demo/` → `docs/evidence/2026-12-16-ieee123-baseline/subset.json`
  与证据目录 README（命令、容差依据、逐项数字、口径铁律都写在那里）。
- 阶段 2 路线 A 第二组（2026-12-16，单负荷不平衡子集）：`scripts/check_ieee123_imbalance.py`、
  `scripts/gen_ieee123_imbalance.py` → `dist/ieee123_imbalance.mbt`、
  `examples/ieee123_imbalance_demo/` → `docs/evidence/2026-12-16-ieee123-imbalance/`
  （单相 spot load `S66c`，18 官方母线 / 17 官方支路；`VUF` 最大 `0.326454 % @66`，两侧差
  `3.272e-05` 百分点；容差 `1e-3` 未变）——保留为对照算例。
- 阶段 2 路线 A 第三组（2026-12-16，多负荷不平衡子集）：`scripts/check_ieee123_imbalance_multi.py`、
  `scripts/gen_ieee123_imbalance_multi.py` → `dist/ieee123_imbalance_multi.mbt`、
  `examples/ieee123_imbalance_multi_demo/` → `docs/evidence/2026-12-16-ieee123-imbalance-multi/`
  （同相位 phase 1 全部 9 条合格官方单相负荷，25 官方母线 / 24 官方支路；`VUF` 最大
  `0.433761 % @51`，两侧差 `1.516e-04` 百分点（0.6.5 默认充电）；容差 `1e-3` 未变）——规则内实测上限，仍低于
  `0.5 %` 目标：跨相位加满 15 条合格负荷反而降到 `0.341140 % @63`（负序抵消），其余 74 条
  官方单相负荷被排除（Delta 7 / Model=2或5 24 / 单相上游链或单相母线 43）；继续提高只能
  改选型规则或进 M1b 全模型（全模型 `1.143379 % @300`）。
- 验证记录：`docs/VERIFICATION.md` §3.1.4 / §3.1.5 / §3.1.7 / §3.1.8 / §3.1.9 / §3.1.10 / §3.1.11 / §3.1.12 / §5 / §6（2026-12-19 全量重跑）。
- 全模型 M1b 阶段 1（2026-12-18，0.6.7）：`scripts/ieee123_full_loader.py` + `gen_ieee123_full.py` → `dist/ieee123_full.mbt`；`scripts/check_ieee123_full.py` → `docs/evidence/2026-12-18-ieee123-full-load/`（`baseline.json`、`opendss_elements.json`、`README.md`）；部分接入计数见 `baseline.json` 的 `partial`。
- 全模型 M1b 达标 XFM1 Δ-Δ + RegControl 7/7（2026-12-19，0.6.9）：`dist/model.mbt` / `dist/txshift.mbt`（`zero_sequence_blocked` / `zero_sequence_block`）、`dist/regcontrol.mbt`（`RegControlSpec` / `run_regcontrol`）、`dist/network_io.mbt`（可选 `zero_seq_blocked`）；`scripts/ieee123_full_loader.py` + `gen_ieee123_full.py` 生成 `ieee123_full_regcontrol_specs()` 与 `case_ieee123_full_regulated`；`scripts/check_ieee123_full.py` 两侧 `controlmode=static`，写 `previous_0_6_8`；证据 `docs/evidence/2026-12-19-xfm1-regcontrol/`。
- 全模型 M1b 阶段 2 第一块 ZIP + 源阻抗（2026-12-18，0.6.8）：`dist/model.mbt`（`LoadZip` / `source_z`）、`dist/zip.mbt`、`dist/delta.mbt`、`dist/sweep.mbt`、`dist/charging.mbt`；`scripts/ieee123_full_loader.py`（Model/ZipV 系数、`v0_pu`、源序→相阻抗）与 `gen_ieee123_full.py` 重新生成 `dist/ieee123_full.mbt`；证据 `docs/evidence/2026-12-18-ieee123-zip-source/`（`baseline.json` 含 `previous_0_6_7`，`opendss_elements.json`，`README.md`）。
- 线路矩阵 cmatrix 独立对照与 0.5% 缺口归因（2026-12-17，0.6.4）：`scripts/audit_ieee123_cmatrix.py` →
  `docs/evidence/2026-12-17-ieee123-cmatrix/`（126 条线路 R/X/C 导出；`dist/` 26 条 / 246 元素修复后
  最大差 `4.992e-13 p.u.`；平衡子集生成器 `sw1` 放大 1000 倍 bug 已修；归因为 OpenDSS 敏感度估算，
  主因其余 82 条负荷 + 拓扑约 94%，M1b 当时未做）。
- 相间充电 CMatrix 3×3 接入求解器（2026-12-17，0.6.5）：`dist/model.mbt`（`Y3` / `DistNode.y_shunt_matrix`）、
  `dist/charging.mbt`（`with_line_charging_matrix`）、`dist/sweep.mbt`（`I_shunt = Y_diag·V + Y3·V`）、
  `scripts/gen_ieee123_*.py` 写入 p.u. 导纳、`dist/charging_matrix_test.mbt` 5 条回归；
  平衡子集与多负荷不平衡子集 OpenDSS/本库 cmatrix ON/OFF 四组 PASS（tol 1e-3 未改），
  证据 `docs/evidence/2026-12-17-ieee123-cmatrix-solver/`。仍只是官方节点子集，M1b 全模型当时未做（0.6.7 阶段 1、0.6.8 ZIP+源阻抗、0.6.9 XFM1 Δ-Δ + RegControl 7/7 达标：max |dV| 5.486210e-06 p.u.@83.1 ≤5e-3）。
- 范围与状态：`docs/SCOPE.md` §5 M1（M1a / M1b 拆分与四条验收原文）。
