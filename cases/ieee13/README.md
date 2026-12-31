# IEEE 13 节点串联模型对照剖面

本目录不是完整 IEEE 13 Node Test Feeder 的替代实现，而是为当前三线制、恒功率、辐射网内核建立的可等价复现剖面。

数据来源：OpenDSS `Distrib/IEEETestCases/13Bus/IEEE13Nodeckt.dss`，上游仓库 `tshort/OpenDSS`，提取日期 2026-11-30。原始文件说明其线路矩阵在 2011 年校正，`mtx606` 在 2016 年更新。

保留内容：

- RG60 以下的辐射线路拓扑；
- mtx601～mtx607 的串联阻抗矩阵和官方线路长度；
- 单相、两相、三相线路的相别；
- 670、645、675、611、652 的接地星形负荷；
- 671、646、692 的总有功和无功功率；
- 两组并联电容：cap1（675，三相 600 kvar @4.16 kV）、cap2（611.3，单相 c 相 100 kvar @2.4 kV），两侧同口径纳入。

为保证 OpenDSS 与 MoonBit 使用完全相同的方程，明确作出以下变换：

- 根节点设为 RG60，旁路上级变压器和三台调压器；
- 排除 633～634 变压器及 634 低压负荷（仅本基线与三角 / 调压器变体；xfm1 变体剖面已启用，见下）；
- 671、646、692 的三角形负荷改为保持总功率不变的平衡星形负荷（仅本星形基线剖面；三角接法见下节变体剖面）；
- 所有负荷统一为恒功率模型；
- 将 OpenDSS 的 `Vminpu` 设为 0，禁止低电压时自动退回阻抗模型；
- 两组并联电容按逐相电纳入解；线路对地电容（mtx606/607 CMatrix）仍排除；
- 电源近似为理想电压源。

电容 p.u. 换算：5 MVA 三相基准、每相基准 1666.7 kVA，额定电压等于基准电压，
故 `B_pu = Qcφ / S_Bφ`：cap1 每相 200 kvar → j0.120（三相）；cap2 c 相
100 kvar → j0.060。

因此该星形基线剖面验证的是多相线路矩阵、相别映射、不平衡恒功率负荷、并联电容无功
补偿和深层辐射拓扑；调压器与线路对地电容不在本剖面验证范围内（三角接法、固定档位
调压器与低压跨基准变压器由下方各变体剖面单独覆盖）。

## 三角接法变体剖面

与星形基线剖面同拓扑、同线路、同电容，仅把官方三角负荷按 `conn=delta` 接入：

- 671：三相三角，4.16 kV，1155 kW / 660 kvar，每支路 385+j220 kVA；
- 646：b-c 两相支路，230+j132 kVA；
- 692：c-a 两相支路，170+j151 kVA。

MoonBit 侧对应 `case_ieee13_delta_profile()`，支路功率经 `s_delta` 按线电压求
支路电流、再差流换算为线注入；OpenDSS 侧参考 DSS 为本目录
`IEEE13-series-delta.dss`。对照脚本 `scripts/check_ieee13_delta_opendss.py`
同口径比较 32 个带电相：本机最大模长误差 `3.027e-5 p.u.`、最大相角误差
`6.277e-4°`（容差 3.0e-4 p.u. / 0.02°）；启用前 / 启用后逐相模长与相角对照表
见 `docs/VERIFICATION.md` §3.1.1。

变体剖面边界：调压器控制器与线路对地电容两侧仍旁路；该三角变体剖面本身仍把
646 model2、692 model5 按恒功率（model=1）展平（官方 ZIP 变体剖面见下节）；
该对照不覆盖完整官方馈线。633→634 跨基准变压器由下方 xfm1 变体剖面单独覆盖。

## 官方 ZIP 变体剖面

在三角变体拓扑上新增独立剖面，不改星形 / 三角既有剖面与输入：按同目录
`IEEE13-official.dss` 把官方 model=2 / model=5 的四条负荷按 ZIP 静特性接入：

- 646（delta b-c，230/132 kVA）：model=2 恒阻抗 → 节点级 `LoadZip(0,0,1,v0=√3)`；
- 692（delta c-a，170/151 kVA）：model=5 恒电流 → `LoadZip(0,1,0,v0=√3)`；
- 611（wye c 相，170/80 kVA）：model=5 恒电流 → `LoadZip(0,1,0,v0=2.4/(4.16/√3))`；
- 652（wye a 相，128/86 kVA）：model=2 恒阻抗 → `LoadZip(0,0,1,v0=2.4/(4.16/√3))`。

三角支路电压基准为线电压 4.16 kV（p.u. 相电压基准 4.16/√3 kV），故 v0=√3；
星形单相额定相电压 2.4 kV 对应 v0≈0.99926。其余负荷保持 model=1 恒功率。
MoonBit 侧 `case_ieee13_zip_profile()`，demo `examples/ieee13_zip_demo`；
OpenDSS 侧参考 DSS `IEEE13-series-zip.dss`；对照脚本
`scripts/check_ieee13_zip_opendss.py` 先回读 OpenDSS 负荷 model/kV/kW/kvar 逐项核对，
再以 SCOPE M6 判据（逐相电压 ≤3.0e-4 p.u.）比较 32 个带电相：本机最大模长误差
`3.476e-5 p.u.@611.3`（相角 7.522e-4° 仅作信息），**PASS**；ZIP 相对展平三角剖面的
效果两侧分别 `4.318e-3` / `4.314e-3 p.u.@611.3`（下限 1e-5 p.u. 防空过）。
见 `docs/VERIFICATION.md` §3.1.14 与 `docs/evidence/2026-12-31-ieee13-zip-m6/`。
边界：调压器控制器与线路对地电容仍旁路；沿用简化剖面的三线制与拓扑，
不覆盖完整官方馈线。

## 固定档位调压器变体剖面

在星形 / 三角两种负荷口径之外，各补一条带固定档位调节器的变体：源母线移到 650，
三台单相调节器 reg1/2/3（650.x→rg60.x，2.4 kV、1666 kVA、XHL=0.01、
%LoadLoss=0.01）在 MoonBit 侧合并为一条三相同变比支路，两侧 tap 固定 1.0、
不挂 RegControl。

- MoonBit 侧：`case_ieee13_reg_profile(tap)`（星形 + 调压器）、
  `case_ieee13_delta_reg_profile(tap)`（三角 + 调压器）；对应 demo
  `examples/ieee13_reg_demo`、`examples/ieee13_delta_reg_demo`。
- OpenDSS 侧参考 DSS：`IEEE13-series-reg.dss`、`IEEE13-delta-reg.dss`。
- 对照脚本 `scripts/check_ieee13_reg_opendss.py` 各比较 32 个带电相：
  星形 + 调压器最大模长误差 `4.050e-5 p.u.`、相角 `7.930e-4°`；
  三角 + 调压器最大模长误差 `3.046e-5 p.u.`、相角 `6.320e-4°`
  （容差 3.0e-4 p.u. / 0.02°）。

边界：本层只建模固定档位；闭环 LDC 控制律（PT/CT 变比、R/X 线路压降补偿、
分相独立停位）仍未接入。三台单相调节器在固定档位下电气等价为一条三相支路，
分相独立停位属后续控制律层缺口。

## 同馈线 RegControl 变体（M8）

`IEEE13-series-regcontrol.dss` 与上面的固定档位变体 `IEEE13-series-reg.dss` 同一张网，
只新增三行台账参数 `RegControl`（`VReg=122 Band=2 PTRatio=20 CTPrim=700 R=3 X=9`）
与 `controlmode=static` 控制块（差异见 `docs/evidence/2026-12-31-m8-samefeeder/variant_diff_vs_series_reg.txt`）：
源在 650、xfm1 与 634 负荷旁路、671/692 三角负荷等总功率展平为星形、646 不挂负荷、
线路对地电容不投。对照脚本 `scripts/check_ieee13_regcontrol_samefeeder_opendss.py`
两侧同口径重跑（OpenDSS 同馈线 RegControl vs MoonBit `case_ieee13_reg_profile(1.0)`
的 LDC 分相闭环）：停位 `8/5/7` 两侧一致（0 档差），受控母线 rg60 max
`|dV| = 9.251e-06 p.u.` ≤ `3.0e-4 p.u.`，MoonBit 3 相全部入带、9 次求解；
**M8 达标关闭**（`docs/SCOPE.md` §3 第 18 项、`docs/VERIFICATION.md` §3.6.3）。
旧全馈线对照（`IEEE13-official.dss`，§3.6）仍为 `KNOWN-DIFFERENCE`，判定与数字不改。

## xfm1 跨基准变体剖面

在星形 / 三角两种负荷口径之外，各补一条启用 633→634 变压器与 634 低压负荷的变体，
共 14 母线 13 支路。xfm1 铭牌逐字取自官方台账：

```
New Transformer.xfm1 phases=3 windings=2
~ buses=[633, 634] conns=[wye, wye] kVs=[4.16, 0.48] kVAs=[500, 500]
~ XHL=2.0 %Rs=[0.55, 0.55] taps=[1, 1]
```

`%Rs` 是**逐绕组**值（各 0.55%），串联总电阻 **1.1%**；`XHL=2.0` 是高低压总漏抗。
634 三相星形负荷 160/110、120/90、120/90 kW/kvar @0.277 kV LN。

两个电压区各自声明基准：原边 4.16 kV、副边 0.48 kV，共用 5000 kVA 三相容量基准
（每相 1666.7 kVA）。DSS 侧 `Set VoltageBases=[4.16, 0.48]`，634 的
`Bus.puVmagAngle` 天然落在 0.48 kV 基准上；MoonBit 侧用 `ZoneBase` 同口径声明，
两侧不做任何再标定。由此推导（而非手算）：

- k = (V_B1/V_B2)·(V2_nom/V1_nom)/tap = (4.16/0.48)·(0.48/4.16)/1 = 1；
- z_nom = 0.011+j0.020 p.u.（500 kVA 自身基准）→ 乘 S_B/S_tx = 10 →
  0.11+j0.20 p.u.（网络基准）；
- 634 负荷每相 1666.7 kVA 基准下 a 相 0.0960+j0.0660、b/c 相 0.0720+j0.0540 p.u.。
  恒功率负荷的 S_pu 只与容量基准有关、与电压基准无关，故不需额外折算；低压侧
  电流由 I=conj(S/V) 自动落在副边电流基准 6014.065 A 上。

- MoonBit 侧：`case_ieee13_xfm1_profile()`、`case_ieee13_xfm1_delta_profile()`；
  对应 demo `examples/ieee13_xfm1_demo`、`examples/ieee13_xfm1_delta_demo`。
- OpenDSS 侧参考 DSS：`IEEE13-series-xfm1.dss`、`IEEE13-series-xfm1-delta.dss`。
- 对照脚本 `scripts/check_ieee13_xfm1_opendss.py` 一条命令跑两个变体，各比较
  35 个带电相：星形最大模长误差 `4.734e-5 p.u.`、相角 `1.020e-3°`；三角
  `3.395e-5 p.u.`、`7.148e-4°`（容差 3.0e-4 p.u. / 0.02°）。另核对 634 三相
  kV LN 物理读数（两侧分别用 `ZoneBase::phase_voltage_kv()` 与 `Bus.kVBase()`
  换算，不写死 0.277 常数），最大误差 `6.719e-6` / `4.714e-6 kV`（容差 3.0e-5 kV）。

边界：调压器 RegControl（LDC）与线路对地电容仍旁路；绕组间漏阻抗差异不建模
（三相对角展开）；上游 `sub` 变压器与 Δ/Y 组别相移仍以理想电压源旁路。
口径与推导见 `docs/VERIFICATION.md` §3.1.2。

## 线路对地电容变体

在星形基线剖面上只启用 mtx606 / mtx607 的对地电容，其余（拓扑、阻抗、负荷、两组
并联电容、旁路的调压器与 633→634 变压器）完全不动：

- mtx606 `cmatrix=(383.948 | 0 383.948 | 0 0 383.948)`（每相 nF/mi），692→675，500 ft；
- mtx607 `c1=236 c0=236`（单相 a，nF/mi），684→652，800 ft。

两个数逐字取自同目录 `IEEE13-official.dss`；601/602/603/604/605 在该台账里没有
CMatrix 字段，保持不设。MoonBit 侧 `case_ieee13_series_profile_charged()` 用
`dist/charging.mbt` 把每条支路的每相电纳折半并入两端母线的并联导纳（pi 模型），
对照脚本 `scripts/check_ieee13_charging_opendss.py` 比的是**开启减关闭的逐相电压
增量**：增量只有 1.8e-5 p.u.，比星形基线本身 4.0e-5 p.u. 的建模差还小，比绝对值
分辨不出模型。本机最大增量 `1.823e-5 p.u.`（652.1），两侧增量差 `3.695e-9 p.u.`
（容差 2.0e-7）。口径与实测见 `docs/VERIFICATION.md` §3.1.3。

## xfm1 逐绕组 %R 不等变体

`IEEE13-series-xfm1-asym.dss` 与 `IEEE13-series-xfm1.dss` 只差铭牌一行：
`%Rs=[0.55, 0.85]`（串联总 %R=1.4），XHL 仍 2.0。存在的理由是官方铭牌两个绕组恰好
都是 0.55%，等值铭牌区分不了「逐绕组求和」与「只取一个绕组」；不等值铭牌让这条
口径变成可证伪的断言。MoonBit 侧 `case_ieee13_xfm1_asym_profile()`，脚本由
`check_ieee13_xfm1_opendss.py` 的第三个变体覆盖：35 个带电相最大模长 `4.745e-5 p.u.`、
相角 `1.023e-3°`，634 物理读数 `6.802e-6 kV LN`。

已实测的边界（§3.1.3）：OpenDSS 侧 2 绕组变压器的结果只由串联总量决定，
`%Rs=[0.55,0.55]`、`[1.1,0.0]`、`[0.0,1.1]` 逐位相同，逐绕组 kVA 不同
（`kVAs=[500,250]`）也不改变结果。因此本库按总量建模既不多也不少。

## 官方完整参考算例（OpenDSS 侧台账）

同目录 `IEEE13-official.dss` 按 EPRI OpenDSS 官方 `IEEE13Nodeckt.dss` 命令文本
重建，含三台单相调压器与 RegControl（LDC）、两组并联电容、671/646/692 三角
负荷、633→634 多基准变压器及全部官方负荷与线路定义。`scripts/dump_ieee13_official.py`
编译求解后导出逐母线逐相模长 / 相角快照，存于 `IEEE13-official.snapshot.txt`。

该参考算例只作参数台账与 OpenDSS 侧快照，**不与上面的 MoonBit 剖面对照**：
四类元件在当前内核的缺口层级与官方参数逐项记录在 `docs/VERIFICATION.md` §6.1；
并联电容、三角负荷方程与跨基准变压器均已入解算并在对应变体剖面启用、对照通过，
调压器控制律（按控制拍离散）与分相独立闭环已实现并对照（停位 a=+8 / b=+5 / c=+7，
§3.5；OpenDSS RegControl 停 +9/+6/+9，§3.6）；完整官方馈线本身仍不与简化剖面对照，
未执行项不以星形等效或固定变比冒充。
