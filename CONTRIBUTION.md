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
moon test --target all                      # native/js/wasm/wasm-gc 各 312/312（0.6.22：定时闭环显式寿命入口白盒 11 条，301 → 312；0.6.21：6 条边界白盒 + 升台阶队列语义回归 1 条；0.6.20 发布时 294/294；js 需先把 node 目录加入 PATH）
moon run examples/ieee34_timed_life_demo --target native  # 0.6.22 显式寿命入口示例：IEEE 34 + 明确寿命预算（creg1a 磨损耗尽、creg1b 次数耗尽；二跑复用返回状态）
moon run examples/tap_life_demo --target native          # 0.6.20 独立的机械寿命模型示例（模型 A 7 允许/6 拒绝、模型 B 10/3）
python scripts/check_ieee4_opendss.py       # 最大误差 1.077e-4 p.u.（容差 1.5e-4）
python scripts/check_ieee4_tap_opendss.py   # 最大误差 9.624e-5 p.u.（容差 2.0e-4）
python scripts/check_ieee13_opendss.py      # 32 相模长 4.028e-5 p.u.（容差 3.0e-4）
python scripts/check_ieee13_angles_opendss.py # 32 相相角 7.921e-4°（容差 0.02°）
python scripts/check_ieee13_delta_opendss.py # 32 相模长 3.027e-5 p.u.、相角 6.277e-4°（容差 3.0e-4 / 0.02°）
python scripts/check_ieee13_zip_opendss.py  # 官方 ZIP 剖面（646/652 model2、692/611 model5）32 相模长 3.476e-5 p.u.（容差 3.0e-4）
python scripts/check_ieee34_timing_opendss.py  # M2 严格时序对照：预采样 t=0 60/60 事件（时刻+控制器+起止档位）零偏移一致、终态 13/5/5/12/13/12；标准 daily 统一 +1 s 原点差下同样 60/60（§3.10）
python scripts/check_ieee34_timing_profile_opendss.py  # M2 时变负荷剖面严格对照：线性剖面 1.0→0.85/60 s 后保持，预采样 t=0 46/46 事件零偏移一致、终态 10/4/3/10/9/10（§3.12）
python scripts/check_ieee34_timing_step_opendss.py  # 0.6.21分段常数阶跃剖面严格对照：1.0→0.93@40 s→0.86@80 s，预采样 t=0 53/53 事件零偏移一致、终态 11/4/4/9/10/11（§3.14）
python scripts/diagnose_ieee34_timing_upstep_opendss.py  # 诊断记录、非通过性门禁：升台阶队列语义修复后 A 75/75、B 68/68 与受控扰动一致；修复前首分歧见 upstep-probe/
python scripts/probe_ieee34_timing_opendss.py  # M2 0.6.15 旧探查（历史记录：终态与 60/60 抽头序列一致，2/60 事件时刻早 1 s；0.6.19 已由 check_ieee34_timing_opendss.py 严格 60/60 取代；M2 剩余两项于 0.6.20 发布完成并移入 §3 第 20 项（0.6.19 不含））
python scripts/check_regcontrol_ct_rating_opendss.py # M3 CT rating 直读：IEEE 13 3×700 A / IEEE 34 6×100 A；直读重建控制电压 9/9 入带、反推区间 3/3；§3.6 对照数字不变（仍 KNOWN-DIFFERENCE）
python scripts/check_ieee13_reg_opendss.py  # 固定档位调压器两组：模长 4.050e-5 / 3.046e-5 p.u.，相角 7.930e-4° / 6.320e-4°（容差 3.0e-4 / 0.02°）
python scripts/check_ieee13_regcontrol_samefeeder_opendss.py # M8 第五组同馈线变体（OpenDSS RegControl vs 本库 LDC）：停位 8/5/7 两侧 0 档差、rg60 max |dV| 9.251e-6 p.u. ≤3.0e-4 PASS（§3.6.3）
python scripts/check_oltc_opendss.py         # M5 OLTC OpenDSS 外部对照：5 场景终档 0 档差、受控母线 max |dV| 3.272e-3 p.u. ≤0.02 PASS（§3.11）
python scripts/check_fourwire_opendss.py    # 显式四线制算例（M1 验收 ①）：max |dV| 2.864e-5、max |dI| 1.262e-4 p.u.（容差 3e-4；参考解由 OpenDSS 求解、网络数据本仓构造）
python scripts/check_ieee123_opendss.py     # IEEE 123 官方三线模型全模型 OpenDSS 基线（单侧）：132 母线 / 126 线路 / max |I0| 56.388417 A@l115 / VUF max 1.143379%@300
python scripts/check_ieee123_subset.py      # IEEE 123 官方节点子集 {150,150r,149,1} 两侧对照（cmatrix ON/OFF 四组；M1 验收 ②③；M1a）：ON 7.919e-7 / 7.091e-7 / 2.363e-7 p.u.、VUF 2.586e-5 pp（0.6.5 接入 CMatrix 后；容差 1e-3；不是全模型、不是四线制）
python scripts/check_ieee123_imbalance.py   # IEEE 123 官方节点不平衡子集（单相 S66c，18 母线/17 支路；M1a ②③；默认充电）：1.455e-6 / 1.013e-5 / 6.113e-7 p.u.、VUF 4.853e-5 pp；最大 VUF 0.326454%/0.326429% @66（容差 1e-3；不是全模型、不是四线制）
python scripts/check_ieee123_imbalance_multi.py # IEEE 123 官方节点多负荷不平衡子集（9 条 phase-1，25 母线/24 支路；cmatrix ON/OFF 四组）：ON 5.455e-6 / 5.552e-6 / 5.584e-7 p.u.、VUF 1.819e-4 pp；最大 VUF 0.433761%/0.433610% @51（规则内上限，未达 0.5%；容差 1e-3；不是全模型、不是四线制）
```

耗时与内存的口径、采样方式与实测表在 `docs/VERIFICATION.md` §4.1–§4.4；每条对照的环境与最大误差见 §3.1。

## 范围与边界

能力状态（已支持 / 后续里程碑 / 永久非目标）、每一条的实现 / 测试 / 证据指针，以及三个
同解算例的**唯一口径表**，只在 [`docs/SCOPE.md`](docs/SCOPE.md) 定义一次；本节不再复述
清单与数字。

本轮（2026-12-14）按「实现 + 测试 + 真实证据」三指头规则重新定级，三条从「已支持」调整为
「后续里程碑」：OLTC 控制器、ZIP 静态负荷、中性点位移（后续由四线制取代）。判据分别见
SCOPE §5 的 M5 / M6 / M7（其中 M6 ZIP 静态负荷外部对照已于 2026-12-31 0.6.14 达标关闭，移入 SCOPE §3 第 16 项；M3 RegControl CT rating 直读已于 2026-12-31 0.6.16 达标关闭，移入 SCOPE §3 第 17 项；M8 第五组对照的同馈线变体已于 2026-12-31 0.6.17 达标关闭，移入 SCOPE §3 第 18 项；M5 OLTC 外部对照已于 2026-12-31 0.6.18 达标关闭，移入 SCOPE §3 第 19 项；M2 调压器真秒级时序与分接头机械约束的剩余两项（时变负荷剖面、分接头机械寿命模型）已于 2027-01-01 0.6.20 实现完成并有证据（0.6.19 恒定快照严格 60/60；0.6.20 时变负荷剖面严格 46/46；分接头机械寿命模型白盒 6 条 + demo），两项已随 0.6.20 发布移入 §3 第 20 项（0.6.19 不含这些功能）；机械寿命模型为本项目工程近似非 OpenDSS/IEC 语义；0.6.22 新增显式寿命入口 `run_regcontrol_timed_with_life` / `run_regcontrol_timed_with_profile_and_life` 自动应用寿命约束（旧入口 `run_regcontrol_timed*` 仍由调用方手动接入寿命状态），§3.15。另外两项仍是**永久非目标**而非待补：分配器累计分配量（运行
时无计数接口，不建自建分配器）与与外部工具的墙钟 / 内存横向排名（口径不可比），见 SCOPE §6。
