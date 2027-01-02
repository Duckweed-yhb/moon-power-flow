# 范围定义（SCOPE）

> 本文件是**全仓唯一的范围出处**。能力有没有、算不算交付、数字是多少，只在这里定义一次；
> `README.md`、`README_EN.md`、`DELIVERY.md`、`CONTRIBUTION.md`、`docs/ROADMAP.md`、
> `docs/VERIFICATION.md` 一律只引用本节，不再各自复述能力清单或数字。
> 最后校准：2027-01-02（已发布 0.6.20；0.6.21；0.6.22）：M2 时变负荷剖面（线性/分段常数、显式秒级点表，星形/三角/ZIP 负荷倍率）与分接头机械寿命模型（本项目定义的工程近似，非 OpenDSS/IEC 标准语义；0.6.22 起新增显式寿命入口 `run_regcontrol_timed_with_life` / `run_regcontrol_timed_with_profile_and_life` 自动应用寿命约束，旧入口 `run_regcontrol_timed*` 仍由调用方手动接入寿命状态）两项已随 0.6.20 发布并移入 §3 第 20 项；M5 仍关闭于 §3 第 19 项；M8 仍关闭于 §3 第 18 项；旧全馈线第五组对照仍 `KNOWN-DIFFERENCE`（数字与回归上界不改）；M3 仍关闭于 §3 第 17 项；M6 仍关闭于 §3 第 16 项；控制语义双入口见 `docs/VERIFICATION.md` §3.9；四后端当前 312/312（2027-01-02 0.6.22 本机实测；301/301 为 0.6.21、294/294 为 0.6.20 发布时）；升台阶探索曲线差异已定位为 OpenDSS TIMEDRIVEN 队列语义实现缺陷并修复（诊断记录 `docs/evidence/2027-01-m2-hardening/upstep-probe/`、§3.14，非通过性门禁）；定时闭环显式寿命约束见 §3.15。

## 1. 三种状态，没有第四种

| 状态 | 含义 | 计入可交付范围 |
|---|---|---|
| 已支持 | 有实现、有测试，**且有可指认的真实证据**（见 §2） | 是 |
| 后续里程碑 | 没做，或做了但证据不足；有书面预算（§5） | 否 |
| 永久非目标 | 明确排除在定位之外（§6） | 否 |

「部分支持」「基本可用」「进行中」「阻塞」都不是状态。能力只取上表三值；一个条目
不允许同时是「已支持」和「待补」。

`KNOWN-DIFFERENCE` 与「永久证据缺口」是**证据判定**（这条对照/这个指标是什么结论），
不是能力状态：它们出现在证据列与 §5，不改变条目在 §3/§5/§6 的归属。例如第五组
RegControl 对照判 `KNOWN-DIFFERENCE`（不是通过），而调压器控制律本身仍是「已支持」——
因为它的证据是另外两条（固定档位 OpenDSS 对照 + 真实剖面闭环实测）。

## 2. 什么算「真实证据」

一条能力要留在「已支持」，必须同时给得出三样：**实现文件、测试文件、真实证据**。
证据只认下面三类：

- **E1 第三方对照**：`scripts/check_*.py` 一类脚本 + 本机实测的最大误差数字，
  数字记录在 `docs/VERIFICATION.md` §3.x。
- **E2 可复现实测**：仓库内的示例/基准程序 + 记录在案的实测数字（§3.5 闭环停位、
  §3.8 三算例、§4 性能）。
- **E3 精确断言**：测试里写死的解析闭式解或逐字段相等断言。**只适用于纯计算与编解码**
  （序分量、VUF、越限计数、单位换算、JSON/CSV 编解码），因为这类能力的规格就是定义本身；
  **不适用于求解器、设备模型与控制器**——那三类必须拿出 E1 或 E2。

指不全的条目一律降到「后续里程碑」并写判据（§5）。本轮据此降级了三条：OLTC 控制器、
ZIP 静态负荷、中性点位移（后者的替代方案是 §5 的 IEEE 123 条目）。

## 3. 已支持

| # | 能力 | 实现 | 测试 | 证据（类型 + 数字 + 位置） |
|---|---|---|---|---|
| 1 | 三相不平衡前推回代求解（3×3 相间互阻抗、逐相状态、缺相传播） | `dist/sweep.mbt`、`dist/model.mbt`、`dist/topology.mbt` | `dist/dist_test.mbt`、`dist/fixtures_test.mbt`、`dist/closed_form_test.mbt`、`dist/boundary_test.mbt` | E1：IEEE 13 星形剖面 OpenDSS 对照，32 相模长 `4.028e-5 p.u.`、相角 `7.921e-4°`（`scripts/check_ieee13_opendss.py`、`check_ieee13_angles_opendss.py`，§3.1） |
| 2 | 三角（线电压）负荷 | `dist/delta.mbt` | `dist/delta_test.mbt` | E1：IEEE 13 三角变体，32 相 `3.027e-5 p.u.` / `6.277e-4°`（`check_ieee13_delta_opendss.py`，§3.1.1） |
| 3 | 节点并联电容（三相对地导纳） | `dist/model.mbt`、`dist/sweep.mbt` | `dist/shunt_test.mbt` | E1：IEEE 13 剖面含 cap1/cap2 的整组对照，模长 `4.028e-5 p.u.`（§3.1） |
| 4 | 线路对地电容（pi 半充电并入两端母线） | `dist/charging.mbt` | `dist/charging_test.mbt` | E1：「开启减关闭」增量对照，两侧增量差 `3.695e-9 p.u.`（`check_ieee13_charging_opendss.py`，§3.1.3） |
| 5 | 变压器变比 / 相移 / 跨电压基准（`ZoneBase`、`TxNameplate`、逐绕组 %R 求和） | `dist/txbase.mbt`、`dist/txshift.mbt`、`dist/model.mbt` | `dist/txbase_test.mbt`、`dist/txshift_test.mbt`、`dist/tx_test.mbt` | E1：xfm1 两组 35 相 `4.734e-5` / `3.395e-5 p.u.`，逐绕组不等变体 `4.745e-5 p.u.`，634 物理读数 `6.719e-6` / `4.714e-6` / `6.802e-6 kV`（`check_ieee13_xfm1_opendss.py`，§3.1.2、§3.1.3） |
| 6 | 固定档位调压器支路（星形 / 三角两组剖面） | `dist/cases.mbt`、`dist/model.mbt` | `dist/regulator_test.mbt` | E1：32 相模长 `4.050e-5` / `3.046e-5 p.u.`，相角 `7.930e-4°` / `6.320e-4°`（`check_ieee13_reg_opendss.py`，§3.1） |
| 7 | 调压器 LDC 控制律（PT/CT 折算、R+jX 补偿、分相独立闭环、控制拍延时 / 最小间隔 / 双向） | `dist/ldc.mbt`、`dist/ldc_loop.mbt` | `dist/ldc_test.mbt`、`dist/ldc_loop_test.mbt` | E2：真实 IEEE 13 剖面停位 a=+8/b=+5/c=+7、9 次求解；加延时 2 拍 / 间隔 2 拍停位不变、求解 9 → 25（`examples/ieee13_ldc_demo`，§3.5）。第五组 OpenDSS RegControl 全馈线对照为 `KNOWN-DIFFERENCE`（+9/+6/+9，最大差 2 档 / `1.239e-2 p.u.`），**不作通过性证据**（§3.6）；同馈线变体对照已达标（停位 8/5/7 两侧 0 档差、rg60 max |dV| `9.251e-06 p.u.` ≤3.0e-4，§3.6.3、§3 第 18 项） |
| 8 | 网络模型与结果 JSON/CSV 编解码（含 `y_shunt` / `shunt_matrix`（0.6.6 起）/ `s_delta` / 逐相变比 / provenance） | `dist/network_io.mbt`、`dist/network_csv.mbt`、`dist/result_csv.mbt`、`dist/provenance.mbt` | `dist/network_io_test.mbt`、`dist/network_csv_test.mbt`、`dist/result_csv_test.mbt`、`dist/provenance_test.mbt` | E2 + E3：xfm1 剖面 JSON 往返偏差由 `5.4e-3 ~ 1.5e-2 p.u.` 修到 `4.4e-16 p.u.`；CSV 往返逐字段相等（`==`），结果 CSV 与 JSON 在 1e-12 容差内一致（§6.1）；0.6.6 相间充电矩阵 `shunt_matrix` 非零才写、缺键零矩阵、含互导纳往返逐项相等（`1e-15`） |
| 9 | 对称分量 / VUF / 越限与风险汇总指标 | `dist/unbalance.mbt`、`dist/limits.mbt` | `dist/unbalance_test.mbt`、`dist/limits_test.mbt` | E3：解析定义与手算期望写死在测试里（纯计算，§2 例外条款） |
| 10 | 批量负荷曲线 / 节点级快照 / 风险摘要 | `dist/profile.mbt` | `dist/profile_test.mbt` | E3：步进结果、越限时长换算与 CSV 表头在测试内固定期望 |
| 11 | 逐支路逐相 N-1 开相筛查 | `dist/contingency.mbt` | `dist/contingency_test.mbt`、`dist/contingency_failure_test.mbt` | E3：测试构造成功 / 未收敛 / 拒绝 / 失电四类场景并断言分级与排序（规格即定义） |
| 12 | 规模与内存基准（不是性能承诺） | `examples/scale_demo`、`examples/bench_memory`、`examples/bench_wallclock` | —（基准程序本身） | E2：4→5000 节点迭代数恒为 5；单次峰值 RSS `6.621 / 6.637 / 6.645 / 6.824 / 11.754 MiB`，底噪 `7.234 MiB`（§4.1–§4.2） |
| 13 | 三算例同输入同解对照（IEEE 33 / CIGRE MV / Kerber） | `dist/case33.mbt`、`dist/cigre_mv.mbt`、`dist/kerber.mbt` | `dist/case33_test.mbt`、`dist/cigre_mv_test.mbt`、`dist/kerber_test.mbt` | E1：逐母线最大差 `2.247e-9` / `1.406e-8` / `8.943e-10 p.u.`，口径见 §4 |
| 14 | IEEE 123 全模型（三线，132 母线；M1b：XFM1 Δ-Δ 零序阻断 + RegControl 7/7 闭环 + Model=2/5 ZIP + 源串联阻抗 + CMatrix 3×3） | `dist/ieee123_full.mbt`、`dist/regcontrol.mbt`、`dist/txshift.mbt`、`dist/zip.mbt`、`dist/sweep.mbt`、`dist/model.mbt` | `dist/ieee123_full_test.mbt`、`dist/regcontrol_test.mbt`、`dist/txshift_test.mbt`、`dist/zip_test.mbt` | E1：OpenDSS `controlmode=static` 同口径，max \|dV\| `5.486210e-06 p.u.@83.1`（≤5e-3 达标）、max \|dI\| `2.412898e-05 p.u.@l115.3`、VUF 差 `1.555525e-04` 百分点@300；7 抽头 `6/0/2/0/10/4/6` 与 OpenDSS 逐项一致；`scripts/check_ieee123_full.py`；`docs/VERIFICATION.md` §3.1.12、证据 `docs/evidence/2026-12-19-xfm1-regcontrol/`；0.6.10 防御性固定档位口径 max \|dV\| `2.464782e-03 p.u.@114.1`（同判据 ≤5e-3 达标），两种口径并列见 §3.1.12 与 `docs/evidence/2026-12-19-defensive-xfm1-off/` |
| 15 | IEEE 34 全模型（三线，Mod 2，56 母线；三电压等级 69/24.9/4.16 kV；SubXF Δ-Y + XFM1 Y-Y + 6 台单相调节器 / 6 RegControl 闭环；CMatrix 3×3 + ZIP 18 条 + Δ 负荷 20 条） | `dist/ieee34.mbt`、`dist/regcontrol.mbt`（`run_regcontrol_opendss_static`） | `dist/ieee34_test.mbt` | E1：OpenDSS `controlmode=static` 同口径，max \|dV\| `1.730434e-05 p.u.@890.1`（≤5e-3 达标）、max \|dI\| `2.950491e-03 p.u.@l5.1`、max \|dVUF\| `1.564627e-04 pp@888`；6 最终抽头 `13/5/5/12/12/12` 与 OpenDSS 逐项一致；`scripts/check_ieee34_opendss.py`；`docs/VERIFICATION.md` §3.1.13、证据 `docs/evidence/2026-12-19-ieee34/` |
| 16 | ZIP 静态负荷（恒功率 / 恒电流 / 恒阻抗，节点级 `LoadZip` 与全局 `Zip`；含星形逐相与三角支路线电压缩放） | `dist/model.mbt`、`dist/zip.mbt`、`dist/delta.mbt`、`dist/sweep.mbt`、`dist/cases.mbt` | `dist/zip_test.mbt`、`dist/cases_ieee13_zip_test.mbt`、`dist/ieee123_full_test.mbt` | E1：IEEE 13 官方 ZIP 剖面（646/652 model=2 恒阻抗、692/611 model=5 恒电流，参数逐项取自 `cases/ieee13/IEEE13-official.dss` 与 opendssdirect 回读；两侧同指数同比例），32 相模长 `3.476e-05 p.u.@611.3`（≤3.0e-4 达标；相角 `7.522e-04°` 仅报告）；ZIP 相对恒功率展平剖面效果 `4.318e-03` / `4.314e-03 p.u.`；`scripts/check_ieee13_zip_opendss.py`；`docs/VERIFICATION.md` §3.1.14、证据 `docs/evidence/2026-12-31-ieee13-zip-m6/` |
| 17 | RegControl 的 CT rating 直读与 LDC 标尺口径（OpenDSS 属性 `CTPrim` = 内部字段 `CTRating`） | `dist/ldc.mbt`（`ct_current_pu` / `compensated`） | `dist/ldc_test.mbt`（直读值 700 / 100 与剖面常数一致，281 → 282） | E1：opendssdirect 0.9.4 直读 IEEE 13 3×700 A、IEEE 34 6×100 A（`RegControls.CTPrimary()` 与 `? regcontrol.<name>.ctprim` 互证；OpenDSS 源码 `PropertyOffset[ord(TProp.ctprim)] := ptruint(@obj.CTRating)`）；用直读 CTRating 精确重建控制电压 9/9 入带（按 CT 二次电流 / 原始安培反事实 0/9）；直读精确模长差落入 §3.6.1 反推区间 3/3；§3.6 第五组对照用直读值重做数字不变（+9/+6/+9 vs +8/+5/+7，max 2 档 / 1.239e-2 p.u.，仍 `KNOWN-DIFFERENCE`）；`scripts/check_regcontrol_ct_rating_opendss.py`；`docs/VERIFICATION.md` §3.6.1、§3.6.2；证据 `docs/evidence/2026-12-31-m3-ct-rating/` |
| 18 | 第五组对照的同馈线变体（OpenDSS RegControl 与 MoonBit LDC 同网 0 档对齐） | `dist/ldc.mbt`、`dist/ldc_loop.mbt`、`dist/cases.mbt` | `dist/ldc_test.mbt`、`dist/ldc_loop_test.mbt` | E1：新增同馈线 DSS 变体 `cases/ieee13/IEEE13-series-regcontrol.dss`（与 `IEEE13-series-reg.dss` 同一张网：源 650、xfm1/634 旁路、671/692 三角负荷展平星形、646 不挂负荷、线路充电不投；挂三台台账参数 RegControl、`controlmode=static`）；`scripts/check_ieee13_regcontrol_samefeeder_opendss.py` 两侧同口径：OpenDSS 停位 8/5/7 = MoonBit 8/5/7（3 相 0 档差），受控母线 rg60 max \|dV\| `9.251e-06 p.u.` ≤ `3.0e-4 p.u.` 判据达标，MoonBit 3 相全部入带、9 次求解；旧全馈线对照（§3.6）仍 `KNOWN-DIFFERENCE`、数字与回归上界不改；`docs/VERIFICATION.md` §3.6.3；证据 `docs/evidence/2026-12-31-m8-samefeeder/` |
| 19 | OLTC 调压控制器外部对照（整数档位、死区、限位、最大动作次数；与 OpenDSS RegControl 同口径） | `dist/oltc.mbt` | `dist/oltc_test.mbt`（OpenDSS 同参数五场景白盒，282 → 283） | E1：`cases/oltc/oltc_{raise,raise_one_move,lower,limit_high,limit_low}.dss`（原创合成两母线，源 100 kVA / 230 V LN、变压器 0.03+j0.05 p.u.、负荷 0.28+j0.09 p.u.、档位 −6…+6 每档 2%，OpenDSS `RegControl` MaxTapChange=1、controlmode=static）对 `examples/oltc_opendss_demo` / `scripts/check_oltc_opendss.py`：5 场景终档均相同（档位差 0 档），受控母线 max \|dV\| `3.272e-03 p.u.` ≤ `0.02 p.u.` 判据达标（死区、上限 +6、下限 −6、max_moves=1 场景覆盖）；`docs/VERIFICATION.md` §3.11；证据 `docs/evidence/2026-12-31-m5-oltc/` |
| 20 | M2 调压器真秒级定时闭环（同拍重采样 / Delay 起算 / 时变负荷剖面）与分接头机械寿命模型（本项目工程近似；0.6.22 显式寿命入口自动应用约束） | `dist/regcontrol_timing.mbt`、`dist/timed_load_profile.mbt`、`dist/tap_life.mbt` | `dist/regcontrol_timing_test.mbt`、`dist/regcontrol_load_profile_test.mbt`、`dist/tap_life_test.mbt`、`dist/regcontrol_timing_life_test.mbt`（284 → 294 → 300 → 301 → 312；0.6.21 新增 6 条边界白盒 + 升台阶队列语义回归 1 条；0.6.22 新增 11 条显式寿命入口白盒） | E1：OpenDSS 0.9.4 预采样 t=0 daily 1 s 时间轴严格零偏移 60/60（恒定快照，0.6.19）与 46/46（线性时变负荷 1.0→0.85 / 60 s 后保持，终态 10/4/3/10/9/10；`scripts/check_ieee34_timing_opendss.py`、`check_ieee34_timing_profile_opendss.py`，§3.10、§3.12，证据 `docs/evidence/2026-12-31-m2-timing-strict/`、`docs/evidence/2027-01-m2-load-profile/`）与 53/53（分段常数阶跃 1.0→0.93@40 s→0.86@80 s，终态 11/4/4/9/10/11；`check_ieee34_timing_step_opendss.py`，§3.14，证据 `docs/evidence/2027-01-m2-hardening/`）；E2/E3：机械寿命模型纯计算白盒 6 条（含零预算与相对容差边界） + 加固边界白盒 6 条（单点/钳制、非有限与超表拒绝、极大/极小倍率、旧入口回归、寿命极小/近预算与累计浮点误差、状态不变性） + 升台阶队列语义回归白盒 1 条（300 → 301，修复 `dist/regcontrol_timing.mbt` 对 OpenDSS TIMEDRIVEN 无句柄 TapDelay 后续项的建模缺陷） + `examples/tap_life_demo` 可复现实测（模型 A 7 允许 / 6 拒绝、模型 B 10 / 3；§3.13、§3.14、`docs/evidence/2027-01-m2-tap-life/`、`docs/evidence/2027-01-m2-hardening/`、诊断记录 `docs/evidence/2027-01-m2-hardening/upstep-probe/`）。边界：全局统一负荷倍率仅作用于 `s` / `s_delta`（含 `LoadZip`，不动电容/线路/源）；外部验收门限仍为恒定 60/60、线性 46/46、两步降阶 53/53 三条曲线；探索性升台阶曲线诊断（非通过性门禁）修复后 A 75/75、B 68/68 一致（`upstep-probe/`），但不声称任意阶跃曲线逐事件一致；机械寿命模型为项目定义的累计次数+磨损预算工程近似，非 OpenDSS/IEC 标准语义，不推翻旧对照；未建模 EMT/动态/逐负荷时间表；0.6.22 起旧入口仍由调用方手动接入寿命状态，新显式入口 `run_regcontrol_timed_with_life` / `run_regcontrol_timed_with_profile_and_life` 自动应用寿命约束（拒绝不改档 / 不记事件 / 状态不变 / 对应 `LifeOperationBudgetExhausted` 或 `LifeWearBudgetExhausted`，不复用 `OperationLimitReached`；`examples/ieee34_timed_life_demo`、§3.15、`docs/evidence/2027-01-02-m2-tap-life-timed/`） |

## 4. 三算例同解的唯一口径表

「1e-8 量级同解」这个说法只在**这张表**里成立；其它文件引用本表，不再复述数字。
三个算例都是**平衡**工况（每相相同），两侧同数据、同方程，差异只剩求解器与收敛精度；
数据都出自 pandapower 一处，因此验证的是求解器，不是数据转录的独立性，也不构成三方交叉。

| 项 | IEEE 33 | CIGRE MV | Kerber |
|---|---|---|---|
| 上游 | pandapower 3.5.6 `networks.case33bw()` | `create_cigre_network_mv(with_der=False)` | `create_kerber_vorstadtnetz_kabel_1()` |
| 基准 | 12.66 kV / 10 MVA | 110 kV 与 20 kV / 25 MVA | 10 kV 与 0.4 kV / 0.63 MVA |
| 母线 / 支路 | 33 / 32 | 18 / 17（**15 个真实母线 + 3 个开断辅助母线**） | 294 / 293 |
| 收敛判据 | 1e-12 p.u. | 1e-12 p.u. | 1e-12 p.u. |
| 迭代次数 | 11 | **未记录**（测试只打印残差；本轮不改代码） | **未记录**（同上） |
| 对照容差（逐母线模长） | `5e-6 p.u.`（既有登记，`docs/VERIFICATION.md` §5） | `1e-6 p.u.` | `1e-6 p.u.` |
| 对照容差（网损 / 根注入） | `1e-5 MW` | `1e-5 MW` | `1e-6 MW` |
| 实测最大残差（逐母线模长） | `2.247e-9 p.u.` | `1.406e-8 p.u.` | `8.943e-10 p.u.` |
| 实测网损差 | `9.486e-9 MW` | `9e-9 MW` | `6e-12 MW` |
| 证据位置 | `dist/case33_test.mbt`；`scripts/check_ieee33_pandapower.py`；`cases/ieee33/case33bw.json`；§3.7 | `dist/cigre_mv_test.mbt`；§3.8.1 | `dist/kerber_test.mbt`；§3.8.2 |

两点必须一起读：

- 三个容差不统一（IEEE 33 为 `5e-6`，后两个为 `1e-6`），本轮**不改阈值**，只把三个值并列；
  实测都远在容差之内（最差 `1.406e-8 p.u.`，对 `1e-6` 仍有 70 倍余量）。
- 迭代次数一栏只填得出 IEEE 33 的 11；另两个的测试没有打印迭代数，本轮不改代码取不到，
  如实留空并在此注明，不用估算填。

与 IEEE 13 的关系：那是**第二层**（两侧表达能力不同），残差 `1.236e-2 p.u. / 0.548°`，
判 `KNOWN-DIFFERENCE`、不是通过，也不是本表的一部分（§3.2、§6.2）。

## 5. 后续里程碑（含书面预算）

每条给出：缺什么模块、卡在哪、验收判据、本轮为什么不做。

**M1 IEEE 123（四线制中性线 + 零序通路）**
- 进度（2026-12-19）：**M1a 已拿到 E1（① + ②③ 平衡子集 + 多负荷不平衡子集；单负荷不平衡子集保留为对照算例）；M1b 全模型 2026-12-19（0.6.9）已达标**（XFM1 Δ-Δ 1/1 + RegControl 7/7 + ZIP 32/32 + 源阻抗 1/1，两侧同口径 OpenDSS `controlmode=static`；max |dV| `5.486210e-06 p.u.@83.1` ≤5e-3、max |dI| `2.412898e-05 p.u.@l115.3`、VUF 差 `1.555525e-04` 百分点@300，7 个最终抽头 `6/0/2/0/10/4/6` 与 OpenDSS 逐项一致；证据 `docs/evidence/2026-12-19-xfm1-regcontrol/`）；M1 四条验收全部拿到 E1，**M1 已完成并移入 §3 第 14 项**（以下保留 M1a/M1b 推进与验收记录；范围内容不随发版改动，发版只同步版本号与安装锚点）。2026-12-17 只读 cmatrix 独立对照（126 条线路 R/X/C 3×3）复核：`dist/` 26 条 / 246 元素修复后最大差 `4.992e-13 p.u.`，唯一真实 bug 为平衡子集生成器 `sw1` 放大 1000 倍（0.6.4 已修并加单测，max |dV| `7.795e-06 → 7.910e-07 p.u.`）；0.5% 缺口归因（OpenDSS 敏感度估算，非实测）主因是全模型其余 82 条负荷 + 拓扑（约 94%），见 `docs/evidence/2026-12-17-ieee123-cmatrix/`。2026-12-17 线路相间充电 CMatrix 3×3 已接入求解器与生成器（`Y3` / `with_line_charging_matrix` / `sweep` 回代 `I_shunt = Y_diag·V + Y3·V`；基准 `Z_base = 3.46112 Ω`，`y_pu = j·2π·60·C·Length·1e-9·Z_base`，pi 两端各半），平衡子集与多负荷子集 cmatrix ON/OFF 四组 PASS（tol `1e-3` 未改，见 `docs/evidence/2026-12-17-ieee123-cmatrix-solver/`）；2026-12-18（0.6.6）补齐两个尾巴：`Y3`/`shunt_matrix` 纳入 `dist/network_io.mbt` JSON 往返（非零才写、旧档缺键零矩阵可读，255 → 257 测试中的 2 条新单测），单负荷不平衡子集补齐 cmatrix ON/OFF 双跑（ON 1.455e-06 / 1.013e-05 / 6.113e-07 p.u. / VUF 4.853e-05 pp；OFF 1.456e-06 / 1.826e-06 / 6.088e-07 / 4.853e-05；接入前 1.174e-05 / 8.161e-05 / 6.918e-07 / 4.853e-05，max |dV| 与 max |dI| 降约 8.1×，见 `docs/evidence/2026-12-18-ieee123-cmatrix-io/`），三组官方节点子集口径一致（tol 1e-3 未改）；2026-12-18（0.6.7）**M1b 阶段 1 已载入并自洽求解，阶段 2 对照未达**：`scripts/ieee123_full_loader.py` + `gen_ieee123_full.py` 从官方 DSS 逐元件读取并生成 `dist/ieee123_full.mbt`（132 母线 / 126 line 元件含 8 开关 / 8 变压器（7 调节器 + XFM1）/ 7 RegControl / 91 负荷 / 4 电容；132 节点 131 支路树；单测 257→259）；MoonBit 12 迭代（solver max |dV| 7.079e-11 p.u.）、max |I0| 63.460822 A@l115、VUF max 1.292173%@300；OpenDSS 参考 3 迭代、max |I0| 56.388417 A@l115、1.143379%@300；趋势对照 max |dV| 2.089094e-2 p.u.@610.1、max |dI| 5.017342e-2 p.u.@l115.1、VUF 差 1.487944e-1 pp@300，**未达 0.5%，M1b 未完成**；**部分接入**：调节器 7/7 固定默认档位（合并 4 条支路）、RegControl 闭环 0/7、负荷 91/91（Wye 84 + Delta 7；Model=1 59 恒功率与官方一致，Model=2 17 + Model=5 15 按额定 S 恒功率，ZIP 电压敏感 0/32）、XFM1 星形等值（Δ-Δ 0/1）、源阻抗 0/1；证据 `docs/evidence/2026-12-18-ieee123-full-load/`；2026-12-18（0.6.8）**M1b 阶段 2 第一块：Model=2/5 ZIP 电压敏感 32/32 + 源串联阻抗 1/1 已接入**（`LoadZip` / `delta_line_current_model` / `V_150=E_source−Z_source·I_source`，系数与 R1/X1 均逐项取自 opendssdirect，`tol=1e-10` 未改；单测 259→262），MoonBit 10 迭代（solver max |dV| 5.890828e-11 p.u.）、max |I0| 58.269580 A@l115、VUF max 1.191434%@300，OpenDSS 3 迭代 56.388417 A@l115 / 1.143379%@300，根母线 150 三相 0.999989617/0.999993881/0.999992803（不再是理想 1.0）；趋势对照 max |dV| 1.695597e-2 p.u.@610.1、max |dI| 9.739914e-3 p.u.@l115.1、VUF 差 4.919258e-2 pp@95（0.6.7 为 2.089094e-2 / 5.017342e-2 / 1.487944e-1），较 0.6.7 缩小但**仍在 0.5% 之外，M1b 未完成**；**剩余部分接入**：调节器 7/7 固定默认档位（合并 4 条支路）、RegControl 闭环 0/7、`XFM1` 星形等值（Δ-Δ 0/1，本轮不碰）；证据 `docs/evidence/2026-12-18-ieee123-zip-source/`；M1 仍为后续里程碑，不写成已完成或部分支持。
  - 第 1 段（2026-12-16）已交付：`dist/neutral.mbt` 增 `Z4`/`Quad`/`FwNet`，
    `dist/sweep.mbt` 增 `sweep4`（(3+1) 回代，中性点为独立未知量），新增 `dist/sequence.mbt`
    （序分量逆变换、零序电流、`Grounding` 与 `Z0 = Zs + 2Zm + 3(Znn+Zg)`）；两条内部验收
    （闭式解析解 1e-12、Znn→0 退化到三相解 `6.48e-16` / `2.68e-15 p.u.`）通过，既有对照零回归。
  - 验收 ①（2026-12-16，E1）：显式四线制算例（3 母线 × 4 导体、单点直接接地、4×4 矩阵
    双侧同源）逐导体对照，max \|dV\| `2.864e-05 p.u.`、max \|dI\| `1.262e-04 p.u.`，容差
    `3e-4 p.u.`；**参考解由 OpenDSS 求解，网络数据由本仓构造**，见
    `docs/evidence/2026-12-16-four-wire-reference/`。
  - 验收 ②③（2026-12-16，E1，路线 A 官方节点子集）：官方三线模型
    `cases/ieee123/IEEE123Master.dss` 上只保留**官方节点子集** `{150, 150r, 149, 1}`
    （官方 `reg1a`、`sw1`、`l115`、`S1a`，其余两侧都禁用），两侧对照（cmatrix ON）max \|dV\|
    `7.919e-07 p.u.`、max \|dI\| `7.091e-07 p.u.`、max \|dI0\| `2.363e-07 p.u.`、
    max \|dVUF\| `2.586e-05` 百分点（容差 `1e-3`，理由见证据 README）；`I0 sw1/l115`
    两侧均 `0.008949 p.u.`（相角差 `0.000°`），`VUF` 最大差在 `150`；`check_ieee123_subset.py`
    （ON/OFF 各一次）exit 0 PASS（OFF 配对 max |dV| `7.920e-07`、max |dI| `7.089e-07`、
    max |dI0| `2.363e-07 p.u.`、max |dVUF| `2.586e-05`；接入前 0.6.4 无充电为
    `7.910e-07` / `1.967e-06` / `2.063e-07` / `2.586e-05`）。**这是「官方三线模型 + 官方节点子集」两侧对照，不是全模型、不是四线制**；
    不得写成「与官方 IEEE 123 一致」。阶段 1 官方全模型 OpenDSS 基线（单侧，`controlmode=off`，
    132 母线 / 126 线路 / 3 迭代、`max |I0| = 56.388417 A @ l115`、`VUF max = 1.143379 % @ 300`）
    与逐项数字见 `docs/evidence/2026-12-16-ieee123-baseline/`；2026-12-17 线路矩阵 cmatrix
    独立对照与 0.5% 缺口归因（估算）见 `docs/evidence/2026-12-17-ieee123-cmatrix/`；0.6.5
    相间充电 CMatrix 3×3 接入求解器与生成器（平衡 + 多负荷 ON/OFF 四组 PASS，tol `1e-3` 未改）见 `docs/evidence/2026-12-17-ieee123-cmatrix-solver/`；0.6.6 把 `Y3` 纳入 `network_io` JSON 往返并补齐单负荷子集 ON/OFF（三组子集口径一致），见 `docs/evidence/2026-12-18-ieee123-cmatrix-io/`。
    
  - 验收 ②③ 第二组（2026-12-16，E1，官方不平衡子集）：同一份官方三线模型只保留 18 个
    官方母线 / 17 条官方支路（`reg1a` + 16 条三相线路 / 开关）与一个官方单相 spot load
    `S66c`（75 kW + j35 kvar，Wye，Model=1，phase 3，母线 66），其余两侧禁用；两侧对照
    max \|dV\| `1.455e-06 p.u.` @150.3、max \|dI\| `1.013e-05 p.u.` @l64.3、
    max \|dI0\| `6.113e-07 p.u.` @l115、max \|dVUF\| `4.853e-05` 百分点 @150（容差 `1e-3`
    未变，cmatrix ON；0.6.6 补齐 ON/OFF 双跑，OFF 为 `1.456e-06` / `1.826e-06` / `6.088e-07` / `4.853e-05`，接入前 0.6.4 无充电为 `1.174e-05` / `8.161e-05` / `6.918e-07` / `4.853e-05`）；OpenDSS / MoonBit 最大 `VUF` `0.326454 %` / `0.326429 %` @66（OFF `0.326513 %` / `0.326487 %`；差 `2.573e-05`
    百分点），16 条线路 `I0` 两侧均 `0.016794`–`0.016795 p.u.` @ `94.608`–`94.609°`；
    `check_ieee123_imbalance.py` exit 0 PASS。**`VUF` 未达 ≥0.5 % 目标**（单个官方单相
    spot load 最大 75 kW 只能到 0.326 %，是平衡子集 `0.014733 %` 的约 22 倍；未换子集
    凑大，选型规则与原因见证据 README）。仍是官方三线模型 + 官方节点子集，**不是全模型、
    不是四线制**；证据见 `docs/evidence/2026-12-16-ieee123-imbalance/` 与 `docs/evidence/2026-12-18-ieee123-cmatrix-io/`。单负荷子集保留为对照算例，不改。
  - 验收 ②③ 第三组（2026-12-16，E1，官方多负荷不平衡子集）：按同一选型规则（Wye / Model=1 /
    三相母线 / 上游全为三相支路 / 不按 VUF 筛），在同相位 phase 1 全部 9 个合格官方单相
    spot load（`S1a, S7a, S42a, S49a, S51a, S52a, S53a, S60a, S63a`，275 kW）上取上游链并集：
    25 官方母线 / 24 官方支路（`reg1a` + 23 条三相线路 / 开关），其余两侧禁用；两侧对照
    max \|dV\| `5.455e-06 p.u.` @150.1、max \|dI\| `5.552e-06 p.u.` @l61.2、max \|dI0\|
    `5.584e-07 p.u.` @l115、max \|dVUF\| `1.819e-04` 百分点 @150（容差 `1e-3` 未变；
    cmatrix ON/OFF 四组 PASS，OFF 为 `5.456e-06` / `1.613e-06` / `5.375e-07` / `1.819e-04`）；
    OpenDSS / MoonBit 最大 `VUF` `0.433761 %` / `0.433610 %` @51（差 `1.516e-04` 百分点）；
    `check_ieee123_imbalance_multi.py` exit 0 PASS。**仍是规则内实测上限，未达 ≥0.5 %
    目标**：同相位 9 条已全用；跨相位加满 15 条合格负荷反而降到 `0.341140 % @63`（负序
    部分抵消）；其余 74 条官方单相负荷因 Delta（7）/ Model=2或5（24）/ 单相上游链或单相
    母线（43）被规则排除。证据见 `docs/evidence/2026-12-16-ieee123-imbalance-multi/`；
    cmatrix ON/OFF 对照与接入前后变化见 `docs/evidence/2026-12-17-ieee123-cmatrix-solver/`。
  - **M1a（① + ②③ 官方节点子集：平衡子集 + 多负荷不平衡子集；单负荷不平衡子集保留为对照）已交付；M1b（全模型 132 母线、全量 ②③）2026-12-19（0.6.9）已达标（max |dV| 5.486210e-06 p.u.@83.1 ≤5e-3，XFM1 Δ-Δ 1/1、RegControl 7/7、ZIP 32/32、源阻抗 1/1，7 抽头与 OpenDSS static 一致）**：历史缺口与
    补齐代价粗估见 `docs/ieee123-gap.md`（118 条线码线路 / 132 母线、
    7 台调节器与 7 个 `RegControl` 的官方参数映射、`XFM1` Δ-Δ 接线、91 条 Model=1/2/5 负荷，
    其中 ZIP 外部证据是 M6；路线 B 合计约 10–18 人日，本轮不实施）。
    ③ 的 `VUF` 已在**多负荷不平衡子集**上验证，规则内实测上限 `0.433761 %`（母线 51；两侧差
    `1.516e-04` 百分点），比平衡子集（`0.014733 %`）高约 29 倍、比单负荷子集（`0.326454 %`）
    高约 1.33 倍；但**仍未达到 ≥0.5 % 的目标**：同相位 9 条合格官方单相负荷已全用，跨相位
    加满 15 条降到 `0.341140 % @63`，全模型 `1.143379 %` 量级已在 0.6.7 阶段 1 基线确认（MoonBit 1.292173%@300），0.6.8 接入 ZIP 32/32 与源阻抗 1/1 后 MoonBit 1.191434%@300；0.6.9 接入 XFM1 Δ-Δ 与 RegControl 7/7 后全模型 max |dV| 5.486210e-06 p.u.@83.1（≤5e-3 达标）、max |dI| 2.412898e-05 p.u.@l115.3、VUF 差 1.555525e-04 pp@300（M1b 达标）；继续提高只能改选型
    规则或进 M1b 全模型。② 零序电流在两组不平衡子集上均非零且两侧一致（单负荷子集
    `0.016794 p.u.`，多负荷子集 `0.004547`–`0.062947 p.u.`）。
- 要补的模块：`dist/neutral.mbt` 由「一阶后处理近似」改为四线制节点方程（中性线阻抗逐段、
  中性点作为独立未知量）——**第 1 段已完成**；`dist/sweep.mbt` 支持 (3+1) 导线回代——**已完成**；
  新增 `dist/sequence.mbt` 的零序通路与接地方式建模——**已完成**；`cases/` 下补官方 IEEE 123
  的三线基线与零序/VUF 对照脚本——**M1a 三组子集已完成**（`scripts/check_ieee123_opendss.py`、
  `check_ieee123_subset.py`、`gen_ieee123_subset.py`、`check_ieee123_imbalance.py`、
  `gen_ieee123_imbalance.py`、`check_ieee123_imbalance_multi.py`、
  `gen_ieee123_imbalance_multi.py`、`dist/ieee123_subset.mbt`、`dist/ieee123_imbalance.mbt`、
  `dist/ieee123_imbalance_multi.mbt`、`examples/ieee123_subset_demo`、
  `examples/ieee123_imbalance_demo`、`examples/ieee123_imbalance_multi_demo`），
  **全模型剖面 M1b 已于 0.6.9 达标：XFM1 Δ-Δ 1/1、RegControl 7/7、ZIP 32/32、源阻抗 1/1，max |dV| 5.486210e-06 p.u.@83.1 ≤5e-3，max |dI| 2.412898e-05 p.u.@l115.3，VUF 差 1.555525e-04 pp@300，7 个最终抽头与 OpenDSS static 逐项一致（参见 §3 第 14 项与 §3.1.12）**。0.6.5 另已接入线路相间充电 CMatrix 3×3（`Y3` /
  `with_line_charging_matrix` / `dist/sweep.mbt`；`dist/charging_matrix_test.mbt` 5 条回归），
  在平衡与多负荷两组官方节点子集上 OpenDSS/本库 cmatrix ON/OFF 四组 PASS；0.6.6 又把 `Y3` 纳入 `dist/network_io.mbt` JSON 往返（`shunt_matrix` 非零才写、缺键零矩阵）并补齐单负荷子集 cmatrix ON/OFF 双跑（三组子集口径一致）；这只是已接入的一个模型
  能力，**M1b 全模型 0.6.9 已达标（按 max |dV| ≤5e-3 判据），M1 四条验收完成并移入 §3 第 14 项**。
- 卡在哪：官方 `IEEE123Master.dss` 是三线模型（`nphases=3`，无中性导体），只能用于 ②③；
  四线制的 ① 参考必须另建显式算例（已建）。M1a 用「官方节点子集」（平衡 + 不平衡）把
  ②③ 的 E1 先立住；
  M1b 已在 0.6.9 达标（`docs/ieee123-gap.md` 记录历史卡点与现时状态）：132 母线 / 126 line 元件
  （含 8 开关）/ 8 变压器（7 台调节器 + XFM1）/ 7 个 RegControl / 91 条负荷 / 4 组电容；
  XFM1 Δ-Δ 1/1、RegControl 7/7（本机 opendssdirect 0.9.4 静默拒绝 `controlmode=on`，两侧
  同口径 `controlmode=static`）、ZIP 32/32、源阻抗 1/1，max |dV| 5.486210e-06 p.u.@83.1 ≤5e-3，
  max |dI| 2.412898e-05 p.u.@l115.3，VUF 差 1.555525e-04 pp@300，7 抽头逐项一致。
  剩余限制：真秒级 Delay/TapDelay 时序属 M2；官方 123 仍为三线模型（不是四线制）。
- 验收判据（四条原文不变）：与 OpenDSS 对照——①逐中性线电流一致（容差 `3e-4 p.u.` 量级）；
  ②对称分量分解后零序电流一致；③三相不平衡工况下 VUF 一致；④不接受用 33 节点或星形等效代替。
  口径修正（2026-12-16）：① 的参考是**显式四线制算例**（参考解由 OpenDSS 求解、网络数据由
  本仓构造）；②③ 才用**官方 IEEE 123 三线模型**，且必须写成「同一份三线模型两侧对照」，
  不得写成「与官方 IEEE 123 的四线制一致」。2026-12-16 补记：②③ 的 E1 当前口径是
  **官方三线模型 + 官方节点子集**（M1a），全模型（M1b）当时未做（2026-12-18 0.6.7 阶段 1 已载入并自洽求解，阶段 2 对照未达）；2026-12-16 再补：②③ 的 E1
  有平衡子集（`{150,150r,149,1}`）、单负荷不平衡子集（`S66c`，对照）与多负荷不平衡子集
  （9 条 phase-1 负荷）三组，仍是官方节点子集，全模型（M1b）当时未做（0.6.7 阶段 1 已载入并自洽求解，阶段 2 对照未达）。2026-12-17 再补：
  线路相间充电 CMatrix 3×3 已接入求解器与生成器，并在平衡 / 多负荷不平衡子集上
  OpenDSS/本库 cmatrix ON/OFF 四组 PASS（tol `1e-3` 未改）；仍只是官方节点子集，
  全模型（M1b）当时未做；2026-12-18 再补：0.6.6 把 `Y3` 纳入 `network_io` JSON 往返并补齐单负荷子集 cmatrix ON/OFF（三组子集口径一致）；2026-12-18 0.6.7 已把**全模型 M1b 阶段 1 载入并自洽求解（部分接入），阶段 2 对照未达**（未达 0.5%，M1b 未完成）；2026-12-18 0.6.8 接入 ZIP 32/32 与源阻抗 1/1（阶段 2 第一块），趋势差值缩小但仍在 0.5% 之外；2026-12-19 0.6.9 接入 XFM1 Δ-Δ 1/1 与 RegControl 7/7，两侧 `controlmode=static` 同口径下 max |dV| 5.486210e-06 p.u.@83.1 ≤5e-3（M1b 达标），7 抽头逐项一致，M1 完成并移入 §3 第 14 项。
- 本轮（0.6.9）已做 M1b 达标：XFM1 Δ-Δ 1/1、RegControl 7/7、ZIP 32/32、源阻抗 1/1 全量接入（同口径 `controlmode=static`，max |dV| 5.486e-6 p.u.@83.1 ≤5e-3）；剩余非本轮：真秒级 Delay/TapDelay（M2）；本轮不改
  放宽容差、不改既有 `KNOWN-DIFFERENCE`，也不把 M1 升到 §3「已支持」。
- 2026-12-19（0.6.10）：IEEE 123 两种口径并列达标（口径 A 闭环 `controlmode=static` max |dV| 5.486210e-06 p.u.@83.1；口径 B 防御性 `controlmode=off` + 仅补 XFM1 Δ-Δ + 固定 tap=1 max |dV| 2.464782e-03 p.u.@114.1，均 ≤5e-3；口径 B 的 max |dI|/VUF 仍是 0.6.8 残差，结论严格限定为 max |dV| 判据）；第二非 123 算例 IEEE 34 Mod 2 已纳入 §3 第 15 项；IEEE 123 第二参照保持 OpenDSS（pandapower 不能表达 123 的逐项清单见 `docs/PANDAPOWER-123.md`），已有 IEEE 33 / IEEE 13 pandapower 对照口径不变。

**M2 调压器真秒级时序与分接头机械约束（2027-01-01 0.6.20 发布达标并移入 §3 第 20 项；以下为关闭历史）**
- 现状（2026-12-31，0.6.19）：库内离散事件定时闭环 `dist/regcontrol_timing.mbt`
  （`run_regcontrol_timed` / `TimedRegControlRun` / `TimedTapEvent` / `TimedControlStop`）：
  按 `dt_sec = Δt` 与 `horizon_sec` 推进，把 `delay_sec` / `tap_delay_sec` 用
  `ceil(seconds/Δt)` 落到采样拍；0.6.19 修复同拍控制迭代：同一 tick 内动作后
  重解并重新采样所有控制器（与 OpenDSS `SolveSnap` 同口径），因其他控制器动作
  刚出带的控制器 Delay 从本拍起算。白盒 5 条（`dist/regcontrol_timing_test.mbt`，
  0.6.19 时四后端 284/284；0.6.20 当前 294/294），新增 1 条锁定 IEEE 34 同拍重采样与 `creg1c 4->5` t=49 s、
  `creg1b 4->5` t=67 s。
- 2026-12-31（0.6.15）重新探查（`scripts/probe_ieee34_timing_opendss.py`，无桩，
  证据 `docs/evidence/2026-12-31-m2-timing-probe/`）按 OpenDSS 源码确认正确时间步
  用法（先 `set mode=daily` 再 `set stepsize=1s`、`set number=1`、`set controlmode=time`，
  因 `Set_Mode` 会重置 ControlMode）并显式把内置 `LoadShape.default.PMult` 由默认
  0.677 改为全 1.0；旧实现 58/60 事件时刻一致（2/60 因动作后未同拍重采样早 1 s）。
- 2026-12-31（0.6.19）严格对照：新增 `scripts/check_ieee34_timing_opendss.py`
  （opendssdirect 0.9.4，无桩，exit 0；`examples/ieee34_timed_demo` 对 OpenDSS 预置
  t=0 采样后的 daily 时间轴），60/60 事件（时刻 + 控制器 + 起止档位，零偏移）
  严格一致，终态 `13/5/5/12/13/12` 一致；标准 daily 因 `SolveDaily` 首次 Solve 在
  t=1 s，统一 +1 s 时间戳原点下同样 60/60 一致；证据
  `docs/evidence/2026-12-31-m2-timing-strict/`、`docs/VERIFICATION.md` §3.10。
- 2027-01（0.6.20）P1 时变负荷曲线：新增 `dist/timed_load_profile.mbt`
  （`TimedLoadInterp::{PiecewiseConstant, Linear}`、`TimedLoadPoint`、
  `TimedLoadProfile`，秒级时间点、严格递增与非负有限倍率校验、首尾钳制）与
  `run_regcontrol_timed_with_profile`；每个采样拍按 `profile.multiplier_at(tick·Δt)` 缩放
  星形负荷 `s` 与三角支路 `s_delta`（含 `LoadZip`，不动并联导纳/线路/源），重解后再评估，
  保留 0.6.19 同拍控制迭代与 Delay 起算；旧入口 `run_regcontrol_timed` 行为/结果/API 不变。
  白盒 4 条（`dist/regcontrol_load_profile_test.mbt`）锁定校验、分段/线性边界、
  非平凡负荷改变事件与确定性；严格外部对照 `scripts/check_ieee34_timing_profile_opendss.py`
  （opendssdirect 0.9.4，无桩，exit 0）在预采样 t=0 daily 1 s 时间轴、
  线性剖面 1.0→0.85（60 s 后保持）下 **46/46 事件（时刻+控制器+起止档位）零偏移一致**，
  终态 `10/4/3/10/9/10` 一致；证据 `docs/evidence/2027-01-m2-load-profile/`、
  `examples/ieee34_timed_profile_demo`、`docs/VERIFICATION.md` §3.12。
- 2027-01（0.6.20）P2 分接头机械寿命模型：新增 `dist/tap_life.mbt` 的
  `TapLifeModel`（`life_operations` / `wear_budget` / `wear_per_operation`）与纯值状态
  `TapLifeState`（`apply_operation` 先查次数上限；磨损预算 `<= 0` 或当前磨损已达/超过预算
  时任何动作都返回 `WearBudgetExhausted`；正预算允许恰好用完、容差为 `1e-12 * wear_budget`
  相对预算本身并钳制到预算；越界拒绝且状态不变；拒绝原因 `TapLifeExhausted`，剩余次数 /
  磨损 / 寿命比例读数）；白盒 6 条（`dist/tap_life_test.mbt`）覆盖非法参数、两个预算耗尽
  前后与边界、零预算+极小磨损拒绝、<1 预算相对容差边界、拒绝不改状态、与
  `max_tap_operations`（单次仿真上限）的区别；`examples/tap_life_demo` 可复现实测（模型 A
  7 允许/6 拒绝、模型 B 10/3）；证据 `docs/evidence/2027-01-m2-tap-life/`、
  `docs/VERIFICATION.md` §3.13。
  **边界**：本项目公开定义的工程近似模型，不冒充 OpenDSS/IEC 标准语义，不推翻既有对照；
  `TapLifeModel` / `TapLifeState` 是独立纯值模型，需调用方手动逐个动作调用 `apply_operation`
  接入，`run_regcontrol_timed*` 当前不会自动受机械寿命约束。
- 结论（2027-01 0.6.20）：原「动作时刻 + 档位逐次一致」严格判据在恒定快照 60/60
  与时变负荷剖面 46/46 均达到，时变负荷曲线与机械寿命模型两项完成且有证据；但 0.6.19
  已发布包不含这两项，M2 已随 0.6.20 发布并移入 §3 第 20 项（同步
  全套文档）。边界如实保留：负荷倍率为全局统一倍率（非逐负荷/逐相分配、无时变电容/源、
  无 EMT/动态），机械寿命模型为项目工程近似（非外部标准），且是独立纯值模型，需调用方
  手动逐个动作接入，`run_regcontrol_timed*` 当前不会自动受机械寿命约束。

- 2027-01-02 维护加固（0.6.21，0.6.21，未改已发布 0.6.20）：新增分段常数（阶跃）负荷剖面示例
  `examples/ieee34_timed_step_demo` 与严格外部对照 `scripts/check_ieee34_timing_step_opendss.py`
  （opendssdirect 0.9.4，无桩，exit 0）：`1.0`（0..40 s）→ `0.93`（40..80 s）→ `0.86`（80..120 s），
  **53/53 事件零偏移一致**、终态 `11/4/4/9/10/11` 一致（区别于恒定 60/60 与线性 46/46，
  旧脚本/判定/证据不改）；补边界与鲁棒性白盒 6 条（294 → 300），首轮审查未改实现代码；
  随后定位并修复升台阶探索曲线的 OpenDSS TIMEDRIVEN 队列语义缺陷（旧简化 pending 模型未建模无句柄 TapDelay 后续项；A 75/75、B 68/68、受控扰动均一致，旧 60/60、46/46、53/53 判定/容差/证据不变），新增回归白盒 1 条，四后端 300 → 301/301；
  证据 `docs/evidence/2027-01-m2-hardening/`、`docs/evidence/2027-01-m2-hardening/upstep-probe/`（诊断记录、非通过性门禁）、`docs/VERIFICATION.md` §3.14。

- 2027-01-02 0.6.22：新增定时闭环显式机械寿命约束入口 `run_regcontrol_timed_with_life`（恒定）与
  `run_regcontrol_timed_with_profile_and_life`（带剖面），`life_states : Array[TapLifeState]` 长度必须与
  `specs` 一致；每次改档前调用 `apply_operation`，拒绝不改档 / 无事件 / `operations` 不增 / 状态不变，
  记录 `TimedLifeRejection` 并令该控制器终止（`LifeOperationBudgetExhausted` / `LifeWearBudgetExhausted`，
  不复用 `OperationLimitReached`）；各控制器独立，返回寿命状态可跨多次仿真保存复用；旧入口签名/行为/结果
  不变（新字段 `life_enabled` / `life_states` / `life_rejections` 为 `false` / `[]` / `[]`）；新增白盒 11 条
  （`dist/regcontrol_timing_life_test.mbt`，四后端 301 → 312/312）、示例 `examples/ieee34_timed_life_demo`、
  证据 `docs/evidence/2027-01-02-m2-tap-life-timed/`、§3.15；旧入口仍由调用方手动接入寿命状态，新显式入口
  自动应用寿命约束；机械寿命仍是项目工程近似，非 OpenDSS/IEC 标准语义，不声称任意阶跃曲线一致。

**M3 RegControl 的 CT rating 直读（2026-12-31，0.6.16 达标关闭并移入 §3 第 17 项）**
- 原缺口（历史）：原先按属性名查 `dir(dss.RegControls)` 未见 `CTRating`，以为内部系数不可读，
  只能由停位反推 k（区间 4.28–6.85，`scripts/derive_regcontrol_ct_scale.py`）。
- 已达成（2026-12-31，0.6.16）：核对 OpenDSS 源码确认内部字段 `TRegControlObj.CTRating`
  的 DSS 属性名就是 `CTPrim`（`PropertyOffset[ord(TProp.ctprim)] := ptruint(@obj.CTRating)`，
  `Sample` 用 `ILDC := I_winding / CTRating`）；本机 opendssdirect 0.9.4 的
  `RegControls.CTPrimary()` 与 `? regcontrol.<name>.ctprim` 直读 IEEE 13 3×700 A、
  IEEE 34 6×100 A，与台账/剖面常数一致。用直读值按 OpenDSS 自身公式精确重建
  `Vcontrol = V_wdg/PTRatio + (R+jX)(I_wdg/CTRating)`，static 停位处 9/9 落入
  `[VReg−Band/2, VReg+Band/2]`（反事实按 CT 二次电流 0/9、原始安培 0/9）；直读精确
  模长差 5.476/3.551/5.542 V 落入 §3.6.1 反推 drop 区间 3/3（k 6.450/5.717/6.206
  落入 [4.50,6.85]/[2.54,5.76]/[4.28,6.52]）；用直读值重做 §3.6 第五组对照数字不变
  （OpenDSS +9/+6/+9 vs 本库 +8/+5/+7，max 2 档 / 1.239e-2 p.u.，仍 `KNOWN-DIFFERENCE`，
  不改旧判定）。`scripts/check_regcontrol_ct_rating_opendss.py`；白盒 1 条（281→282）；
  证据 `docs/evidence/2026-12-31-m3-ct-rating/`、`docs/VERIFICATION.md` §3.6.2。

**M4 pandapower 第二层升格为可采纳证据**
- 缺：pandapower 侧标量序分量线路无法表达 3×3 相阻抗、无分相 shunt、无开相开关。
- 卡在哪：上游表达能力；当前残差 `1.236e-2 p.u. / 0.548°` 已书面归因。
- 验收判据：残差进入 OpenDSS 既有口径（`3.0e-4 p.u. / 0.02°`）以内，且不靠放宽容差。
- 本轮不做：同上。

**M5 OLTC 控制器的外部对照（2026-12-31，0.6.18 达标关闭并移入 §3 第 19 项）**
- 原缺口（历史）：`dist/oltc.mbt` 的档位控制器（死区、限位、最大动作次数）只有解析单测，
  没有任何第三方对照或实测目录。
- 已达成（2026-12-31，0.6.18）：新增原创合成两母线 OpenDSS 算例
  `cases/oltc/oltc_{raise,raise_one_move,lower,limit_high,limit_low}.dss`（源 100 kVA /
  230 V LN、变压器 0.03+j0.05 p.u.、负荷 0.28+j0.09 p.u.、档位 −6…+6 每档 2%，
  `RegControl` winding=2、PTRatio=1、R=X=0 无 LDC、MaxTapChange=1、`controlmode=static`）
  与 MoonBit `examples/oltc_opendss_demo`（`run_oltc`）同网同参数。
  `scripts/check_oltc_opendss.py`（opendssdirect 0.9.4 实测，无桩，exit 0）：
  5 场景终档均一致（raise +2、raise_one_move +1、lower −2、limit_high +6、
  limit_low −6，档位差 0 档），受控母线 max `|dV| = 3.272e-03 p.u.` ≤ `0.02 p.u.`
  （原判据，未放宽）；死区、上下限与 max_moves=1 场景均覆盖。新增白盒 1 条
  （`dist/oltc_test.mbt`，282→283）；`docs/VERIFICATION.md` §3.11；证据
  `docs/evidence/2026-12-31-m5-oltc/`；新脚本已加入 CI examples job。
- 边界：合成平衡两母线、恒功率、无 LDC、稳态；OpenDSS 无等价累计调档次数上限，
  max_moves 耗尽、ZIP / WorstPhase / 缺相拒绝属库内扩展由白盒锁定；不覆盖真秒级时序（M2）。

**M6 ZIP 静态负荷的外部对照（2026-12-31，0.6.14 达标关闭并移入 §3 第 16 项）**
- 原缺口（历史）：恒阻抗 / 恒电流分量只有解析单测；OpenDSS 侧的 IEEE 13 负荷
  （model2/model5）在既有对照里被统一展平为恒功率，ZIP 没有被外部验证过。
- 已达成（2026-12-31，0.6.14）：新增独立官方 ZIP 剖面 `case_ieee13_zip_profile()`
  与 `cases/ieee13/IEEE13-series-zip.dss`，按 `cases/ieee13/IEEE13-official.dss` 与
  opendssdirect 回读参数把 646/652（model=2 恒阻抗）与 692/611（model=5 恒电流）
  两侧同指数同比例接入（v0 按电压基准推导：三角 √3、星形 2.4/(4.16/√3)），其余
  负荷保持 model=1；`scripts/check_ieee13_zip_opendss.py` 比较 32 个带电相，
  max |dV| `3.476e-05 p.u.@611.3` ≤ `3.0e-4 p.u.` 判据达标（相角 `7.522e-04°`
  仅报告；ZIP 相对展平效果两侧 `4.318e-03` / `4.314e-03 p.u.`，非空过）；证据
  `docs/evidence/2026-12-31-ieee13-zip-m6/`、`docs/VERIFICATION.md` §3.1.14。
- 历史验收判据：两侧同为 ZIP（同指数、同比例）时逐相电压 `3.0e-4 p.u.` 以内。
  既有星形 / 三角剖面与旧输入不改（仍按恒功率 model=1 展平）。

**M7 中性点位移近似（本轮并入 M1）**
- 现状：`dist/neutral.mbt` 是「中性线阻抗 + 电流」的一阶后处理近似，只有解析单测。
- 归并理由：它的正确替换就是四线制节点方程（M1），单独留一条会与 M1 权重叠。

**M8 第五组对照的同馈线变体（替代判据）（2026-12-31，0.6.17 达标关闭并移入 §3 第 18 项）**
- 原缺口（历史）：现有第五组对照两侧下游不是同一张网（MoonBit 旁路 xfm1 与 634
  负荷、三角负荷展平为星形；OpenDSS 为完整官方馈线），「档位相等」不是良定义命题。
- 已达成（2026-12-31，0.6.17）：新增同馈线 OpenDSS 变体
  `cases/ieee13/IEEE13-series-regcontrol.dss`（与 `IEEE13-series-reg.dss` 同一张网，
  差异仅为三行 `RegControl` 与 `controlmode=static` 控制块）：源 650、xfm1/634 旁路、
  671/692 三角负荷展平星形、646 不挂负荷、线路充电不投；三台 `RegControl` 用台账参数。
  `scripts/check_ieee13_regcontrol_samefeeder_opendss.py` 两侧同口径重跑：OpenDSS 停位
  `8/5/7` = MoonBit `8/5/7`（3 相 **0 档差**），受控母线 rg60 max `|dV| = 9.251e-06 p.u.`
  ≤ `3.0e-4 p.u.`（判据原文，未放宽容差），MoonBit 三相全部入带、9 次求解；
  M8 原判据满足。旧全馈线对照（§3.6）仍判 `KNOWN-DIFFERENCE`、数字与回归上界
  `2 档 / 0.02 p.u.` 不改；`docs/VERIFICATION.md` §3.6.3；证据
  `docs/evidence/2026-12-31-m8-samefeeder/`；新脚本已加入 CI examples job。

## 6. 永久非目标

- **环网 / 弱环网 / 多电源并列 / 网络重构**：定位是辐射配电网。
- **PV 节点与发电机无功限值、OPF**：本库不做发电侧优化。
- **Newton-Raphson 主求解器与连续潮流（电压崩溃裕度）**：前推回代是本库的求解路径。
- **动态、暂态、谐波**：静态潮流内核。
- **分配器累计分配量与分配次数**：MoonBit 运行时未暴露分配计数接口（143 个 `.mbti`
  检索命中 0），本库**不引入自建分配器**来伪造该指标——这是**永久证据缺口**，
  替代证据是 RSS 三项（`6.621–11.754 MiB`、底噪 `7.234 MiB`、5000 节点净增量 `+4.520 MiB`）。
- **与外部工具的墙钟 / 内存横向排名**：基准网架是仓内合成馈线，外部侧没有同拓扑、
  同命令、同采样的 harness，口径不可比。
- **取代 OpenDSS / pandapower 等系统级工具**：本库是库，不是工具链替代品。

## 7. 引用规则

1. 能力状态只在 §3 / §5 / §6 定义。其它文件写「见 `docs/SCOPE.md`」，不再列清单。
2. 三算例的数字只在 §4 出现；README、README_EN、DELIVERY、ROADMAP 的**对外表述**
   只引用不复述。`docs/VERIFICATION.md` §3.7 / §3.8 / §5 保留推导与容差依据——那是本表的
   **来源**而不是副本；但 §3.0 的层口径与文件头的摘要句只写指针。
3. 改状态（升级 / 降级）是一次显式动作：改本文件、同步 `docs/ROADMAP.md` 的对应行，
   并在 CHANGELOG 里记一句；不允许在两处各写一半。
4. 本文件不记录发布事项（版本、tag、Release），那部分在 `docs/ROADMAP.md` 末尾两行。
