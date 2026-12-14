# 本期贡献与验证（moon-power-flow）

一页读完：这个项目本期做了什么、怎么验证、边界在哪。数字均为本机实测，随源码更新重记。

## 赛前基线

0.2.6 及以前的版本已经具备：三相不平衡前推回代、3×3 相耦合支路互阻抗、变压器复变比与相移、OLTC 调压、ZIP 负荷、缺相传播与中性点位移、逐相 N-1 开相扫描、网络模型 JSON 读写。这一层是"能算"，但缺三样评委真正会追问的东西：标准算例、权威工具对照、可复现的规模与内存口径。

## 本期新增（按公开能力列）

1. **标准算例**：IEEE 4（Y-Y 与固定 tap=1.05 两个工况）与 IEEE 13 简化剖面进入仓库，附 DSS 源与变换记录；IEEE 13 另存一份按 EPRI 原文重建的官方台账 `cases/ieee13/IEEE13-official.dss`，用于记录真实参数与缺口层级。
2. **权威工具对照**：OpenDSS（OpenDSSDirect 0.9.4）同输入、同容差对照脚本 9 条（`scripts/check_*`）：IEEE 4 模长、IEEE 4 tap 1.05 模长、IEEE 13 逐相模长、IEEE 13 逐相相角、IEEE 13 三角变体逐相模长与相角、固定档位调压器星形 / 三角两组、xfm1 跨基准三个变体（含 634 物理读数）、线路对地电容增量、OpenDSS RegControl 停位 vs 本库分相闭环。pandapower 另有两层口径，**只在 `docs/VERIFICATION.md` §3.0 定义一次**：IEEE 33 同输入同解（1e-8 量级以内），IEEE 13 是有书面归因的已知差异（1.236e-2 p.u. / 0.548°），未调容差、不当作第二实现证据。
3. **元件补强**：并联电容进入求解器（`y_shunt` + 回代每轮 `I_shunt = Y_shunt·V`）；三角（delta）接法负荷进入求解器（`dist/delta.mbt`，线电压求支路电流再差流换算为线注入），并在 IEEE 13 三角变体剖面接入、与 OpenDSS 同口径对照。
4. **可复现的规模口径**：`bench_wallclock`（4/13/100/1000 节点 × 20 轮，单调时钟中位/极值/均值）；`bench_memory` + 宿主侧采样脚本，单次峰值 RSS（`-HoldMs 500`：4/13/100/1000/5000 节点 6.621/6.637/6.645/6.824/11.754 MiB）与稳态驻留 RSS（`repeats=5000`）两个口径分列不混列；分配器累计分配量与分配次数无观测接口，属证据缺口。
5. **数据进出**：网络模型 CSV 输入、潮流结果 CSV 导出/回读（字段对齐结果 JSON，含引号单元格明确拒绝）、经拓扑校验的求解入口 `solve_validated`。

## 验证命令与实测数字

```
moon test --target all                      # native/js/wasm/wasm-gc 各 244/244（js 需先把 node 目录加入 PATH）
python scripts/check_ieee4_opendss.py       # 最大误差 1.077e-4 p.u.（容差 1.5e-4）
python scripts/check_ieee4_tap_opendss.py   # 最大误差 9.624e-5 p.u.（容差 2.0e-4）
python scripts/check_ieee13_opendss.py      # 32 相模长 4.028e-5 p.u.（容差 3.0e-4）
python scripts/check_ieee13_angles_opendss.py # 32 相相角 7.921e-4°（容差 0.02°）
python scripts/check_ieee13_delta_opendss.py # 32 相模长 3.027e-5 p.u.、相角 6.277e-4°（容差 3.0e-4 / 0.02°）
python scripts/check_ieee13_reg_opendss.py  # 固定档位调压器两组：模长 4.050e-5 / 3.046e-5 p.u.，相角 7.930e-4° / 6.320e-4°（容差 3.0e-4 / 0.02°）
```

耗时与内存的口径、采样方式与实测表在 `docs/VERIFICATION.md` §4.1–§4.4；每条对照的环境与最大误差见 §3.1。

## 未覆盖边界

- **调压器控制器**：PT/CT 变比与 R+jX 补偿折算、分相独立闭环、真实 IEEE 13 剖面停位（a=+8 / b=+5 / c=+7，9 次求解）与 OpenDSS RegControl 停位对照（+9/+6/+9，最大差 2 档，判定 `KNOWN-DIFFERENCE`、非通过性证据，§3.6）均已落地（`dist/ldc.mbt`、`dist/ldc_loop.mbt`、`examples/ieee13_ldc_demo`）。延时 / 最小动作间隔 / 双向（逆调压）判据已按**控制拍**离散建模（`delay_ticks` / `min_interval_ticks` / `with_reverse`）：IEEE 13 台账参数加延时 2 拍 / 间隔 2 拍后停位不变、求解 9 → 25，属离散化近似而非逐拍精确复现；真秒级时序与分接头机械约束未建模。另：OpenDSS 的 `RegControls` 对象不暴露 CT rating 字段，补偿标尺 k 由停位反推（区间 4.28–6.85，`scripts/derive_regcontrol_ct_scale.py`），属推导而非直读。现有 `dist/oltc.mbt` 仍是一台三相共用一个整数档位。
- **跨基准变压器**：633→634 的 4.16/0.48 kV 多基准变比已启用——`ZoneBase` 声明两侧电压区、`TxNameplate` 录入铭牌、`TxSpec::from_nameplate` 推导 k 与归算 z，两个 xfm1 剖面与 OpenDSS 同口径对照通过。2026-12-11 补齐两处：结果 JSON 可带 provenance（`dist/provenance.mbt`，缺来源即 Err）；逐绕组 `%Rs` 不等变体（`%Rs=[0.55,0.85]`）另做对照。“绕组间漏阻抗差异不建模”这条缺口经 OpenDSS 实测撤销：2 绕组变压器的结果只由串联总量决定，拆分位置与逐绕组 kVA 基准都不改变结果。
- **IEEE 13 三角负荷**：模型层方程与三角变体剖面已启用，并通过 OpenDSS 三角变体同口径对照；星形基线剖面仍把 671/646/692 记为等总功率星形等效，作为对照基准保留。剩余子缺口：646 model2、692 model5 的电压敏感负荷特性未建模（两侧统一按恒功率 model=1 展平）。`s_delta` 的 JSON 与 CSV 往返均已补齐（CSV 为 `dab_p..dca_q` 六列，往返单测断言逐字段相等）。
- **线路对地电容**（mtx606/607 CMatrix）已建模：`dist/charging.mbt` 按 pi 模型把每相电纳折半并入两端母线并联导纳，与 OpenDSS 做「开启减关闭」的增量对照（两侧增量差 3.695e-9 p.u.）；`y_shunt` / `s_delta` 的 JSON 与 CSV 往返都已补齐，CSV 往返单测断言逐字段相等。
- **单次求解峰值 RSS** 已有真实数字（`-HoldMs 500`：4 / 13 / 100 / 1000 / 5000 节点 6.621 / 6.637 / 6.645 / 6.824 / 11.754 MiB），运行时底噪 7.234 MiB；分配器累计分配量未测（无观测接口，证据缺口，不是范围缺口）。与 pandapower 的对照分层而非一句结论：IEEE 33 同解（1e-8 量级以内），IEEE 13 已知差异 1.236e-2 p.u. / 0.548°（有归因、未调容差），口径见 `docs/VERIFICATION.md` §3.0。
- 求解范围是辐射网；环网、完整 NR、PV 节点、稀疏大网不在当前定位内。
