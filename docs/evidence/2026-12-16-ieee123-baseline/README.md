# IEEE 123 三线官方模型基线 + 官方节点子集对照（M1 第 2 段 · 验收 ②③）

**一句话**：本目录记录 **官方 IEEE 123 三线模型**（`cases/ieee123/IEEE123Master.dss`，
`nphases=3`，没有中性导体）的两步材料：

1. **阶段 1 单侧基线**（`01_opendss_baseline.txt`）：OpenDSS 编译并求解**全模型**，输出
   逐母线电压、逐线路电流、三相线路零序电流 `I0`、逐母线 `VUF`，作为后续对照的参考台账；
2. **阶段 2 路线 A 官方节点子集两侧对照**（`subset.json` + `scripts/check_ieee123_subset.py`）：
   在**同一份官方模型**上只保留官方节点子集 `{150, 150r, 149, 1}` 的官方元件，其他两侧
   都禁用，比逐母线电压、逐线路电流、零序电流 `I0`、`VUF` 四类量。**结果 PASS（容差
   `1e-3`）**。

**口径铁律（必须和数字一起读）**：

- 官方 123 是**三线模型**，②③ 的对照是「**同一份官方三线模型 + 官方节点子集**」两侧对照，
  **不是全模型**（132 母线 / 126 线路），**不是四线制**。
- **`VUF` 的量级限制（③ 的边界；2026-12-16 已由不平衡子集补强）**：本目录的平衡子集上 `VUF`
  实测只有 `1e-4`–`1e-2` 百分点（母线 1 最大 `0.014733` %），比全模型的 `1.143379` %
  （母线 300）低两个数量级，说明这个平衡子集里没有量级足够的不平衡源。③ 的 E1 已在
  `../2026-12-16-ieee123-imbalance/` 的**官方不平衡子集**（单相负荷 `S66c`）上补强：最大
  `VUF` 实测 `0.326454 % @ 66`（两侧差 `3.272e-05` 百分点），比本目录平衡子集高约 22 倍；
  后续多负荷不平衡子集（`../2026-12-16-ieee123-imbalance-multi/`，9 条 phase-1 负荷）把
  规则内上限提高到 `0.433761 % @ 51`，但仍未达到 `≥0.5 %` 目标；全模型 `1.143379 %` 量级
  的 ③ 仍属于 M1b（未做）。②零序电流在三组子集上都非零且两侧一致（本目录 `0.008949 p.u.`，
  单负荷不平衡子集 `0.016794 p.u.`，多负荷不平衡子集 `0.004547`–`0.062947 p.u.`）。
- 验收 ① 的逐中性线电流是另一个算例：本仓自建的**显式四线制**算例（3 母线 × 4 导体、
  根中性点单点直接接地），见 `../2026-12-16-four-wire-reference/`。**禁止**写「与官方
  IEEE 123 的四线制一致」。
- 不得用 33 节点或星形等效代替（SCOPE §5 M1 验收 ④）。
- 对照容差 `1e-3`（子集）比 IEEE 13 基线的 `3e-4` 宽，理由写入下文与 `docs/VERIFICATION.md`
  §5；**不为好看去收紧或放宽**，也不改既有 `KNOWN-DIFFERENCE`。
- `controlmode=off` 是参考运行的属性，不是容差放宽：本机 `opendssdirect 0.9.4` 静默拒绝
  `controlmode=on`（IEEE 13 台账已记录同一现象），基线里 4 台调节器停在默认档。

## 运行环境（2026-12-16 本机实测）

| 项 | 值 |
|---|---|
| opendssdirect | `0.9.4`（`opendssdirect.__version__`） |
| Python | `3.13.5` |
| OS | `Windows-11-10.0.22631-SP0` |
| moon | 本机工具链，`--target native` 跑示例 |

脚本开头打印 `opendssdirect <ver> | Python <ver> | <platform>`，每次运行自带环境。

**跨解释器复跑**：维护者 2026-12-16 在 **Python 3.13.16** / 同一 `opendssdirect 0.9.4` 上重跑
`check_ieee123_opendss.py` 与 `check_ieee123_subset.py`，输出除 `environment` 行的 Python 小版本外
逐位不变（`|I0| max = 56.388417 A @ l115`、`VUF max = 1.143379 % @ 300`、132 母线 / 71 三相、
126 线路 / 67 三相、子集 `PASS` 且 `I0` 两侧同为 `0.008949 p.u.`），两个脚本 exit 0；本目录的
`01_opendss_baseline.txt` 保持首次取证时的 Python 3.13.5 版本不替换。

## 模型来源与许可

- 官方三线模型在 `cases/ieee123/`（四份文件与取证记录见该目录 README）：
  `IEEE123Master.dss`（15574 B）、`IEEELineCodes.DSS`（11851 B）、
  `IEEE123Loads.DSS`（8289 B）、`IEEE123Regulators.DSS`（1861 B）。
- 上游 `tshort/OpenDSS` `Distrib/IEEETestCases/123Bus/`，目录最新提交
  `f5ed1d8588de3ebb5fbba4d0f135c85a2de0776d`（`2017-11-06T01:37:16Z`），取文件日期
  2026-12-16；许可 BSD-3-Clause（与 `cases/ieee13/`、`cases/ieee4/` 同源）。

## 文件与角色

| 文件 / 脚本 | 作用 |
|---|---|
| `01_opendss_baseline.txt`（414 行） | 阶段 1：OpenDSS 在全模型上的单侧基线输出（母线电压、线路电流、I0、VUF、统计摘要） |
| `scripts/check_ieee123_opendss.py` | 生成 `01_opendss_baseline.txt`；逐条命令走 `run()`，失败打印命令并 exit 1 |
| `subset.json` | 阶段 2 的唯一数据源：OpenDSS 在子集上的电压/电流/I0/VUF、`l115` 与 `sw1` 的 R/X 矩阵及长度、`reg1a`/`sw1`/`l115`/`S1a` 的元数据 |
| `scripts/check_ieee123_subset.py` | 在官方模型上禁用子集外元件、求解、写 `subset.json`，再跑 MoonBit 示例并逐项比对（容差 `1e-3`） |
| `scripts/gen_ieee123_subset.py` | 读 `subset.json`，生成 `dist/ieee123_subset.mbt`（`case_ieee123_subset()`），不另写常量 |
| `examples/ieee123_subset_demo/` | 求解 `case_ieee123_subset()`，打印 `v/i/i0/vuf` 行供脚本解析 |

## 复现命令（仓库根目录）

```sh
python scripts/check_ieee123_opendss.py
python scripts/check_ieee123_subset.py
# 只有改动了 subset.json 才需要重新生成 MoonBit 侧算例：
python scripts/gen_ieee123_subset.py
moon run examples/ieee123_subset_demo --target native
```

两条 `check_*.py` 都返回 exit 0；`check_ieee123_subset.py` 同一条命令跑两侧
（OpenDSS 侧在 Python 内求解，MoonBit 侧由脚本调 `moon run ... --target native`）。

跨平台细节：`IEEE123Master.dss` 第 31 行写的是 `Redirect IEEELinecodes.DSS`，而仓库里
文件名是 `IEEELineCodes.DSS`（大小写不同）。Windows 文件系统大小写不敏感，本机直接
编译成功；Linux（CI ubuntu）会找不到 redirect 文件。两个脚本现在都先把 `cases/ieee123/`
的四个 DSS 暂存到临时目录，并在大小写敏感文件系统上补一份 `IEEELinecodes.DSS` 别名再
`compile`——仓库里的官方文件一个字不改，Windows 本地结果与修复前逐位相同。

## 阶段 1：全模型 OpenDSS 单侧基线

命令与结果（`python scripts/check_ieee123_opendss.py` 的输出摘要，首行环境见上）：

```
environment: opendssdirect 0.9.4 | Python 3.13.5 | Windows-11-10.0.22631-SP0
commands: compile cases/ieee123/IEEE123Master.dss; set controlmode=off; solve
converged: True  iterations: 3
buses=132 three_phase=71
lines=126 three_phase=67
i0 max |I0| = 56.388417 A at l115
VUF max = 1.143379 % at 300
```

- `controlmode=off`：见上文口径；该构建下 `controlmode=on` 被静默拒绝，调节器停在默认档。
- 输出文件 `01_opendss_baseline.txt` 含全部逐母线/逐线路数据与四条汇总行
  （`buses_total 132 buses_with_three_phases 71`、`lines_total 126 three_phase_lines 67`、
  `i0_max_abs_A 56.388417 at l115`、`vuf_max 1.143379 at 300`）。
- 官方模型自身元素盘点与全模型缺口见 `docs/ieee123-gap.md`；这份基线是**单侧**参考
  台账，**不**与 MoonBit 全模型对照（M1b 未做）。

## 阶段 2：路线 A 官方节点子集两侧对照

### 子集是什么（四节点三支路，全部来自官方模型）

| 官方元件 | 官方位置 | 保留内容 |
|---|---|---|
| 源 | `Vsource.source`（额定 4.16 kV） | 官方源，节点 `150` |
| `transformer.reg1a` | master 25 行 | 3 相 wye-wye，5000 kVA，4.16/4.16 kV，`XHL=0.001`，`%LoadLoss=0.00001`，固定默认档（`controlmode=off`）；150 → 150r |
| `line.sw1` | master 173 行 | 常合开关短线路，`RMatrix` 对角 `0.001 Ω/unit`、`Length=0.001` → 总 `1e-6 Ω`；150r → 149 |
| `line.l115` | master 49 行 | `LineCode=1`、`Length=0.4 mi` 的三相线路；149 → 1 |
| `load.s1a` | Loads 首行 | 母线 1 a 相，Wye，`Model=1`，`kV=2.4`，`40 kW + j20 kvar` |

OpenDSS 侧：`compile` 官方 master → `set controlmode=off` → `solve` → 遍历
`AllElementNames()`，把不在 `{line.sw1, line.l115, load.s1a, transformer.reg1a,
vsource.source}` 里的 `line./load./transformer./capacitor./regcontrol.` 元素全部
`disable` → 再 `solve`。MoonBit 侧：`dist/ieee123_subset.mbt` 是同一份
`subset.json` 的 p.u. 换算（基准 `5000 kVA` 三相 / `4.16 kV` 线电压，`Z_base =
4.16²/5 = 3.46112 Ω`，`I_base = 5000/(√3×4.16) = 693.9 A`）；两侧不各写矩阵常量。
`reg1a` 在 MoonBit 侧用 `TxNameplate::from_windings(4.16, 4.16, 5000.0, 1.0e-05, 0.0,
0.001, 1.0)` + `TxSpec::from_nameplate`，`sw1` 的 3×3 矩阵同样取 OpenDSS `Lines.RMatrix()` /
`XMatrix()` × `Length` 后除以 `Z_base`（修复前旧生成器误把 `r1=1e-3 Ω` 当总电阻，放大 1000 倍；0.6.4 已修），
`l115` 的 3×3 矩阵取 OpenDSS `Lines.RMatrix()` / `XMatrix()` × `Length` 后除以
`Z_base`；`S1a` 每相基准功率为 `5000/3 kVA`，即 `p=0.024`、`q=0.012 p.u.`（a 相）。

### 容差为什么是 `1e-3`（不是 13 节点的 `3e-4`）

子集虽然只有 4 个节点，却同时包含：一台调节器变压器（`reg1a`，`XHL=0.001%`、
`%LoadLoss=0.00001%` 的极小漏抗，数值上接近理想变比）、一条开关短线路（`sw1`，
`r1=r0=1e-3 Ω` 量级）、一条 `LineCode=1` 的 3×3 矩阵线路（`l115`，含相间互阻抗）和
一个**不平衡单相**负荷（只有 a 相有 `S1a`），且 `I0 = (Ia+Ib+Ic)/3` 是三个电流分量
的组合、`VUF` 以百分点为单位（数值很小但相角/负序对误差敏感）。这些与 IEEE 13 基线
的建模差不同源，`1e-3` 是给这几类量共用一个绝对门限的取值；实测全部落在 `2.59e-5`
以内（见下表），**没有**因为不通过而放宽。

### 结果（2026-12-16，本机，`python scripts/check_ieee123_subset.py`，exit 0）

```
subset buses=150,150r,149,1 lines=sw1,l115
max |dV|   = 7.910e-07 pu  at 1.1
max |dI|   = 1.967e-06 pu  at l115.2
max |dI0|  = 2.063e-07 pu  at l115
max |dVUF| = 2.586e-05 pp  at 150
```

零序电流与 VUF 逐项：

| 量 | OpenDSS | MoonBit | 差 |
|---|---:|---:|---:|
| `I0 sw1` | 0.008949 @ -26.591° p.u. | 0.008949 @ -26.591° p.u. | 2.063e-07 p.u. |
| `I0 l115` | 0.008949 @ -26.591° p.u. | 0.008949 @ -26.591° p.u. | 2.063e-07 p.u. |
| `VUF 150` | 0.000026 % | 0.000000 % | 2.6e-05 pp |
| `VUF 150r` | 0.000035 % | 0.000009 % | 2.6e-05 pp |
| `VUF 149` | 0.000035 % | 0.000009 % | 2.6e-05 pp |
| `VUF 1` | 0.014733 % | 0.014710 % | 2.3e-05 pp |

- 逐母线电压（4 母线 × 3 相）最大差 `7.910e-07 p.u.`（`1.1`）；
- 逐线路电流（2 线路 × 3 相）最大差 `1.967e-06 p.u.`（`l115.2`）；
- 逐线路零序电流最大差 `2.063e-07 p.u.`（`l115`，`sw1` 同量级）；
- 逐母线 VUF（4 个三相母线）最大差 `2.586e-05` 百分点（`150`）；
- 结论：**PASS**（容差 `1e-3`）；`scripts/check_ieee123_subset.py` exit 0。
  脚本末尾固定打印 `official-node subset, not the full model` 与
  `reference solved by OpenDSS; same official nodes/lines/load, everything else disabled on both sides`。

### 0.6.4 修复 `sw1` 1000× 换算 bug 与 cmatrix 独立对照

- 旧 `gen_ieee123_subset.py` 把 `sw1` 硬编码 `r1=1e-3 Ω` 当总电阻（实际 OpenDSS 为
  `0.001 Ω/unit × Length 0.001 = 1e-6 Ω`），旧生成物 `Zaa = 2.889238e-4 p.u.` 被放大 1000 倍。
  修复后为 `2.88924e-7 p.u.`（`dist/ieee123_subset.mbt` 重新生成，新增单测
  `dist/ieee123_cmatrix_test.mbt` 锁定三个子集；四后端测试 249 → 250）。修复前实测
  max `|dV|` `7.795e-06`、max `|dI0|` `1.555e-07 p.u.`、max `|dVUF|` `2.240e-04 pp`；
  修复后如本节上表（max `|dV|` 下降约 10 倍、max `|dVUF|` 下降约 8.7 倍）。
- 独立对照：`scripts/audit_ieee123_cmatrix.py` 导出官方 126 条线路的 R/X/C 3×3 矩阵，与
  `dist/` 三个算例覆盖的 26 条线路 / 246 个元素逐条对比，修复后最大差 `4.992e-13 p.u.`
  （12 位小数舍入）；0.5% 缺口归因四桶估算、修复前后对照与两个选项代价见
  `../2026-12-17-ieee123-cmatrix/README.md`。

### 0.6.5 相间充电 CMatrix 3×3 接入后记

- 0.6.5 起 `case_ieee123_subset()` 默认带 CMatrix 3×3 相间充电；`check_ieee123_subset.py`
  跑 OpenDSS/本库 cmatrix ON/OFF 四组（tol `1e-3` 未改）：ON max `|dV|` `7.919e-07`、
  max `|dI|` `7.091e-07`、max `|dI0|` `2.363e-07 p.u.`、max `|dVUF|` `2.586e-05 pp`；
  OFF 为 `7.920e-07` / `7.089e-07` / `2.363e-07` / `2.586e-05`；接入前（0.6.4 无充电）
  `7.910e-07` / `1.967e-06` / `2.063e-07` / `2.586e-05`。本目录上表保留 0.6.4 快照；
  新证据见 `../2026-12-17-ieee123-cmatrix-solver/README.md`。

## 这一条在 SCOPE 里的状态

- M1 第 1 段（四线制内核）已交付；验收 ① 已有 E1（显式四线制算例，另目录）；
- 验收 ②③ 在本目录拿到 **M1a 的 E1**（官方三线模型 + 官方节点子集）；
- **M1b（全模型 132 母线）未做**，缺口与代价见 `docs/ieee123-gap.md`；
- SCOPE §5 M1 仍是「后续里程碑」（M1a 完成 / M1b 未做），本文不把它写成「已支持」。
