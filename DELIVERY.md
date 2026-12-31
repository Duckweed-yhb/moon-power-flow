# 发布与验证

## 安装

```sh
moon add Duckweed/moon-power-flow@0.6.13
```

安装锚点更新为 `0.6.13`（2026-12-31 当天发版：tag `v0.6.13` 与 Mooncakes 同点；`0.6.12` 及之前已发布包与 tag 不变）：`0.6.13` 新增 M2 库内秒级定时控制 API `run_regcontrol_timed`（`dist/regcontrol_timing.mbt`：Δt 采样网格上的 Delay/TapDelay 事件、每事件一档、分接头动作次数上限与 `OperationLimitReached`）与 4 条白盒测试（273 → 277）；**OpenDSS 时序对照未完成**如实记录（M2 仍在 `docs/SCOPE.md` §5）；修复 `docs/ROADMAP.md` 第 27/29 行旧注；证据 `docs/evidence/2026-12-31-m2-timing/`；未改求解器、容差、算例或既有判定。`0.6.12` 仅修正控制语义文档口径（不改求解器、容差、算例与任何判定数字）：`docs/VERIFICATION.md` §3.9 统一为库对外声明行为只指 `run_regcontrol`、`run_regcontrol_opendss_static` 仅为 OpenDSS 静态队列跨实现对照适配（`case_ieee34_regulated` 调用它只为复现对照），修正 IEEE 34 表「生产路径」标签并同步证据目录标签文字（原始输出/数字未改）；复跑 max |dV| 仍 5.486210e-06 / 1.730434e-05；四后端仍 273/273。`0.6.11` 仅文档与忽略规则（不改求解器、容差、算例）：`.gitignore` 忽略 `.openseek/`；`docs/VERIFICATION.md` §3.9 写清两个控制入口 `run_regcontrol`（库声明行为）与 `run_regcontrol_opendss_static`（仅跨实现对照）的职责、差异与 IEEE 123/34 抽头实测（123 两路径相同 `6/0/2/0/10/4/6`；34 原路径 `14/5/5/13/13/12` vs OpenDSS 静态队列 `13/5/5/12/12/12`）；复跑确认 max |dV| 仍为 5.486210e-06 / 1.730434e-05；四后端仍 273/273。`0.6.10` 并列补齐三件事：IEEE 123 全模型两种口径都达标（闭环 `controlmode=static` max |dV| 5.486210e-06 p.u.@83.1；防御性固定档位 `controlmode=off` + 仅补 XFM1 Δ-Δ + 固定 tap=1 max |dV| 2.464782e-03 p.u.@114.1，均 ≤5e-3，达标不依赖闭环调压口径；口径 B 的 max |dI|/VUF 仍是 0.6.8 残差，结论严格限定为 max |dV| 判据；证据 `docs/evidence/2026-12-19-defensive-xfm1-off/`）；第二非 123 算例 IEEE 34 Mod 2（56 母线 / 51 线路 / 8 变压器 / 6 RegControl / 38 负荷 / 2 电容，两侧 `controlmode=static`，6 抽头 `13/5/5/12/12/12` 逐项一致，max |dV| 1.730434e-05 p.u.@890.1 ≤5e-3 PASS、max |dI| 2.950491e-03 p.u.@l5.1、max |dVUF| 1.564627e-04 pp@888，证据 `docs/evidence/2026-12-19-ieee34/`）；第二参照说明 `docs/PANDAPOWER-123.md`（pandapower 不能表达 123，已有 IEEE 33 / IEEE 13 对照口径不变）；四后端 273/273。`0.6.9` 完成 IEEE 123 全模型 M1b：XFM1 Δ-Δ/零序阻断 1/1 + RegControl 闭环 7/7（两侧同口径 `controlmode=static`，7 个最终抽头与 OpenDSS 一致 `6/0/2/0/10/4/6`；MoonBit 10 迭代/控制 5 轮、max |I0| 58.849010 A@l115、VUF max 1.061458%@160；趋势 max |dV| 5.486210e-06 p.u.@83.1 ≤5e-3（**M1b 达标**）、max |dI| 2.412898e-05 p.u.@l115.3、VUF 差 1.555525e-04 pp@300；证据 `docs/evidence/2026-12-19-xfm1-regcontrol/`；旧值并列见 `previous_0_6_8`）；`0.6.8` 接入 IEEE 123 全模型 M1b 阶段 2 第一块 Model=2/5 ZIP 电压敏感 32/32 + 源串联阻抗 1/1（系数与 R1/X1 取自 opendssdirect，`tol=1e-10` 未改，根母线 150 不再理想 1.0；MoonBit 10 迭代、max |I0| 58.269580 A@l115、VUF max 1.191434%@300；OpenDSS 3 迭代 56.388417 A@l115 / 1.143379%@300；趋势 max |dV| 1.695597e-2 p.u.@610.1、max |dI| 9.739914e-3 p.u.@l115.1、VUF 差 4.919258e-2 pp@95，较 0.6.7 缩小但**仍在 0.5% 之外，M1b 未完成**；剩余部分接入 RegControl 闭环 0/7、XFM1 Δ-Δ 0/1；证据 `docs/evidence/2026-12-18-ieee123-zip-source/`）；`0.6.7` 载入官方 IEEE 123 全模型 M1b 阶段 1 并自洽求解
`v0.6.4` 不变：0.6.4 新增线路矩阵 cmatrix 独立对照、修复平衡子集 `sw1` 放大 1000 倍 bug、
补齐 0.5% 缺口归因估算与日期纠正；`0.6.7` 载入官方 IEEE 123 全模型 M1b 阶段 1 并自洽求解（132 母线 / 126 line 元件含 8 开关 / 8 变压器（7 调节器 + XFM1）/ 7 RegControl / 91 负荷 / 4 电容；MoonBit 12 迭代、max |I0| 63.460822 A@l115、VUF max 1.292173%@300；OpenDSS 3 迭代 56.388417 A@l115 / 1.143379%@300；趋势 max |dV| 2.089094e-2 p.u.@610.1、max |dI| 5.017342e-2 p.u.@l115.1、VUF 差 1.487944e-1 pp@300，**未达 0.5%，M1b 未完成**；部分接入 RegControl 闭环 0/7、Model=2 17 + Model=5 15 恒功率、XFM1 Δ-Δ 0/1、源阻抗 0/1；证据 `docs/evidence/2026-12-18-ieee123-full-load/`）；`0.6.6` 新增 `Y3`/`shunt_matrix` JSON 往返（`dist/network_io.mbt`，2 条新单测）与单负荷不平衡子集 `S66c` cmatrix ON/OFF 双跑（三组子集口径一致，证据 `docs/evidence/2026-12-18-ieee123-cmatrix-io/`）；`0.6.5` 新增 IEEE 123 线路相间充电 CMatrix 3×3 接入
求解器与生成器（`Y3` / `with_line_charging_matrix` / `sweep` 回代）、`dist/charging_matrix_test.mbt`
5 条回归测试与 `docs/evidence/2026-12-17-ieee123-cmatrix-solver/`；`0.6.3` 的已发布包与 tag
`v0.6.3` 不变：多负荷不平衡子集 9 条 phase-1 负荷、25 母线 / 24 支路）。所以本文下面的实测数字
（含四后端 `277/277`（0.6.10–0.6.13）、M1 四线制内核与 IEEE 123 官方节点子集平衡 + 单负荷不平衡 + 多负荷不平衡
三组 E1（单负荷已含 cmatrix ON/OFF 双跑：ON max |dV| `1.455e-06 p.u.`、max |dI| `1.013e-05 p.u.`，OFF `1.456e-06` / `1.826e-06 p.u.`，接入前 `1.174e-05` / `8.161e-05 p.u.`），以及平衡子集 cmatrix ON max |dV| `7.919e-07 p.u.`、max |dI| `7.091e-07 p.u.`；0.6.7 全模型 M1b 阶段 1 已载入并自洽求解；0.6.8 接入 ZIP 32/32 + 源阻抗 1/1，阶段 2 趋势对照 max |dV| `1.695597e-02 p.u.`@610.1、max |dI| `9.739914e-03 p.u.`@l115.1、VUF 差 `4.919258e-02` 百分点@95（0.6.7 为 `2.089094e-02` / `5.017342e-02` / `1.487944e-01`），缩小但仍在 0.5% 之外；0.6.9 接入 XFM1 Δ-Δ 1/1 与 RegControl 7/7 后（两侧 `controlmode=static`）max |dV| `5.486210e-06 p.u.`@83.1、max |dI| `2.412898e-05 p.u.`@l115.3、VUF 差 `1.555525e-04` 百分点@300，**按 max |dV| ≤5e-3 判据 M1b 达标**，最终抽头与 OpenDSS 逐项一致；0.6.10 防御性固定档位口径 max |dV| 2.464782e-03 p.u.@114.1（两种口径均 ≤5e-3）与 IEEE 34 Mod 2 max |dV| 1.730434e-05 p.u.@890.1 / 6 抽头一致）
对应 `0.6.13`。

## 从源码复现

在仓库根目录检查格式、编译并运行测试：

```sh
moon fmt --check
moon check --target native --deny-warn
moon test --target native
```

## 查看馈线调档轨迹

```sh
moon run examples/dist_demo --target native
```

示例在三相辐射状馈线上逐档求解电压，输出末端各相的供电状态和功率平衡残差。运行 `moon run examples/oltc_zip_demo --target native` 可比较不同 ZIP 负荷下的调压结果。

## 复现时间序列与风险报告

```sh
moon run examples/profile_demo --target native
```

示例输出统一负荷倍率序列、带时间标签的节点级快照、逐步 CSV 和风险摘要 CSV。2026-12-31 本机实测 Native、JavaScript、Wasm、Wasm-GC 四后端均为 277/277（0.6.13 新增 4 条定时控制测试 `dist/regcontrol_timing_test.mbt`；0.6.11 / 0.6.12 未改测试）（`0.5.0` 发布时点为 244，其后 M1 第 1 段新增 5 条四线制测试、0.6.4 新增 1 条 `sw1` 换算回归测试 `dist/ieee123_cmatrix_test.mbt`、0.6.5 新增 5 条 `dist/charging_matrix_test.mbt`、0.6.6 新增 2 条 `Y3` JSON 往返测试 `dist/network_io_test.mbt`、0.6.7 新增 2 条 IEEE 123 全模型计数/自洽求解测试、0.6.8 新增 3 条 ZIP 系数/恒阻抗低压功率/源阻抗根母线测试、0.6.9 新增 7 条 XFM1 Δ-Δ/零序阻断与 RegControl 闭环白盒测试、0.6.10 新增 4 条 IEEE 34 Mod 2 测试 `dist/ieee34_test.mbt`；js 后端需先把 node 目录加入 PATH）；OpenDSS 对照本机已跑通（2026-12-19 全量重跑 19 个 `check_*.py` 全部 exit 0（含新增 IEEE 34 Mod 2 与 IEEE 123 防御性口径），其中 IEEE 123 三个子集脚本均为 cmatrix ON/OFF 同模式配对，全模型脚本两侧同口径 `controlmode=static`；0.6.9 接入 XFM1 Δ-Δ + RegControl 7/7 后 max |dV| 5.486210e-6 p.u.@83.1 / max |dI| 2.412898e-5 p.u.@l115.3 / VUF 差 1.555525e-4 pp@300，按 max |dV| ≤5e-3 判据 M1b 达标；0.6.10 两种口径并列达标：A 5.486210e-6 p.u.@83.1、B 2.464782e-3 p.u.@114.1，并新增 IEEE 34 Mod 2 max |dV| 1.730434e-5 p.u.@890.1 PASS），环境与最大误差见 `docs/VERIFICATION.md` §3.1 / §3.1.3 / §3.1.4 / §3.1.5 / §3.1.6 / §3.6（第五组 RegControl 与 pandapower 第二层均判 `KNOWN-DIFFERENCE`、非通过性证据）；M1 第 1 段显式四线制内核、验收 ① 显式四线制参考算例与验收 ②③ IEEE 123 官方节点子集（平衡子集 + 单负荷不平衡 S66c（0.6.6 补齐 cmatrix ON/OFF：ON 1.455e-6 / 1.013e-5 / 6.113e-7 p.u. / VUF 4.853e-5 pp；OFF 1.456e-6 / 1.826e-6 / 6.088e-7 / 4.853e-5；接入前 1.174e-5 / 8.161e-5 / 6.918e-7 / 4.853e-5，max |dV| 与 max |dI| 降约 8.1×），最大 VUF OpenDSS 0.326454%/MoonBit 0.326429% @66 + 多负荷不平衡 9 条 phase-1 负荷、最大 VUF OpenDSS 0.433761%/MoonBit 0.433610% @51，均未达 0.5% 目标；后者为规则内上限）对照已交付（M1a 完成；M1b 全模型阶段 1 已载入并自洽求解，阶段 2 对照未达，M1b 未完成，见 `docs/ieee123-gap.md`）；2026-12-18（0.6.7）全模型阶段 1 载入与自洽基线：132 母线 / 126 line 元件含 8 开关 / 8 变压器（7 调节器 + XFM1）/ 7 RegControl / 91 负荷 / 4 电容，MoonBit 12 迭代（solver max |dV| 7.079e-11 p.u.）、max |I0| 63.460822 A@l115、VUF max 1.292173%@300，OpenDSS 3 迭代 56.388417 A@l115 / 1.143379%@300，趋势 max |dV| 2.089094e-2 p.u.@610.1、max |dI| 5.017342e-2 p.u.@l115.1、VUF 差 1.487944e-1 pp@300，**未达 0.5%，M1b 未完成**，部分接入 RegControl 闭环 0/7、Model=2 17 + Model=5 15 恒功率、XFM1 Δ-Δ 0/1、源阻抗 0/1，证据 `docs/evidence/2026-12-18-ieee123-full-load/`；2026-12-17 线路相间充电 CMatrix 3×3 已接入求解器与生成器（`Y3`/`with_line_charging_matrix`/`sweep` 回代），平衡子集与多负荷子集上 OpenDSS/本库 cmatrix ON/OFF 各跑一次四组 PASS（tol 1e-3 未改；平衡子集 ON max |dV| 7.919e-7、max |dI| 7.091e-7 p.u.、max |dVUF| 2.586e-5 pp；多负荷子集 ON max |dV| 5.455e-6、max |dI| 5.552e-6 p.u.、max |dVUF| 1.819e-4 pp，max |dI| 较接入前下降约 8.3 倍）见 `docs/evidence/2026-12-17-ieee123-cmatrix-solver/`；2026-12-18（0.6.6）把 `Y3` 纳入 `network_io` JSON 往返（`shunt_matrix` 非零才写、缺键零矩阵）并补齐单负荷不平衡子集 cmatrix ON/OFF 双跑（三组子集口径一致，tol 1e-3 未改），证据见 `docs/evidence/2026-12-18-ieee123-cmatrix-io/`；2026-12-16 只读 cmatrix 独立对照（126 条线路 R/X/C 导出；`dist/` 26 条 / 246 元素修复后最大差 4.992e-13 p.u.；修复平衡子集 `sw1` 放大 1000 倍 bug，max |dV| 7.795e-6→7.910e-7 p.u.）与 0.5% 缺口归因估算（主因其余 82 条负荷 + 拓扑约 94%，非实测）见 `docs/evidence/2026-12-17-ieee123-cmatrix/`；与 pandapower 的对照分两层，层口径与**三个同解算例的唯一口径表**只在 `docs/SCOPE.md` §4 出现一次，本节不复述数字；能力状态与边界同样以 `docs/SCOPE.md` 为准。上面全部数字对应源码树 HEAD 与 `0.6.7` 源码树（本地提交，未 tag/publish；`0.6.5` / `0.6.4` / `0.6.3` 已发布包不变）。`scan_single_phase_outages` 形成逐支路、逐相的 N-1 开相风险清单：按场景分级（拒绝/未收敛/合格/越限/失电），统计受影响节点、失电相、整节点断电与失供有功，并给出严重度排序，可通过 `phase_contingencies_to_csv` / `phase_contingencies_to_json` 导出。

[使用说明](README.md) · [版本记录](CHANGELOG.md) · [代码与数据来源](PROVENANCE.md) · [数值验证与误差/性能报告](docs/VERIFICATION.md)
