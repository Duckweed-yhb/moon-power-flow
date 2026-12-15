# 显式四线制参考算例（M1 第 2 段 · 验收 ①）

**一句话**：这是一个**本仓自建**的显式四线制算例（3 母线、4 根导体、根中性点单点直接接地），
**参考解由 OpenDSS 求解，网络数据由本仓构造**。它验证的是「本库 `sweep4` 与 OpenDSS 在同一份
4×4 矩阵下解同一组方程」，**不是**「与官方 IEEE 123 一致」——官方 IEEE 123 的 OpenDSS 模型是
三线（`nphases=3`，没有中性导体），需要它的地方在验收 ②③（另文，未在本目录）。

## 单一数据源

`four_wire_case.json` 是唯一一份 4×4 矩阵与负荷数据：

| 读取方 | 怎么读 |
|---|---|
| OpenDSS 侧 | `scripts/check_fourwire_opendss.py` 直接读 JSON，把 `r_ohm` / `x_ohm` 以下三角形式喂给 `New Line … phases=4 rmatrix=… xmatrix=…` |
| MoonBit 侧 | `scripts/gen_fourwire_case.py` 读同一份 JSON，生成 `dist/fourwire_case.mbt`（`case_fourwire_demo()`）；生成物里只有从 JSON 换算来的 p.u. 常量 |

两侧脚本**都不另写一份矩阵常量**；要改算例只改 JSON 再跑生成器。

## 4×4 矩阵的构造假设（这是构造，不是引用）

- 基准：`S_base = 5000 kVA`（三相）、`V_LL = 4.16 kV` → `Z_base = 4.16² / 5 = 3.46112 Ω`。
- 每条线路给一个**对称** 4×4 矩阵（导体顺序 a, b, c, n），单位是**整条线路的欧姆数**（两侧都以
  「整条线」为口径：OpenDSS 用 `length=1 units=none`，MoonBit 侧直接除以 `Z_base`）。
- 对角：相自阻抗取 `0.40 + j0.90 Ω`（L1）/ `0.30 + j0.70 Ω`（L2）；中性线自阻抗取
  `0.60 + j0.70 Ω`（L1）/ `0.45 + j0.55 Ω`（L2）——**中性线细一档、阻抗高于相导体**，
  是构造时唯一想要的性质。
- 相间互阻抗取自阻抗实部的约 1/4、虚部的约 1/4（L1：`0.10 + j0.25`，L2：`0.08 + j0.20`）；
  相—中性互阻抗更小（L1：`0.08 + j0.18`，L2：`0.06 + j0.14`）。
- 选值约束：每条线路的行对角占优（例如 L1 第 1 行 `0.40 > 0.10+0.10+0.08`，`0.90 > 0.25+0.25+0.18`），
  避免构造出非正定矩阵；不对应任何真实导线的几何/间距——这个算例只用来比求解器。
- 负荷：母线 1 a 相 `600 kW + j200 kvar`；母线 2 b 相 `400 kW + j150 kvar`、c 相 `250 kW + j80 kvar`，
  全部恒功率、相—中性点接入；**故意不平衡**，这样中性线才有电流可比。
- 中性点接法：**根中性点单点直接接地**（OpenDSS 用 `1e-6 Ω` 电抗器把 `src.4` 接到地；MoonBit 侧
  `Grounding::Solid`）。第 1 段的 `sweep4` 只支持 `Solid` / `Impedance`，这个算例是 `Solid`，
  不涉及浮置中性点（`Isolated` 仍被 `FwNet::from_dist` 拒绝）。

## OpenDSS 侧的建模细节（也要说清）

- `New Circuit.fw bus1=src basekv=4.16 pu=1.0 phases=3 r1=0 x1=0.0001 r0=0 x0=0.0001`（理想源，内阻 1e-4 p.u. 量级）；
- 线路 `phases=4 bus1=src.1.2.3.4 bus2=b1.1.2.3.4 rmatrix=[…] xmatrix=[…] cmatrix=[0…] length=1 units=none`；
- 负荷 `phases=1 bus1=b1.1.4 kV=2.4018 kW=… kvar=… model=1 vminpu=0.5 vmaxpu=1.5`：
  两个节点是「相 + 中性」，`vminpu/vmaxpu` 放宽是为了让恒功率在 0.92–0.94 p.u. 的电压下仍然成立
  （默认 `vminpu=0.95` 会把恒功率负荷折成恒阻抗，之前这一条把负荷从 600 kW 折成 542 kW）。
- 调试时踩到一个 OpenDSS 坑：负荷最初叫 `L1/L2/L3`，与线路 `L1/L2` **重名**，三个负荷被合并成
  最后一个（250 kW）。改成 `LD1/LD2/LD3` 后正常。记录在此，免得下次再踩。

## 运行环境（2026-12-16 本机实测）

| 项 | 值 |
|---|---|
| opendssdirect | `0.9.4`（`opendssdirect.__version__`） |
| Python | `3.13.5` |
| OS | `Windows-11-10.0.22631-SP0` |

脚本开头会打印这一行环境信息（`opendssdirect <ver> | Python <ver> | <platform>`），
所以每次运行的输出自带环境，不靠事后记忆。

**曾经踩到的坑（已改实现）**：根中性点原先用 `new reactor.gnd bus1=src.4 bus2=src.0 r=1e-6 x=0`
接地，在 Windows 的 opendssdirect 上会**偶发**抛
`DSSException (#303) ... System error, (OS Code 6): 句柄无效`，同一条命令重复跑会 OK / FAIL
交替（把 `bus2` 写成 `0` 也一样）。现在改成 `new line.gnd phases=1 bus1=src.4 bus2=src.0
r1=1e-6 x1=0 length=1 units=none`（单导体线路接地），并在脚本里对每条 `Text.Command`
做「失败则打印该条命令 + `exit 1`」，不再捕裸异常。改后连续跑两次均 exit 0、逐行数字相同。

**CI**：`.github/workflows/ci.yml` 的 `examples` job 新增步骤
`Compare explicit four-wire case with OpenDSS`（ubuntu-latest，`pip install opendssdirect.py==0.9.4`），
与本机同一脚本、同一容差；Linux 上参考解可自证。

## 结果（2026-12-16，本机，`python scripts/check_fourwire_opendss.py`）

容差 `3e-4 p.u.`（相电流量级起步，同时用于电流与电压）。

| 线路 | 导体 | \|I\| MoonBit (p.u.) | \|I\| OpenDSS (p.u.) | \|ΔI\| (p.u.) |
|---|---|---:|---:|---:|
| L1 | a | 0.426576973 | 0.426461626 | 1.158e-04 |
| L1 | b | 0.285189957 | 0.285200738 | 1.292e-05 |
| L1 | c | 0.157023593 | 0.157049497 | 2.663e-05 |
| **L1** | **n** | **0.207456461** | **0.207336842** | **1.262e-04** |
| L2 | a | 0 | 0 | 1.18e-15 |
| L2 | b | 0.285189957 | 0.285200738 | 1.292e-05 |
| L2 | c | 0.157023593 | 0.157049497 | 2.663e-05 |
| **L2** | **n** | **0.265138642** | **0.265141984** | **1.511e-05** |

- 逐母线电压（3 母线 × 4 导体）最大差：`2.864e-05 p.u.`（b2 的中性点）
- 逐线路电流（2 线路 × 4 导体）最大差：`1.262e-04 p.u.`（L1 的中性线）
- 结论：**PASS**（容差 3e-4 p.u.）；`scripts/check_fourwire_opendss.py` exit 0。

残差（1e-4 量级）没有压到机器精度：OpenDSS 的收敛容差默认 `1e-4`、根中性点串了 `1e-6 Ω`
的接地电抗、电压/电流分别取 pu 与 A 再换算——数量级对得上，所以容差取 `3e-4 p.u.`；
**没有**为了好看去收紧或放宽。

## 这一条在 SCOPE 里的状态

M1 仍是「后续里程碑」：本目录只覆盖验收 ①（逐条中性线电流，对显式四线制参考）；
验收 ②③（官方 IEEE 123 的零序电流与 VUF）未做，因此 M1 未完成。
