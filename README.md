# moon-power-flow

[English](./README_EN.md)

用 MoonBit 实现的三相不平衡辐射配电网潮流内核。求解器使用前推回代法，按相建模负荷，以 3×3 复阻抗矩阵保留相间互阻抗，并覆盖变压器、相移、OLTC、ZIP 负荷、缺相传播和中性点位移近似。

项目同时提供独立数值参考、IEEE 标准馈线对照和 5000 节点规模实验，重点回答两个问题：计算结果是否可信，以及模型边界是否清楚。

## 能力与范围

能力的完整清单（已支持 / 后续里程碑 / 永久非目标）、每一条的实现 / 测试 / 证据指针，
以及三个同解算例的唯一口径表，**只在 [`docs/SCOPE.md`](./docs/SCOPE.md) 定义一次**。
一句话定性：本库是单源辐射、三线制、静态的三相不平衡潮流内核，对外提供前推回代求解、
变压器与线路模型、调压器控制律、网络/结果编解码与批量分析。本节不复述清单。

## 安装

```sh
moon add Duckweed/moon-power-flow@0.6.14
```

安装锚点为 `0.6.14`（源码树版本，2026-12-31 当天发布；`0.6.13` 及之前已发布包与 tag 不变）。`0.6.14` 关闭 M6：新增 IEEE 13 官方 ZIP 剖面 `case_ieee13_zip_profile()`（646/652 官方 model=2 恒阻抗、692/611 官方 model=5 恒电流，参数取自官方台账与 opendssdirect 回读；两侧同指数同比例，32 相 max |dV| 3.476e-05 p.u.@611.3 ≤3.0e-4 达标，ZIP 相对展平效果 4.318e-03 p.u.）与 4 条白盒测试（277 → 281），M6 移入 `docs/SCOPE.md` §3 第 16 项；详见 `docs/VERIFICATION.md` §3.1.14 与 `docs/evidence/2026-12-31-ieee13-zip-m6/`；既有星形 / 三角剖面与旧判定不改。`0.6.13` 新增 M2 库内秒级离散事件定时闭环 `run_regcontrol_timed`（`dist/regcontrol_timing.mbt`：按 Δt 与 `delay_sec` / `tap_delay_sec` 换算事件拍、每事件一档、分接头动作次数上限与 `OperationLimitReached`）及 4 条白盒测试（273 → 277），**OpenDSS 时序对照未完成**如实记录（M2 仍在 `docs/SCOPE.md` §5）；详见 `docs/VERIFICATION.md` §3.10 与 `docs/evidence/2026-12-31-m2-timing/`；另修正 `docs/ROADMAP.md` 第 27/29 行旧注；未改求解器、容差、算例或既有判定。`0.6.12` 仅修正控制语义文档口径（不改求解器、容差、算例与任何判定数字）：`docs/VERIFICATION.md` §3.9 统一为「库对外声明的控制行为只指 `run_regcontrol`；`run_regcontrol_opendss_static` 仅为对齐 OpenDSS 静态控制队列的跨实现对照适配」，修正 IEEE 34 表把对照适配标成「生产路径」的标签并同步证据目录标签文字（原始输出与数字未改）；复跑确认 max |dV| 仍为 `5.486210e-06` 与 `1.730434e-05`；四后端仍 273/273。`0.6.11` 仅文档与忽略规则（不改求解器、容差与算例）：`.gitignore` 忽略 `.openseek/`（Agent 工具会话目录，非构建产物）；`docs/VERIFICATION.md` 新增 §3.9「控制语义的两个入口」，写清库对外声明的 `run_regcontrol` 与仅为跨实现对照存在的 `run_regcontrol_opendss_static` 的职责、逐项差异（步长来源 / delay 处理 / 机械约束）及 IEEE 123 / IEEE 34 实测抽头（123 两路径同为 `6/0/2/0/10/4/6`，结论不依赖路径选择；34 两路径不同：原路径 `14/5/5/13/13/12` vs OpenDSS 静态队列 `13/5/5/12/12/12`，后者与 OpenDSS 逐项一致）；复跑确认 max |dV| 仍为 `5.486210e-06` 与 `1.730434e-05`；四后端仍 273/273。`0.6.10` 并列补齐三件事：**IEEE 123 全模型两种口径都达标**——闭环 `controlmode=static` 口径 max |dV| 5.486210e-06 p.u.@83.1，防御性固定档位口径（仅补 XFM1 Δ-Δ、两侧 `controlmode=off`、RegControl 旁路 tap=1）max |dV| 2.464782e-03 p.u.@114.1，**两种口径下 max |dV| 均 ≤5e-3 达标，达标不依赖闭环调压口径**；**第二个非 123 算例 IEEE 34（Mod 2）**——56 母线 / 51 线路 / 38 负荷 / 6 RegControl，两侧同口径 `controlmode=static`，6 抽头 `13/5/5/12/12/12` 与 OpenDSS 逐项一致，max |dV| 1.730434e-05 p.u.@890.1、max |dI| 2.950491e-03 p.u.@l5.1、max |dVUF| 1.564627e-04 pp@888，判据 PASS；**第二参照说明**——`docs/PANDAPOWER-123.md` 列出 pandapower 不能表达 IEEE 123 的逐相线路/零序/单相调节器 LDC 等元件，已有 pandapower 对照保留在 IEEE 33（同解）与 IEEE 13（已知差异）。四后端 273/273。历史：`0.6.9` 完成 IEEE 123 全模型 M1b：**XFM1 Δ-Δ 接线/零序阻断 1/1 + RegControl 闭环 7/7**（抽头参数取自 opendssdirect；两侧同口径 OpenDSS `controlmode=static`；7 个最终抽头与 OpenDSS 逐项一致：`6/0/2/0/10/4/6`；MoonBit 最终潮流 10 迭代、控制 5 轮、max |I0| 58.849010 A@l115、VUF max 1.061458%@160；根母线 150 三相 0.999989973/0.999994170/0.999993120）。趋势对照：**max |dV| 5.486210e-06 p.u.@83.1（≤5e-3，按本版判据 M1b 达标）**、max |dI| 2.412898e-05 p.u.@l115.3、VUF 差 1.555525e-04 pp@300；0.6.8 旧值 1.695597e-02 / 9.739914e-03 / 4.919258e-02 并列保留在 `baseline.json`（旧值为 `controlmode=off` 固定档位参考，模式变更已写明）；证据 `docs/evidence/2026-12-19-xfm1-regcontrol/`；四后端 269/269）。`0.6.8` 完成 IEEE 123 全模型 M1b **阶段 2 第一块：Model=2/5 ZIP 电压敏感 32/32 + 源串联阻抗 1/1 接入**（系数与 R1/X1 逐项取自 opendssdirect，`LoadZip` / `delta_line_current_model` / `V_150 = E_source − Z_source·I_source`，`tol = 1e-10` 未改；根母线 150 不再是理想 1.0 p.u.；MoonBit 10 迭代、max |I0| 58.269580 A@l115、VUF max 1.191434%@300；趋势 max |dV| 1.695597e-2 p.u.@610.1、max |dI| 9.739914e-3 p.u.@l115.1、VUF 差 4.919258e-2 pp@95，较 0.6.7 的 2.089094e-2 / 5.017342e-2 / 1.487944e-1 缩小，但**仍在 0.5% 之外，M1b 未完成**；仍部分接入 RegControl 闭环 0/7、XFM1 Δ-Δ 0/1（本轮不碰）；证据 `docs/evidence/2026-12-18-ieee123-zip-source/`；四后端 262/262）。`0.6.7` 完成 IEEE 123 全模型 M1b **阶段 1：已载入并自洽求解，阶段 2 对照未达**（132 母线 / 126 line 元件含 8 开关 / 8 变压器（7 调节器 + XFM1）/ 7 RegControl / 91 负荷 / 4 电容；MoonBit 12 迭代、max |I0| 63.460822 A@l115、VUF max 1.292173%@300；趋势 max |dV| 2.089094e-2 p.u.@610.1、max |dI| 5.017342e-2 p.u.@l115.1、VUF 差 1.487944e-1 pp@300，**未达 0.5%，M1b 未完成**；部分接入 RegControl 闭环 0/7、Model=2 17 + Model=5 15 恒功率、XFM1 Δ-Δ 0/1、源阻抗 0/1；证据 `docs/evidence/2026-12-18-ieee123-full-load/`；四后端 259/259）。`0.6.6` 新增 `Y3`/`shunt_matrix` 纳入 `dist/network_io.mbt` JSON 往返（非零才写、旧档缺键零矩阵可读，2 条新单测）与单负荷不平衡子集 `S66c` cmatrix ON/OFF 双跑（ON max |dV| 1.455e-06、max |dI| 1.013e-05 p.u.、max |dVUF| 4.853e-05 pp；OFF 1.456e-06 / 1.826e-06 / 6.088e-07 p.u. / 4.853e-05 pp；接入前 1.174e-05 / 8.161e-05 / 6.918e-07 p.u. / 4.853e-05 pp，接入后 max |dV|、max |dI| 降约 8.1×），证据 `docs/evidence/2026-12-18-ieee123-cmatrix-io/`，四后端 257/257。`0.6.5` 新增 IEEE 123 线路相间充电 CMatrix 3×3 接入求解器与生成器（`Y3` / `with_line_charging_matrix` / `sweep` 回代 `I_shunt = Y_diag·V + Y3·V`；基准 `Z_base = 4.16²/5 = 3.46112 Ω`，`y_pu = j·2π·60·C·Length·1e-9·Z_base`，pi 两端各半；按 `CMatrix × Length` 同 R/X 口径），平衡子集与多负荷子集上 OpenDSS/本库 cmatrix ON/OFF 各跑一次四组 PASS（tol `1e-3` 未改），新增 5 条回归测试 `dist/charging_matrix_test.mbt`（250 → 255），证据 `docs/evidence/2026-12-17-ieee123-cmatrix-solver/`。`0.6.4` 新增线路矩阵 cmatrix 独立对照（126 条线路 R/X/C 导出；`dist/` 26 条 / 246 元素修复后最大差 `4.992e-13 p.u.`）、修复平衡子集生成器 `sw1` 放大 1000 倍的换算 bug（平衡子集 max |dV| `7.795e-06 → 7.910e-07 p.u.`）、补齐 0.5% VUF 缺口归因估算与日期纠正（证据 `docs/evidence/2026-12-17-ieee123-cmatrix/`）；`0.6.3` 的已发布包与 tag `v0.6.3` 不变（多负荷不平衡子集 9 条 phase-1 负荷、25 母线 / 24 支路）；`0.6.2` 单负荷不平衡子集 `S66c` 保留为对照。下面所有实测数字（含四后端 `269/269`）对 `0.6.9` 成立；正文里内联标注的 `0.5.0` / `0.4.0` 时点数字属历史对照。M1 第 1 段显式四线制内核（`sweep4`、`dist/sequence.mbt`）、验收 ① 显式四线制参考算例 E1 与验收 ②③ IEEE 123 官方三线模型「官方节点子集」对照 E1（平衡子集 + 多负荷不平衡子集；不是全模型、不是四线制）由 `0.6.0` / `0.6.3` 引入、`0.6.4` / `0.6.5` 复核；0.6.7 起全模型 M1b 阶段 1 已载入并自洽求解，0.6.8 接入 ZIP 32/32 与源阻抗 1/1，0.6.9 接入 XFM1 Δ-Δ + RegControl 7/7 后 max |dV| 5.486210e-06 p.u.@83.1 ≤5e-3，按本版判据 M1b 达标；能力状态仍以 `docs/SCOPE.md` 为准。

## 快速开始

运行三相馈线示例：

```sh
moon run examples/dist_demo --target native
```

核心调用流程如下：

```moonbit
let network = @dist.case_four_node()
let topology = @dist.build_topology(network).unwrap()
let result = @dist.sweep(network, topology, 1.0e-9, 100).unwrap()

for voltage in result.voltages() {
  println(voltage)
}
```

求解前会校验拓扑、节点编号、根节点、阻抗和负荷数据。迭代结果包含母线电压、支路电流、迭代次数与收敛状态。

### 用自己的网架

内置算例只是入口。把自己的网架喂进来走 `dist_net_from_json` → `solve_validated` 两条：

```moonbit
let net = match @dist.dist_net_from_json(grid_json) {   // grid_json: 你的 JSON 文本
  Ok(n) => n
  Err(e) => { println("invalid grid: " + e); return }
}
let solved = match @dist.solve_validated(net, 1.0e-9, 100) {
  Ok(r) => r
  Err(e) => { println("solve failed: " + e.describe()); return }
}
let v = solved.voltages()                                 // 逐母线三相相量
let dumped = @dist.power_flow_result_to_json(net, solved)  // 结果可再序列化回 JSON
```

JSON 顶层是 `"schema": "moon-power-flow/dist-net/1"`，`units` 声明 `power` / `voltage` 为 `pu`，`root_id` 指定根母线，`nodes` 每条写 `id` 与三相 `load`（`p` / `q`，消耗为正），`edges` 每条写 `from` / `to` / 3×3 复阻抗 `z`（`aa`…`bc`，各含 `r` / `x`）、`tx`（无变压器写 `null`）与三相 `switch`。缺相就是该相 `load` 为 0 且 `switch` 为 `false`，按相向下游传播。JSON 格式非法时返回带定位的 `Err`，不 abort。

完整可运行版本在 `examples/json_io`（内联一段两节点 JSON，不改文件即可跑）：

```sh
moon run examples/json_io --target native
```

本机实测输出（母线 2 只挂 a/b 两相负荷）：

```text
loaded: nodes=2 edges=1 root=1
converged in 4 sweeps, max |dV| = 2.115196917136062e-12
bus 1: a=1 b=0.9999999999999999 c=0.9999999999999999  vuf%=1.1702778228589004e-14
bus 2: a=0.9987985515155272 b=0.999049090766872 c=0.9999999999999999  vuf%=0.036109983073878825
result json bytes=820
```

## 模型约定

- 三相负荷以“消耗为正”输入；
- 线路和负荷默认使用标幺值，调用方应在统一基准下换算；功率、电压均为标幺值（p.u.），库内不输出 MW / Mvar 或物理单位，也不做物理单位与 p.u. 之间的换算；
- 示例采用 `100 kVA`、相电压 `230 V` 的基准；
- 相量角度：结果 JSON 与结果 CSV 的 `angle` 字段均为弧度；仅变压器组别相移 `shift_deg` 输入使用角度（度）；
- 每条支路使用完整 3×3 复阻抗矩阵；
- 缺相通过逐相可用性向下游传播；
- 中性点位移是基于中性线阻抗与电流的一阶后处理近似。

## 主要功能

### 三相不平衡前推回代

后向扫描根据节点电压和负荷模型计算注入电流，并向上游汇总；前向扫描根据支路 3×3 阻抗矩阵更新各相电压。求解器记录每次迭代的最大电压变化，便于判断收敛速度和异常算例。

### 变压器、相移与 OLTC

变压器支路支持复变比和相移。OLTC 可按 A 相、最差相或指定远端节点调压，并提供档位限制、死区与最大动作次数，避免把调压逻辑隐藏在求解器内部。**状态：后续里程碑**——控制器只有解析单测，尚无外部对照（`docs/SCOPE.md` §5 M5）。

### ZIP 与缺相

ZIP 负荷组合恒阻抗、恒电流和恒功率三种静态分量。节点或支路发生缺相时，对应相电压和电流状态会传播到下游，便于检查不完整供电场景。**状态：已支持**——2026-12-31（0.6.14）IEEE 13 官方 ZIP 剖面（646/652 model=2 恒阻抗、692/611 model=5 恒电流，参数取自官方台账与 OpenDSS 回读）两侧同指数同比例对照通过：32 相模长最大误差 3.476e-5 p.u.@611.3（≤3.0e-4 判据），ZIP 相对展平剖面效果 4.318e-3 p.u.；见 `docs/VERIFICATION.md` §3.1.14 与 `docs/SCOPE.md` §3 第 16 项。

### 结果诊断

项目提供对称分量、负序电压不平衡度（VUF）、支路损耗、功率平衡、电压越限和中性点位移估算。单相高斯–赛德尔实现保留为平衡假设下的对照基线，不是三相求解器的替代品。

### 批量工况与时间序列

`run_load_profile` 可对同一馈线按负荷倍率序列批量执行潮流计算。每一步返回电压极值、有功损耗、根节点注入、越限数量与迭代次数；非法倍率和不收敛工况会携带步号，便于定位长时间序列中的异常点。`profile_to_csv` 可直接生成稳定表头的 CSV 报告。

`run_node_load_profile` 进一步支持带时间标签的节点级负荷快照：每个快照可以单独调整若干母线，未列出的母线保持基准负荷。快照之间互不累积；未知节点、重复节点和非法倍率都会返回包含快照序号的诊断。`timed_profile_to_csv` 会引用并转义时间标签，适合直接交给表格或数据分析工具。

`summarize_profile` / `summarize_timed_profile` 将逐步结果压缩为工程风险摘要，包括发生越限的采样点数、所有节点/相的累计越限数、最长连续越限区间、最低电压工况和峰值损耗工况。采样点等间隔时，将越限点数乘以采样周期即可得到越限持续时间；`profile_risk_to_csv` 可导出单行摘要。

对于等间隔量测，`violation_duration_hours` 与 `longest_violation_duration_hours` 会校验采样间隔并直接换算累计越限时长和最长连续越限时长，避免报表层重复实现单位换算或把“节点/相次数”误当作持续时间。

`summarize_timed_profile_with_labels` 会进一步把最低电压和峰值损耗工况映射回原始时间标签；`timed_profile_risk_to_csv` 可直接输出带时间定位的风险摘要，便于告警回查和运行日报使用。

### 网络模型读写与严格校验

`dist_net_to_json` 把网络模型序列化为键序固定、可重放的 JSON；`dist_net_from_json` 在读入时做严格校验，非法输入一律返回 `Err` 并带定位说明，而不是 abort。`dist_net_from_csv` 提供分节式 CSV 网络输入：`[meta]` / `[nodes]` / `[edges]` 三段，解析后拼成与 JSON 相同的文档形状，复用同一套校验与失败路径。`power_flow_result_to_json` 导出逐相电压 / 电流模角、迭代次数、最大电压偏差和四项功率指标（负荷有功、损耗、根注入、平衡残差）。`solve_validated` 是经过拓扑校验的单一求解入口：先 `build_topology` 再 `sweep`，避免把未校验拓扑交给求解内核。

读入校验覆盖：未知节点引用、重复节点编号、负电阻或全零自阻抗、非法相编号（仅接受 a/b/c）、缺字段、NaN/Inf 等非有限值，以及声明为非 `pu` 的单位。模块只认标幺值（p.u.），不做 kVA/kW 与标幺之间的物理换算。`power_flow_result_to_csv` / `power_flow_result_from_csv` 提供结果 CSV 的导出与回读：分节字段与结果 JSON 一一对应，回读值与 JSON 在 1e-12 p.u. 容差内往返一致。网络侧另有 `dist_net_to_csv`：`[nodes]` 节写满 19 列（星形负荷 `pa..qc`、三相对地并联导纳 `ga..bc`、三角支路 `dab_p..dca_q`），导出再经 `dist_net_from_csv` 导入后逐字段相等（`==`，不是近似）；旧 7 列表头继续可用，缺列按零读入。网络输入 CSV 与结果 CSV 都不支持引号包裹的单元格（自由文本请走 JSON），表头与列数不符、非数值或非法布尔同样返回 `Err`。

```moonbit
let points = @dist.run_load_profile(
  @dist.case_four_node(),
  [0.55, 0.80, 1.00, 1.25],
  0.95,
  1.05,
  1.0e-9,
  100,
).unwrap()
println(@dist.profile_to_csv(points))
```

节点级快照示例：

```moonbit
let snapshots = [
  @dist.LoadSnapshot::new("2026-12-05T08:00:00+08:00", [
    @dist.NodeLoadFactor::new(2, 0.7),
    @dist.NodeLoadFactor::new(4, 1.2),
  ]),
]
let timed = @dist.run_node_load_profile(
  @dist.case_four_node(), snapshots, 0.95, 1.05, 1.0e-9, 100,
).unwrap()
println(@dist.timed_profile_to_csv(timed))
```

```moonbit
let risk = @dist.summarize_timed_profile(timed).unwrap()
println(@dist.profile_risk_to_csv(risk))
```

完整示例位于 `examples/profile_demo`：

```sh
moon run examples/profile_demo --target native
```

## 可复现验证

> OpenDSS 对照本机已执行（2026-12-08，`opendssdirect.py` 0.9.4，环境与数值见
> [docs/VERIFICATION.md](./docs/VERIFICATION.md) §3.1），CI ubuntu 环境同口径复跑。
>
> 与 pandapower 的对照分两层（第一层同输入同解、第二层表达能力不同），层口径与
> **三个同解算例（IEEE 33 / CIGRE MV / Kerber）的唯一口径表**见
> [docs/SCOPE.md](./docs/SCOPE.md) §4；本节不复述数字，第二层的归因与判读规则见
> [docs/VERIFICATION.md](./docs/VERIFICATION.md) §3.0、§3.2。
> 本机实测指标、容差依据、规模行为与「未执行项」清单见
> [docs/VERIFICATION.md](./docs/VERIFICATION.md)。

控制语义的两个入口（库对外声明的 `run_regcontrol` 与仅为跨实现对照存在的 `run_regcontrol_opendss_static`）的职责、逐项差异与 IEEE 123 / IEEE 34 抽头实测见 [docs/VERIFICATION.md](./docs/VERIFICATION.md) §3.9。

秒级离散事件定时闭环 `run_regcontrol_timed`（M2 库内实现，分接头动作次数上限；OpenDSS 时序对照未完成）见 [docs/VERIFICATION.md](./docs/VERIFICATION.md) §3.10 与 [docs/evidence/2026-12-31-m2-timing/](./docs/evidence/2026-12-31-m2-timing/README.md)。

IEEE 13 官方 ZIP 剖面（M6 关闭：646/652 model=2 恒阻抗、692/611 model=5 恒电流，两侧 32 相 max |dV| 3.476e-5 p.u.@611.3 ≤3.0e-4）见 [docs/VERIFICATION.md](./docs/VERIFICATION.md) §3.1.14 与 [docs/evidence/2026-12-31-ieee13-zip-m6/](./docs/evidence/2026-12-31-ieee13-zip-m6/README.md)。

### IEEE 4 节点馈线与 OpenDSS

```sh
python scripts/check_ieee4_opendss.py
```

脚本使用 OpenDSSDirect 计算 IEEE 4 节点 Y-Y 算例，再与 MoonBit 结果逐相比较。当前固定基线的最大电压误差为 `1.077e-4 pu`。

另有固定低压绕组 tap=1.05 的非单位变比对照：

```sh
python scripts/check_ieee4_tap_opendss.py
```

该算例显式执行副边标幺阻抗的 `k²` 基准换算，比较 12 个相电压，当前最大误差为 `9.624e-5 pu`。它验证固定变比和漏阻抗换算，不宣称覆盖 OpenDSS 的自动调压控制器。

另有一个公开记录变换范围的 IEEE 13 节点串联模型剖面，用于覆盖更深的辐射拓扑、完整 3×3 互阻抗以及单相、两相支路：

```sh
python scripts/check_ieee13_opendss.py
```

该剖面为当前三线制恒功率内核与 OpenDSS 的等价方程对照，不冒充完整 IEEE 13 Node Test Feeder；旁路和变换项见 [`cases/ieee13/README.md`](./cases/ieee13/README.md)。两组并联电容（cap1 600 kvar@675、cap2 100 kvar@611.3）两侧同口径纳入；当前比较 32 个有效相电压模长，最大误差为 `4.028e-5 pu`。

同剖面另做逐相相角对照：

```sh
python scripts/check_ieee13_angles_opendss.py
```

OpenDSS 源角 30° 先回移到 MoonBit 根相量参考系，再比 32 个带电相相角；容差 0.02°（≈3.5e-4 rad，由模长容差 3.0e-4 p.u. / 标称电压约 0.87 p.u. 推导），本机最大相角误差 `7.921e-4°`，覆盖 611、652 单相节点与 645 两相节点。

同拓扑另有三角接法变体剖面：671（三相）、646（b-c 两相支路）、692（c-a 两相支路）按官方 `conn=delta` 接入，MoonBit 侧走 `s_delta` 支路功率，不用星形等效冒充：

```sh
python scripts/check_ieee13_delta_opendss.py
```

对照 OpenDSS 三角变体 DSS，32 个带电相最大模长误差 `3.027e-5 pu`、最大相角误差 `6.277e-4°`；启用前 / 启用后逐相模长与相角差异见 `docs/VERIFICATION.md` §3.1.1。该变体旁路调压器控制器与线路对地电容，对照不覆盖完整官方馈线；633→634 跨基准变压器另在 xfm1 剖面单独启用（见下）。

固定档位调压器另有两组变体（星形 + 调压器、三角 + 调压器）：三台单相调节器在固定档位下合并为一条三相同变比支路，两侧 tap 固定 1.0、不挂 RegControl：

```sh
python scripts/check_ieee13_reg_opendss.py
```

两组各比较 32 个带电相：星形 + 调压器最大模长误差 `4.050e-5 pu`、相角 `7.930e-4°`，三角 + 调压器 `3.046e-5 pu`、`6.320e-4°`（容差 3.0e-4 p.u. / 0.02°）。固定档位层之外，LDC 补偿折算与动作方向判据已落地 `dist/ldc.mbt`（PT/CT 变比、R+jX 补偿压降、V 口径目标/死区、档位限位），合成网闭环调档驱动落地 `dist/ldc_loop.mbt`（求解→判动作→改 tap→重解，含防抖、重收敛再判、限位即停）；闭环已接入真实 IEEE 13 剖面并给出分相独立停位（a=+8 / b=+5 / c=+7，9 次求解，见 §3.5），与 OpenDSS RegControl 停位 +9/+6/+9 的同口径比对见 §3.6。

xfm1 跨基准变压器另有两组剖面（星形 + xfm1、三角 + xfm1），一条命令跑完：

```sh
python scripts/check_ieee13_xfm1_opendss.py
```

在对应基线上追加 634 母线与 633→634 的 4.16/0.48 kV、500 kVA wye-wye 变压器及 634 三相星形负荷，共 14 母线 13 支路。两侧各自声明两个电压区（DSS 侧 `Set VoltageBases=[4.16, 0.48]`，MoonBit 侧 `ZoneBase`），共用 5000 kVA 三相容量基准，634 的 p.u. 电压天然落在 0.48 kV 基准上，不做任何再标定。k 与 z 由铭牌推导而非手算：`%Rs=[0.55,0.55]` 是**逐绕组**值、串联总 %R=1.1，`XHL=2.0`，故 `z_nom = 0.011+j0.020 pu`（500 kVA 自身基准），归算到网络基准乘 10 得 `0.11+j0.20 pu`；额定基准、额定档下 k=1。本机实测星形 35 个带电相最大模长 `4.734e-5 pu`、相角 `1.020e-3°`，三角 `3.395e-5 pu`、`7.148e-4°`（容差 3.0e-4 p.u. / 0.02°）。另有一道独立于 p.u. 的物理读数核对：把 634 电压读回 kV LN，MoonBit 用 `ZoneBase::phase_voltage_kv()`、OpenDSS 用 `Bus.kVBase()`，两侧都不写死 0.277 常数，最大误差 `6.719e-6` / `4.714e-6 kV`（容差 3.0e-5 kV）。口径与推导见 `docs/VERIFICATION.md` §3.1.2。

完整官方馈线（三台调压器 + 控制器、两组并联电容、三角负荷、633→634 多基准变压器）另存为 OpenDSS 侧参考台账 `cases/ieee13/IEEE13-official.dss`，快照由 `scripts/dump_ieee13_official.py` 导出；四类元件在当前内核的缺口层级记录在 `docs/VERIFICATION.md` §6.1：并联电容已入解算；三角负荷在模型层与三角变体剖面均已启用并通过 OpenDSS 同口径对照；跨基准变压器已在 xfm1 剖面启用并对照通过；调压器固定档位支路与剖面已接入并对照通过，LDC 补偿折算 / 判据层、合成网闭环驱动与真实剖面的分相独立闭环均已落地（§3.5、§3.6），不用星形等效或固定变比冒充。边界说明：星形基线剖面仍把 671/646/692 记为等总功率星形等效，作为对照基准保留；三角变体剖面才是官方 delta 接法。

同目录另有两组剖面与对照，把此前标注的两个模型缺口变成可复现的数字：

- **线路对地电容**：`dist/charging.mbt` 按 pi 模型把每条支路每相的对地电容折半并入两端母线的并联导纳——`dist/sweep.mbt` 每轮已经在回代理算 `I_shunt = Y_shunt·V`，所以求解器零改动。参数取官方台账里唯一带 CMatrix 的两条线路码：mtx606 每相 383.948 nF/mi（692→675，500 ft）、mtx607 c1=c0=236 nF/mi（684→652，800 ft），5 MVA / 4.16 kV 基准（Y_base = 0.288932 S）下全长电纳 4.7435e-5 / 4.6656e-5 p.u.。对照脚本 `scripts/check_ieee13_charging_opendss.py` 比的是**开启减关闭的逐相电压增量**：绝对值只有 1.8e-5 p.u.，比 4.0e-5 p.u. 的基线建模差还小，直接比绝对值分辨不出模型，比增量才有分辨力。本机实测 32 个带电相最大增量 `1.823e-5 p.u.`（652.1），两侧增量差最大 `3.695e-9 p.u.`（容差 2.0e-7 p.u.）。2026-12-17（0.6.5）进一步支持 3×3 相间充电导纳矩阵（`Y3` / `with_line_charging_matrix`，含相间互容；`sweep` 回代 `I_shunt = Y_diag·V + Y3·V`）：IEEE 123 平衡子集与多负荷不平衡子集的 OpenDSS/本库 cmatrix ON/OFF 各跑一次、四组 PASS（tol `1e-3` 未改），见 `docs/evidence/2026-12-17-ieee123-cmatrix-solver/`；2026-12-18（0.6.6）把 `Y3` 纳入 `network_io` JSON 往返（`shunt_matrix` 非零才写、缺键零矩阵）并补齐单负荷不平衡子集 cmatrix ON/OFF 双跑（三组子集口径一致，tol `1e-3` 未改），见 `docs/evidence/2026-12-18-ieee123-cmatrix-io/`；IEEE 13 的逐相 `with_line_charging` 旧接口保持不变。
- **绕组间漏阻抗差异**：先测清 OpenDSS 侧的实际行为——2 绕组变压器的结果只由串联总量决定，`%Rs=[0.55,0.55]`、`[1.1,0.0]`、`[0.0,1.1]` 三种写法逐位相同，逐绕组 kVA 不同（`kVAs=[500,250]`）也不改变结果。所以本库「逐绕组求和」的口径与 OpenDSS 等价，不存在未建模的拆分项。为了让这条口径可证伪，另加 `%Rs=[0.55,0.85]`（串联总 1.4）的变体：`case_ieee13_xfm1_asym_profile()` 对 `cases/ieee13/IEEE13-series-xfm1-asym.dss`，35 个带电相最大模长 `4.745e-5 p.u.`、相角 `1.023e-3°`，634 物理读数 `6.802e-6 kV`，与等值铭牌组同量级。若 z 仍按 0.55% 或 0.85% 单绕组折算，634 电压会明显偏移。

计算口径的来源也随结果一起输出：`power_flow_result_to_json_traced`（`dist/provenance.mbt`）在结果文档上加 `provenance`，写明 `source`、每个电压区的线电压 / 容量基准及其派生相电压、阻抗基准、电流基准，以及每台变压器的铭牌（含逐绕组求和后的总 %R）与台账出处。`prov` 为 `None`、来源为空或没有声明任何电压区基准时返回 `Err`，不会输出一份追不回去的结果。

### LDC 闭环调压前后

```sh
moon run examples/ieee13_ldc_demo --target native
```

同一剖面（`case_ieee13_reg_profile(1.0)`）上三台单相调节器各挂一相，档位**分别**演进（`run_ldc_phases`），量测基准全部来自 `ieee13_primary_zone()`。台账参数（`VReg=122 Band=2 PTRatio=20 CTPrim=700 R=3 X=9`，档位 ±16、步进 5/8%）下三相都入带：停位 **a=+8、b=+5、c=+7**，补偿点 121.80 / 121.04 / 121.29 V，9 次求解、20 次动作；`rg60` 抬升 0.0500 / 0.0313 / 0.0438 p.u.，末端 652 的 a 相抬升 `5.696e-2 p.u.`。把补偿压降置零（同一组 PT/CT 与目标 / 死区）则三相同时两步进带：停位 +2/+2/+2，`rg60` 升 1.25%，9 次动作变 6 次。

**第五组对照（OpenDSS 挂 RegControl）**已做，见 `scripts/check_ieee13_regcontrol_opendss.py`：两侧同用台账参数，OpenDSS 停 a=+9、b=+6、c=+9，本库停 +8/+5/+7，最大差 2 档（1.25% 变比）、受控母线最大电压差 `1.239e-2 p.u.`。差 1–2 档有明确原因：本库这一侧旁路了 633→634 的 xfm1 与 634 的 500 kVA 负荷、三角负荷展平为星形，调节器背后的负荷更少，所需补偿也更少。另有一处必须先修的坑：台账 `IEEE13-official.dss` 最后一行 `controlmode=on` 在本机 opendssdirect 0.9.4 下被静默拒绝（`Solution.ControlMode()` 回读 -1），调节器根本不动；脚本显式改用 `static` 并在回读不为 0 时直接失败。口径、实测表与边界见 `docs/VERIFICATION.md` §3.5、§3.6。该对照的判定是 `KNOWN-DIFFERENCE`、**不作通过性证据**：两侧下游不是同一张网（本库旁路 xfm1 与 634 负荷），`2 档 / 0.02 p.u.` 已降级为回归上界，理由与可证伪的替代判据（同馈线 DSS，要求 0 档）见 §3.6。

**延时 / 最小间隔 / 双向判据**（2026-12-13）：`run_ldc_phases` 增 `delay_ticks` /
`min_interval_ticks`（同方向越界连续 `delay+1` 拍才动作、同一相两次动作至少间隔），
方向由调节器支路复功率符号逐相判定，倒送时用 `with_reverse(v_reg_rev, band_rev)`。
同一组台账参数加延时 2 拍 / 间隔 2 拍后**停位不变**（+8/+5/+7 档），代价是求解次数
**9 → 25**。这是**控制拍离散近似，不是逐拍精确复现** OpenDSS 的 `Delay=15 s` /
`TapDelay=2 s` 时序；真秒级动态与分接头机械约束未建模（`docs/VERIFICATION.md` §3.5）。

补一句口径边界：OpenDSS 的 `RegControls` 对象**不暴露** CT rating 字段，本库补偿压降里的
标尺 k 由停位反推（区间 4.28–6.85，`scripts/derive_regcontrol_ct_scale.py`），属**推导**
而非直读；推导步骤与可证伪边界见 `docs/VERIFICATION.md` §3.6.1。

### IEEE 33 节点平衡馈线

```sh
moon run examples/ieee33_demo --target native
```

第一个规模上超过 13 节点的标准算例。数据由 pandapower 3.5.6 的 `networks.case33bw()` 导出到 `cases/ieee33/case33bw.json`（33 母线 / 32 在运支路 / 32 负荷，12.66 kV、10 MVA，文件里带 `source` 与 pandapower 自己的解），`dist/case33.mbt` 由该 fixture 按固定公式生成（`Z_base = 12.66²/10`，每相 `S_pu = (P+jQ)/10`），没有手抄数值。本机：11 次迭代收敛、最低电压 `0.913090479 p.u.`（母线 18）、网损 `0.202677 MW`、功率平衡残差 `-1.16e-12 MW`；与 pandapower 同一份解的逐母线最大差与网损差见 `docs/SCOPE.md` §4 的三算例表（本节不复述），对照脚本 `scripts/check_ieee33_pandapower.py`。

边界：这是**平衡**算例（三相按对称接入，脚本另断言三相模长一致），且网络数据只来自 pandapower 一处，所以它验证求解器而不是数据转录；没有第二个工具对照，定位是「与 pandapower 同解」，不是三方交叉。它是 `docs/SCOPE.md` §4 那张三算例同解表里的一行（数字以该表为准，本节不复述），不能把它与 IEEE 13 的第二层残差合并成一句「与 pandapower 一致」。IEEE 123 **全模型**在 0.6.9 已按本版判据达标（M1b：max |dV| 5.486210e-06 p.u.@83.1 ≤5e-3；max |dI| 2.412898e-05 p.u.@l115.3；VUF 差 1.555525e-04 pp@300；XFM1 Δ-Δ 1/1、RegControl 7/7、ZIP 32/32、源阻抗 1/1；7 个最终抽头与 OpenDSS `controlmode=static` 逐项一致，证据 `docs/evidence/2026-12-19-xfm1-regcontrol/`）；0.6.7 已把全模型 M1b 阶段 1 载入并自洽求解，0.6.8 接入 Model=2/5 ZIP 32/32 与源串联阻抗 1/1（当版对照 max |dV| 1.695597e-2 p.u.@610.1、max |dI| 9.739914e-3 p.u.@l115.1、VUF 差 4.919258e-2 pp@95，当时未达），证据见 `docs/evidence/2026-12-18-ieee123-zip-source/`；2026-12-16 已用官方三线模型的**三个官方节点子集**拿到验收 ②③ 的 E1（平衡子集 `{150, 150r, 149, 1}`；单负荷不平衡子集 `S66c`，最大 `VUF` OpenDSS `0.326454 %` / MoonBit `0.326429 % @66`（对照）；多负荷不平衡子集 9 条 phase-1 负荷，最大 `VUF` OpenDSS `0.433761 %` / MoonBit `0.433610 % @51`，规则内上限但仍未达 `0.5 %` 目标；M1a 完成，M1b 全模型 0.6.9 已达标（max |dV| 5.486e-6 p.u.@83.1；RegControl 7/7、XFM1 Δ-Δ 1/1），剩余缺口见 `docs/ieee123-gap.md`，证据见 `docs/evidence/2026-12-16-ieee123-baseline/`、`docs/evidence/2026-12-16-ieee123-imbalance/` 与 `docs/evidence/2026-12-16-ieee123-imbalance-multi/`；2026-12-16 OpenDSS cmatrix（R/X/C 3×3 含互感）独立对照复核：全部 126 条线路导出、`dist/` 26 条 / 246 元素修复后最大差 `4.992e-13 p.u.`，唯一真实 bug 为平衡子集 `sw1` 放大 1000 倍（已修并加回归测试，平衡子集 max |dV| `7.795e-06 → 7.910e-07 p.u.`、VUF max `2.240e-04 → 2.586e-05 pp`），0.5% 缺口归因估算主因是全模型其余 82 条负荷 + 拓扑（约 94%），证据见 `docs/evidence/2026-12-17-ieee123-cmatrix/`）；2026-12-17（0.6.5）已把线路相间充电 CMatrix 3×3 接入求解器与生成器（`Y3` / `with_line_charging_matrix` / `sweep` 回代），平衡子集与多负荷子集上 OpenDSS/本库 cmatrix ON/OFF 四组 PASS（tol `1e-3` 未改；接入后平衡子集 max |dV| `7.919e-07`、max |dI| `7.091e-07 p.u.`、max |dVUF| `2.586e-05 pp`；多负荷子集 max |dV| `5.455e-06`、max |dI| `5.552e-06 p.u.`、max |dVUF| `1.819e-04 pp`，max |dI| 较接入前下降约 8.3 倍；VUF 仍 <0.5%，M1b 全模型当时未做；0.6.7 起全模型阶段 1 已载入并自洽求解、阶段 2 对照未达），证据见 `docs/evidence/2026-12-17-ieee123-cmatrix-solver/`；2026-12-18（0.6.6）补齐 `Y3` JSON 往返与单负荷子集 ON/OFF（接入前 1.174e-05 / 8.161e-05，接入后 1.455e-06 / 1.013e-05 p.u.，降约 8.1×），证据见 `docs/evidence/2026-12-18-ieee123-cmatrix-io/`），模块清单与验收判据见 `docs/SCOPE.md` §5 的 M1。

### IEEE 123 全模型两种口径并列（0.6.10）

两组数字并列，判据同一档（max |dV| ≤ 5e-3 p.u.）：

| 口径 | 前提 | max \|dV\| | max \|dI\| | VUF 差 | 结论 |
|---|---|---:|---:|---:|---|
| A：闭环同口径 | MoonBit 与 OpenDSS 两侧 `controlmode=static`、RegControl 7/7 闭环、7 抽头 `6/0/2/0/10/4/6` 一致 | `5.486210e-06 p.u.@83.1` | `2.412898e-05 p.u.@l115.3` | `1.555525e-04 pp@300` | **达标** |
| B：防御性固定档位 | 仅补 XFM1 Δ-Δ 零序阻断，两侧 `controlmode=off`，RegControl 旁路、调节器固定 tap=1 | `2.464782e-03 p.u.@114.1` | `9.739914e-03 p.u.@l115.1` | `4.919258e-02 pp@95` | **达标**（按 max \|dV\| 判据） |

结论：**两种口径下 max |dV| 均 ≤5e-3（0.5%），达标不依赖闭环调压口径**；口径 B 的
max |dI| 与 VUF 差仍是 0.6.8 残差，故该结论严格限定为 max |dV| 判据。原始输出：
`docs/evidence/2026-12-19-xfm1-regcontrol/`（口径 A）、
`docs/evidence/2026-12-19-defensive-xfm1-off/`（口径 B，含 `moonbit_static_closed_loop.txt`、
`moonbit_fixed_tap_xfm1_only.txt`、`fixed_tap_xfm1_only.json`）。复现：

```sh
python scripts/check_ieee123_full.py
python scripts/check_ieee13_xfm1_opendss.py
```

### IEEE 34 节点馈线（Mod 2）与 OpenDSS

```sh
python scripts/gen_ieee34.py
python scripts/check_ieee34_opendss.py
```

`cases/ieee34/ieee34Mod2.dss`（官方 IEEE 34 Mod 2，56 母线 / 51 线路 / 8 变压器含
SubXF Δ-Y 与 XFM1 Y-Y + 6 台单相调节器 / 6 RegControl / 38 负荷 / 2 电容，三电压等级
69/24.9/4.16 kV）由 `scripts/ieee34_loader.py` + `scripts/gen_ieee34.py` 载入
`dist/ieee34.mbt`，两侧同口径 `controlmode=static`。

| 量 | MoonBit | OpenDSS static |
|---|---:|---:|
| 收敛 / 潮流迭代 / 控制轮 | true / **16** / 9 | true / 35 / 9（ControlIterations） |
| 最终 6 抽头（1a/1b/1c/2a/2b/2c） | `13 / 5 / 5 / 12 / 12 / 12` | `13 / 5 / 5 / 12 / 12 / 12`（逐项一致） |
| max \|dV\| | **`1.730434e-05 p.u.@890.1`** | — |
| max \|dI\| | `2.950491e-03 p.u.@l5.1` | — |
| max \|dVUF\| | `1.564627e-04 pp@888` | — |
| 判据（max \|dV\| ≤ 5e-3 p.u.） | **PASS** | — |

容差沿用 IEEE 123 同档、未调；证据 `docs/evidence/2026-12-19-ieee34/`，模型说明
`cases/ieee34/README.md`，验证记录 `docs/VERIFICATION.md` §3.1.13。

### pandapower 对照（IEEE 33 / IEEE 13）与 IEEE 123 第二参照

- IEEE 33 为第一层同输入同解（`scripts/check_ieee33_pandapower.py`）：逐母线最大差
  `2.247e-9 p.u.`、网损差 `9.486e-9 MW`；CIGRE MV / Kerber 同为第一层（数字见
  `docs/SCOPE.md` §4 唯一口径表）。
- IEEE 13 星形剖面为第二层已知差异（`scripts/check_ieee13_pandapower.py`）：对齐序阻抗后
  `1.236e-2 p.u. / 0.548°`，仍超 OpenDSS 口径，判 `KNOWN-DIFFERENCE`（不是通过）。
- IEEE 123 的第二参照选 OpenDSS：pandapower 3.5.6 配电网潮流无法表达 123 所需的
  3×3 相阻抗/相间充电矩阵、单相/两相线路与逐相开断、逐相 ZIP 与对地单相负荷、
  零序/中性点通路、单相调节器组 + PT/CT/R/X/Vreg/Band 的 RegControl 闭环、分相电容与
  跨基准 Δ-Δ 零序阻断；逐项清单见 `docs/PANDAPOWER-123.md`。未缩小算例、未放宽容差。

### 独立 Newton 参考

```sh
python scripts/check_combo_reference.py --check-moonbit
```

独立 Python 实现以不同算法路径求解含互阻抗、变压器、相移、ZIP 和不平衡负荷的组合馈线。当前固定算例的最大差异为 `1.361e-12 pu`。

### 规模实验

```sh
moon run examples/scale_demo --target native
```

规模示例从小型网络扩展到 5000 节点，记录拓扑构建、迭代次数和收敛偏差，用于观察辐射网前推回代的扩展趋势。规模结果是工程基线，不等同于跨工具性能排名；`scale_demo` 本身不测墙钟时间。

### 墙钟基准

```sh
moon run examples/bench_wallclock --target native
```

`bench_wallclock` 在 4 / 13 / 100 / 1000 节点链式馈线上各重复 20 次经校验求解，用单调时钟报中位数、最小值、最大值与均值（µs）。数字只反映本实现在基准机器上的规模趋势，不与外部求解器做耗时对比；环境、统计口径与实测表见 `docs/VERIFICATION.md` §4.1。

### 内存 RSS 基准与 5000 节点单次记录

`examples/bench_memory` 按命令行节点数构建同一链式馈线、求解后退出。内存由宿主侧脚本 `scripts/bench_memory_rss.ps1` 紧循环采样进程 `WorkingSet64`（含运行时与 GC 驻留页，native AOT 无 JIT）；分配器累计分配峰值与分配次数属**永久证据缺口**（运行时无分配计数接口，`docs/SCOPE.md` §6 列为永久非目标），不做估算，也不用 RSS 顶替。两个口径分列不混列：`repeats=1` 为单次求解峰值 RSS，在 `-HoldMs 500` 下 4 / 13 / 100 / 1000 / 5000 节点实测 6.621 / 6.637 / 6.645 / 6.824 / 11.754 MiB（样本 75~90；不加 `-HoldMs` 时进程短于采样窗口、`samples=0`，那才记未测），运行时底噪（`nodes=1`）7.234 MiB；`repeats=5000` 为进程内重复求解后的稳态驻留 RSS（不是单次峰值，见 §4.2.2），本轮 4 / 13 / 100 / 1000 节点稳态驻留 8.098 / 8.062 / 8.133 / 8.816（峰值）MiB。5000 节点为 2026-12-07 单次归档记录、未做统计：迭代 5、max|dV| 8.132e-12 p.u.、单次 68 ms、峰值 RSS 约 11.79 MiB。方法口径与实测表见 `docs/VERIFICATION.md` §4.2、§4.2.1、§4.2.2、§4.3。

## 浏览器演示

```sh
moon build examples/web_demo --target js
python -m http.server 8000
```

打开 `http://127.0.0.1:8000/examples/web_demo/`，可查看固定馈线的逐相电压、VUF、损耗和收敛信息。

## 构建与测试

```sh
moon fmt --check
moon check --target native --deny-warn
moon test --target native
moon test --target js
moon test --target wasm-gc
moon test --target wasm
pwsh scripts/check-release.ps1
```

当前四个后端本机实测均为 `281/281`（2026-12-31 复测；0.6.14 新增 4 条 IEEE 13 官方 ZIP 剖面白盒测试 `dist/cases_ieee13_zip_test.mbt`（277 → 281，四后端各 281/281）；0.6.13 新增 4 条定时控制测试（273 → 277）；0.6.11 / 0.6.12 未改测试；0.6.10 新增 4 条 IEEE 34 测试 `dist/ieee34_test.mbt`；此前为 `269/269`：`0.5.0` 发布时点为 244，其后 M1 第 1 段新增 5 条四线制测试、0.6.4 新增 1 条 `sw1` 换算回归测试 `dist/ieee123_cmatrix_test.mbt`、0.6.5 新增 5 条相间充电 C 矩阵测试 `dist/charging_matrix_test.mbt`，0.6.6 新增 2 条 `Y3` JSON 往返测试 `dist/network_io_test.mbt`，0.6.7 新增 2 条 IEEE 123 全模型计数/自洽求解测试，0.6.8 新增 3 条 ZIP 系数/恒阻抗低压功率/源阻抗根母线测试，0.6.9 新增 7 条 XFM1 Δ-Δ 相量/零序阻断与 RegControl 闭环白盒测试（`dist/txshift_test.mbt`、`dist/ieee123_full_test.mbt`、`dist/regcontrol_test.mbt`）；js 后端需先把 node 目录加入 PATH，本机 node 不在默认 PATH）。测试覆盖拓扑校验、三相扫描、互阻抗、设备模型、ZIP、缺相、逐相 N-1 故障扫描、批量时间序列、节点级负荷快照、风险汇总、时间标签定位、异常输入与数值回归，并锁定单节点、空负荷、极端阻抗、多跳断相传播、多开关预置与变压器/OLTC 下游故障等边界工况；三角接法负荷另做支路电流-线注入换算的解析对照（平衡/不平衡、两相、零负荷、零线电压防 NaN）；跨基准变压器另做铭牌逐绕组求和、电压区基准派生量、非额定档位与非额定副边基准归算、容量基准不一致拒绝、两个 xfm1 剖面端到端求解与 JSON 往返一致性；线路对地电容另做折算闭式、半充电平分、断开相不挂电容与 13 节点剖面端到端抬升量级；provenance 另做「缺来源 / 缺电压区基准必须 Err」与导出文档字段核对；IEEE 4 / IEEE 13 剖面另做收敛、有限值与有功平衡自检；网络 JSON 读写含往返一致性与九类非法输入失败路径用例；CSV 网络输入覆盖合法馈线与变压器支路解析、CSV→JSON 往返一致及同类非法输入失败路径；网络 CSV 往返另加逐字段相等（`==`）用例，覆盖 `y_shunt`、`s_delta`、变压器支路与逐相变比；LDC 另做分相独立停位（不平衡负荷下三相停在三个不同档位）、一相限位不拖住其余相、以及真实剖面可复现停位（a=+8 / b=+5 / c=+7，9 次求解）的断言；结果 CSV 覆盖与结果 JSON 的往返容差一致及引号单元格拒绝用例。

`scan_single_phase_outages` 会在保持其余开关状态不变的前提下，依次断开每条支路的 a/b/c 相，并记录收敛状态、最低/最高电压、越限数量、有功损耗和迭代次数。场景先按 `ContingencyStatus` 分级：`Rejected`（配置/拓扑拒绝）、`NonConverged`（未收敛或非有限值）属于求解失败；`Nominal`、`VoltageViolation`、`DeEnergized` 属于成功工况。每条场景同时给出受影响节点数、失电相数、整节点断电数、失供有功（标幺）和严重度评分；`rank_phase_contingencies` 按严重度降序稳定排序，`phase_contingencies_to_csv` / `phase_contingencies_to_json` 可导出稳定、可复现的评审材料。当前能力是配电网单相导体故障筛查，不等同于完整支路三相退出、重构或保护配合分析。

`ContingencyStatus::from_sweep_error` 把公开的 `SweepErr` 映射到场景分级；`contingency_failed` 是失败场景行的公开构造入口，供外部自有情景筛查循环按同一行结构记录求解失败工况。需要注意：内置扫描在合法径向基准上不会逐场景产出 `Rejected` / `NonConverged` 行——场景只改动开关状态，拓扑与求解配置共享基准，基准不收敛时整个扫描直接返回错误；这两类失败行面向外部逐个求解自建场景的调用方。

## 已知边界

范围（哪些能力已支持、哪些是后续里程碑、哪些是永久非目标，每条的证据与预算）
**只在 [`docs/SCOPE.md`](./docs/SCOPE.md) 定义一次**；本节不再复述能力清单。
定性地说：默认三相求解器是三线制，另有显式四导体 `sweep4`（M1 第 1 段）与单独的四线制参考算例；官方 IEEE 123 模型本身是三线，全模型 M1b 0.6.9 已达标（XFM1 Δ-Δ 1/1、RegControl 7/7、ZIP 32/32、源阻抗 1/1；max |dV| 5.486210e-06 p.u.@83.1 ≤5e-3；两侧 `controlmode=static` 同口径）。不覆盖环网、PV 节点、动态与谐波，也不取代 OpenDSS /
pandapower 这类系统级工具。

- 未经校验的拓扑直接交给 `solver/flow.mbt`、`ybus/ybus.mbt` 会以数组越界 abort；这属于
  调用方违约的前置条件，不是内核可恢复的错误路径。调用方应先通过 `build_topology` 校验，
  或直接使用 `solve_validated`。

## 开源与来源

核心求解器为 MoonBit 原生实现。OpenDSSDirect 和独立 Python 求解器只用于外部对照，不参与库的运行时实现。标准算例、参考来源和许可证说明记录在仓库文档及脚本中。

## 许可证

MIT，见 [`LICENSE`](./LICENSE)。
