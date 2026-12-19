# IEEE 123 节点测试馈线（OpenDSS 官方模型，三线）

## 来源与许可

- 上游：`tshort/OpenDSS` 的 `Distrib/IEEETestCases/123Bus/`（EPRI OpenDSS 官方测试馈线的镜像仓库），
  `https://raw.githubusercontent.com/tshort/OpenDSS/master/Distrib/IEEETestCases/123Bus/<文件>`。
- 取文件时该目录最新一次提交（GitHub API `commits?path=Distrib/IEEETestCases/123Bus`）：
  `f5ed1d8588de3ebb5fbba4d0f135c85a2de0776d`，日期 `2017-11-06T01:37:16Z`；取文件日期 2026-12-16。
- 许可：OpenDSS 为 BSD-3-Clause（与 `cases/ieee13/`、`cases/ieee4/` 同源同许可）。

| 文件 | 字节 |
|---|---:|
| `IEEE123Master.dss` | 15574 |
| `IEEELineCodes.DSS` | 11851 |
| `IEEE123Loads.DSS` | 8289 |
| `IEEE123Regulators.DSS` | 1861 |

## 模型要点（读文件得到，不是推测）

- 三线模型：线码 `New linecode.N nphases=3 BaseFreq=60`（`IEEELineCodes.DSS`，52 段 `rmatrix`），
  没有第 4 根导体（`nphases=4` / `phases=4` 全文 0 次）。
- `IEEE123Master.dss`：`New Circuit`（4.16 kV）+ 122 条线路（`l1..l122`）+ 8 个开关（`sw1..sw8`，
  是 `r1=1e-3` 的小阻抗线路）+ 4 台调节器（`reg1a..d`，`transformer` + `RegControl`）+
  变压器 `XFM1`（4.16/0.48 kV，供母线 610）+ 4 组电容（`c83`、`c88a`、`c90b`、`c92c`）。
- `IEEE123Loads.DSS`：85 条 `New Load`，单相/两相/三相都有，`Conn=Wye` 与 `Conn=Delta` 混用。
- `IEEE123Regulators.DSS`：4 台单相调节器变压器。

## 状态（2026-12-17 更新）

- **阶段 1 基线**：`scripts/check_ieee123_opendss.py` 编译求解官方全模型并输出
  `docs/evidence/2026-12-16-ieee123-baseline/01_opendss_baseline.txt`（132 母线 /
  126 线路 / 3 次迭代；`max |I0| = 56.388417 A @ l115`；`VUF max = 1.143379 % @ 300`；
  `controlmode=off`，本机 opendssdirect 0.9.4 静默拒绝 `controlmode=on`）。
- **阶段 2 路线 A**：`scripts/check_ieee123_subset.py` 在**同一份官方模型**上只保留官方
  节点子集 `{150, 150r, 149, 1}` 的官方元件（`reg1a`、`sw1`、`l115`、`S1a`，其余两侧
  都禁用），两侧对照 PASS（tol `1e-3`）：cmatrix ON max \|dV\| `7.919e-07`、max \|dI\| `7.091e-07`、
  max \|dI0\| `2.363e-07 p.u.`、max \|dVUF\| `2.586e-05` 百分点（OFF 对照也 PASS）；MoonBit 侧算例由
  `scripts/gen_ieee123_subset.py` 从 `subset.json` 生成 `dist/ieee123_subset.mbt`，
  `examples/ieee123_subset_demo` 供脚本解析。证据与容差依据见
  `docs/evidence/2026-12-16-ieee123-baseline/README.md`。2026-12-17 OpenDSS cmatrix（R/X/C 3×3 含互感）独立对照
  导出全部 126 条线路，`dist/` 26 条 / 246 元素修复后最大差 `4.992e-13 p.u.`；唯一真实 bug 是平衡子集
  `sw1` 放大 1000 倍（0.6.4 已修并加单测）；0.5% 缺口归因估算主因是全模型其余负荷 + 拓扑（约 94%），
  证据见 `docs/evidence/2026-12-17-ieee123-cmatrix/`。2026-12-17（0.6.5）相间充电 CMatrix 3×3 已接入
  求解器与生成器（`Y3` / `with_line_charging_matrix` / `sweep` 回代；p.u. 基准 `Z_base = 3.46112 Ω`，
  pi 两端各半），平衡子集与多负荷不平衡子集上 OpenDSS/本库 cmatrix ON/OFF 四组 PASS（tol `1e-3` 未改；
  多负荷子集 ON max |dV| `5.455e-06`、max |dI| `5.552e-06 p.u.`、max |dVUF| `1.819e-04 pp`），
  证据见 `docs/evidence/2026-12-17-ieee123-cmatrix-solver/`。
- **M1a 完成（① + 官方节点子集的 ②③）；M1b（全模型 132 母线）0.6.9 已达标**：XFM1 Δ-Δ 1/1 + RegControl 7/7 闭环（两侧 `controlmode=static`，7 抽头与 OpenDSS 逐项一致），max |dV| 5.486210e-06 p.u.@83.1 ≤5e-3、max |dI| 2.412898e-05 p.u.@l115.3、VUF 差 1.555525e-04 pp@300；历史缺口与代价见
  `docs/ieee123-gap.md`；M1 已完成并移入 SCOPE §3 第 14 项。0.6.10（2026-12-19）两种口径并列达标：口径 A 闭环 `controlmode=static` max |dV| 5.486210e-06 p.u.@83.1；口径 B 防御性 `controlmode=off` + 仅补 XFM1 Δ-Δ + 固定 tap=1 max |dV| 2.464782e-03 p.u.@114.1（均 ≤5e-3；口径 B 的 max |dI|/VUF 仍是 0.6.8 残差，结论严格限定为 max |dV| 判据；证据 `docs/evidence/2026-12-19-defensive-xfm1-off/`）；第二参照保持 OpenDSS（`docs/PANDAPOWER-123.md`）。
  0.6.5 接入的相间充电 CMatrix 3×3 只覆盖当前官方节点子集；0.6.7 已用 `scripts/ieee123_full_loader.py` + `gen_ieee123_full.py` 载入全模型（132 母线 / 126 line 含 8 开关 / 8 变压器（7 调节器 + XFM1）/ 7 RegControl / 91 负荷 / 4 电容）并解出 12 迭代自洽基线（max |I0| 63.460822 A@l115、VUF max 1.292173%@300；趋势 max |dV| 2.089094e-2 p.u.@610.1、max |dI| 5.017342e-2 p.u.@l115.1、VUF 差 1.487944e-1 pp@300，未达 0.5%，M1b 未完成；部分接入 RegControl 闭环 0/7、Model=2 17 + Model=5 15 恒功率、XFM1 Δ-Δ 0/1、源阻抗 0/1），证据见 `docs/evidence/2026-12-18-ieee123-full-load/`。2026-12-18（0.6.8）接入 Model=2 17 + Model=5 15 的 ZIP 电压特征 32/32（系数取自 opendssdirect Model/ZipV，Delta `v0=1.732`）与源串联阻抗 1/1（`Z_base=3.46112 Ω`，`z0=z1=z2=j2.889238e-5 p.u.`，根母线 150 不再是理想 1.0），MoonBit 10 迭代、max |I0| 58.269580 A@l115、VUF max 1.191434%@300（OpenDSS 3 迭代 56.388417 A@l115 / 1.143379%@300）；趋势 max |dV| 1.695597e-2 p.u.@610.1、max |dI| 9.739914e-3 p.u.@l115.1、VUF 差 4.919258e-2 pp@95（较 0.6.7 的 2.089094e-2 / 5.017342e-2 / 1.487944e-1 缩小，但仍在 0.5% 之外，M1b 未完成；剩余部分接入 RegControl 闭环 0/7、XFM1 Δ-Δ 0/1），证据见 `docs/evidence/2026-12-18-ieee123-zip-source/`。2026-12-19（0.6.9）接入 XFM1 Δ-Δ 相量映射/零序阻断 1/1 与 RegControl 7/7 闭环（参数取自 opendssdirect，两侧 `controlmode=static`；最终抽头 `6/0/2/0/10/4/6` 与 OpenDSS 逐项一致），MoonBit 10 迭代/控制 5 轮、max |I0| 58.849010 A@l115、VUF max 1.061458%@160，趋势 max |dV| 5.486210e-6 p.u.@83.1（≤5e-3，**M1b 达标**）、max |dI| 2.412898e-5 p.u.@l115.3、VUF 差 1.555525e-4 pp@300（0.6.8 旧值并列 `previous_0_6_8`），证据见 `docs/evidence/2026-12-19-xfm1-regcontrol/`。

口径铁律（写给下一位，避免混说）：

- 官方 IEEE 123 是**三线**模型：②③ 要用它，写「**同一份三线模型两侧对照**」；
  本目录的对照还只是**官方节点子集**，不是全模型；
- ① 的逐条中性线电流是另一个算例（本仓自建的**显式四线制**算例，见
  `docs/evidence/2026-12-16-four-wire-reference/`），不能写成「与官方 IEEE 123 一致」，
  也不能写成「与官方 IEEE 123 的四线制一致」；
- 也不得用 33 节点或星形等效替代（SCOPE §5 M1 验收 ④）。
