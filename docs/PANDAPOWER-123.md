# 为什么 IEEE 123 的第二参照只能是 OpenDSS（pandapower 表达能力说明）

本文件记录 0.6.10 对「旗舰算例第二参照」的取舍：保持 IEEE 123 全模型只与 OpenDSS
对照，不把 pandapower 硬塞成 123 的第二个参考实现，也不缩小算例或改用子集冒充。
已有 pandapower 对照仍按原口径保留：IEEE 33 为同输入同解第一层，IEEE 13 星形剖面为
有书面归因的已知差异第二层。容差未放宽、既有 `KNOWN-DIFFERENCE` 未改。

## 1. 已有 pandapower 对照（不包含 123）

| 算例 | 层口径 | 脚本 | 本机结果 |
|---|---|---|---|
| IEEE 33（Baran & Wu） | 第一层：同输入同解 | `scripts/check_ieee33_pandapower.py` | 逐母线最大差 `2.247e-9 p.u.`，网损差 `9.486e-9 MW`（`docs/SCOPE.md` §4、`docs/VERIFICATION.md` §3.7） |
| CIGRE MV / Kerber | 第一层：同输入同解 | `dist/cigre_mv_test.mbt`、`dist/kerber_test.mbt` | 逐母线最大差 `1.406e-8` / `8.943e-10 p.u.`（`docs/SCOPE.md` §4） |
| IEEE 13 星形剖面 | 第二层：表达能力不同 | `scripts/check_ieee13_pandapower.py` | 对齐序阻抗后 `1.236e-2 p.u. / 0.548°`，仍超 OpenDSS 口径，判 `KNOWN-DIFFERENCE`（`docs/VERIFICATION.md` §3.2、§6.2） |

## 2. IEEE 123 全模型需要而 pandapower 3.5.6 配电网潮流不具备的表达能力

以下逐项来自 `cases/ieee123/IEEE123Master.dss`、`IEEE123Regulators.DSS`、`IEEE123Loads.DSS`
与 `scripts/ieee123_full_loader.py` 的实际元件清单（132 母线 / 126 line 元件含 8 个开关 /
8 台变压器含 7 台单相调节器 / 7 个 RegControl / 91 条负荷 / 4 组电容）。pandapower 侧是
本机 3.5.6（`pandapower.runpp`，平衡/序分量网络模型）的公开接口能力，不靠猜测。

| IEEE 123 所需元件 | 官方模型中的规模 | pandapower 侧能力与缺口 |
|---|---|---|
| 3×3 相阻抗线路（自阻抗不对称 + 相间互阻抗） | 118 条线码线路，`rmatrix`/`xmatrix` 为完整 3×3 | `net.line` 只有标量 `r_ohm_per_km`/`x_ohm_per_km`（正序）与标量 `r0_ohm_per_km`/`x0_ohm_per_km`，没有相矩阵；IEEE 13 已有实测：Z012 非对角项无处安放（mtx601 `|z12|/|z1|=11.6%`），即便序阻抗对齐仍留下 `1.236e-2 p.u.` 残差 |
| 3×3 相间充电电容矩阵（含互容） | 126 条线路 CMatrix 3×3，其中 118 条非零 | `c_nf_per_km` 是标量相对地电容，没有相间互容矩阵，无法表达 CMatrix 非对角项 |
| 单相 / 两相线路与逐相开断开关 | 126 line 元件含 8 个 `sw1..sw8`（含单相/两相开关）、多条单相分支 | `net.line` 固定三相（或等效正序），`net.switch` 是三相联动开关；没有逐相开断与缺相传播 |
| 单相/两相负荷（Wye 对地、Delta 线间）与逐相 ZIP（Model=1/2/5） | 91 条负荷：Wye 84 / Delta 7，89 条单相、2 条三相，Model 1 59 / 2 17 / 5 15 | `runpp` 是平衡三相网络；`const_z_percent`/`const_i_percent` 只作用于三相对称负荷，没有逐相线路/变压器模型上的单相负荷与逐相 ZIP 求解；所谓 `asymmetric_load` 也不能补上逐相线路矩阵与中性点/零序网络 |
| 中性点与零序通路（接地 Wye 变压器二次侧、单相负荷对地回流） | 变电站变压器 `sourcebus→150`（Δ-Y）+ XFM1（Δ-Δ，零序阻断） | pandapower 潮流没有显式中性线/零序网络，零序参数只在短路计算侧使用；无法给出 123 的逐相零序电压/电流 |
| 单相调节器组 + RegControl 闭环（PT/CT/R/X/Vreg/Band + LDC） | 7 台单相调节器（4 条支路）+ 7 个 RegControl，含首/次侧与 LDC | pandapower 变压器分接头是三相联动 `tap` 与 `DiscreteTapControl`/`ContinuousTapControl`，没有单相逐相调节器组，也没有 PT/CT/R/X/Vreg/Band 的线路压降补偿器语义且不能与逐相线路模型联动 |
| 跨电压基准的 Δ-Δ 变压器（零序阻断 + 序分量 30° 相移） | XFM1 4.16/0.48 kV，Δ-Δ | pandapower 有 `vector_group`/`shift_degree` 的正序变压器模型，但叠加在逐相线路/单相负荷上的零序阻断与序分量相移没有可用的相域表达 |
| 分相并联电容（4 组，含单相/两相投切） | 4 组电容（`c83`、`c88a`、`c90b`、`c92c`） | `net.shunt` 是三相对称恒定导纳，无分相 shunt；IEEE 13 已实测 cap2（611.3 单相 100 kvar）只能省略，用分相恒 Q 负荷近似反而更差（`1.809e-2 p.u.`） |
| 源端序阻抗串联（Vsource R1/X1/R0/X0 合成 3×3 相矩阵） | 根母线 150 上方 `Vsource` + 串联阻抗 | pandapower `ext_grid` 的短路容量/序阻抗用于故障与平衡等值，不能在同一相域不平衡潮流中给出 R0/X0 相矩阵折算后的逐相压降 |

结论：要拿 pandapower 当 IEEE 123 的第二个参考，必须先把 123 的相矩阵线路、逐相开关/
负荷、单相调节器 LDC 与零序通路「改写」成 pandapower 能表达的等值网络——那已经是另一套
算例（与原算例不再同输入同方程），而且会掩盖待验证的模型本身。因此 0.6.10 选择把 IEEE 123
的第二参照限定为 OpenDSS 同口径对照：
- 闭环静态口径：`controlmode=static`，max |dV| `5.486210e-06 p.u.@83.1`；
- 防御性固定档位口径：两侧 `controlmode=off`、仅补 XFM1 Δ-Δ、RegControl 旁路 tap=1，
  max |dV| `2.464782e-03 p.u.@114.1`；
两种口径下均 ≤ 5e-3 p.u. 达标（证据 `docs/evidence/2026-12-19-xfm1-regcontrol/` 与
`docs/evidence/2026-12-19-defensive-xfm1-off/`）。

## 3. 复现与边界

```sh
python scripts/check_ieee33_pandapower.py   # 第一层同解
python scripts/check_ieee13_pandapower.py   # 第二层已知差异（带归因上界）
python scripts/check_ieee123_full.py        # IEEE 123 全模型：两种口径与 OpenDSS 对照
python scripts/check_ieee34_opendss.py      # 第二算例 IEEE 34：OpenDSS 对照
```

- 本文件只说明「为什么不把 pandapower 当 123 第二参照」，不降低任何已有对照的判定：
  IEEE 13 的 `KNOWN-DIFFERENCE` 仍是已知差异、不是通过；IEEE 33 的第一层同解不能与
  IEEE 13 的第二层残差合并成一句「与 pandapower 一致」。
- OpenDSS 与 pandapower 是两套不同参考实现，不互相代偿；123 的 OpenDSS 结论不用于
  替代 IEEE 13 的 pandapower 归因，反之亦然。
