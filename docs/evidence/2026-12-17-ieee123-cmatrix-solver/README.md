# IEEE 123 相间充电电容（OpenDSS CMatrix 3×3）接入求解器（0.6.5，2026-12-17）

**一句话**：把 OpenDSS 的 `CMatrix` 3×3（含相间互电容，非只有对角线）按与 0.6.4
`RMatrix/XMatrix × Length / Z_base` 相同的基准折算成 p.u. 写入 `dist/` 生成算例，并在
前推回代里以 `I_shunt = Y_diag·V + Y3·V` 并入节点导纳；在**平衡子集**
`{150, 150r, 149, 1}` 与**多负荷不平衡子集**（9 条 phase-1 负荷，25 母线 / 24 支路）上，
OpenDSS 与本库各自开启/关闭 cmatrix 各跑一次，同模式两侧逐项比对，容差 `1e-3` **未改**，
四组（ON / OFF × 两个子集）全部 PASS。

**口径边界（必须和数字一起读）**

- 这里仍是**官方三线模型 + 官方节点子集**（M1a 对照），**不是全模型（M1b）**、**不是四线制**；
  不把 M1b 写成「部分支持」或「已完成」，也不替 0.5% 缺口选 A/B 方案。
- 官方 DSS 文件未改（编译时的 `IEEELinecodes.DSS` 大小写别名仍只暂存在临时目录）；
  不拿 33 节点或星形等效代替 IEEE 123；既有 `KNOWN-DIFFERENCE` 与容差均未改。
- 归因不在本目录重复：0.5% 缺口归因（估算）见 `../2026-12-17-ieee123-cmatrix/README.md`
  与 `docs/ieee123-gap.md`。

## 基准与折算公式

| 项 | 值 |
|---|---|
| 基准容量 `S_base` | `5000 kVA`（三相） |
| 基准线电压 `V_base` | `4.16 kV` |
| 基准阻抗 `Z_base` | `4.16² / (5000/1000) = 3.46112 Ω` |
| 基准导纳 `Y_base` | `1 / Z_base = 0.288923 S` |
| 频率 | `60 Hz` |

- OpenDSS `Lines.CMatrix()` 返回**每单位长度**的电容矩阵（nF；与 `Lines.Length()`
  的数值单位一致，官方 123 数据的 `Length` 与 `RMatrix/XMatrix/CMatrix` 同单位直接相乘，
  与 0.6.4 的 `RMatrix/XMatrix × Length / Z_base` 口径一致）。
- 每条线路总电容 `C_total[nF] = CMatrix[nF/unit] × Length`；Pi 模型两端各半。
- 整条线路的相间充电导纳矩阵（p.u.，含互导纳符号）：
  `y_ij[p.u.] = j · 2π · 60 · C_ij[nF/unit] · Length · 1e-9 · Z_base`
  （`Y_pu = Y_S / Y_base = Y_S · Z_base`）。
- OpenDSS `CMatrix` 对角为正（对地电容），非对角为负（相间互容，例如 linecode 1 的
  `-0.920293787 / -0.350755566 / -0.585011253`），因此互导纳虚部为负。
- 例：`l115`（`linecode 1`，`Length=0.4`）的 CMatrix 对角
  `[2.851710072, 3.004631862, 2.71134756]` nF/unit，半矩阵（每端）对角虚部
  `7.44e-7 / 7.84e-7 / 7.08e-7 p.u.`，`ab` 互导纳虚部 `-2.40e-7 p.u.`（见
  `dist/charging_matrix_test.mbt` 回归锁定）。

## 实现（生成器 + 求解器）

- `dist/model.mbt`：新增对称 3×3 复导纳矩阵类型 `Y3`（`y3_zero` / `y3_symmetric` /
  `Y3::add` / `Y3::scale` / `Y3::mul` / `Y3::apply_switch` / `Y3::is_zero`）；
  `DistNode` 新增 `y_shunt_matrix : Y3` 字段与 `shunt_admittance_matrix()` /
  `make_with_shunt_matrix` / `with_shunt_matrix`，原有逐相 `y_shunt` 保留。
- `dist/charging.mbt`：新增 `with_line_charging_matrix(net, per_edge_y)`：把每条支路
  的 3×3 充电矩阵按 pi 模型折半并入 from/to 两端母线的 `y_shunt_matrix`；断开的相把行/
  列置零；原逐相 `y_shunt` 保留。
- `dist/sweep.mbt`：三相 `sweep` 回代把 `I_shunt = Y_diag·V + Y3·V` 一起计入节点电流
  （含相间互导纳，不只是对角线）；`sweep4` 同步加上 `Y3·V_pn`。
- 生成器 `scripts/gen_ieee123_subset.py` / `gen_ieee123_imbalance.py` /
  `gen_ieee123_imbalance_multi.py` 从 `subset.json` / `opendss.json` 读取
  `Lines.CMatrix()` 与 `Length`，把 p.u. 的 `y3_symmetric(...)` 写入 `dist/`；
  `case_ieee123_*()` 默认带 cmatrix 充电，另生成 `case_ieee123_*_no_charging()` 供
  cmatrix off 对照；demo 通过环境变量 `IEEE123_CMATRIX=off` 选择无充电变体。
- `scripts/check_ieee123_subset.py` / `check_ieee123_imbalance_multi.py` 现在各跑四遍
  （OpenDSS ON/OFF + MoonBit ON/OFF），同模式配对比较并写本目录 JSON；`check_ieee123_imbalance.py`
  同步 dump `cmatrix` 并用默认充电算例比对（tol `1e-3` 未改）。

## 两侧开启/关闭 cmatrix 逐项比对（tol `1e-3` 未改）

环境：`opendssdirect 0.9.4` / Python `3.13.16` / `Windows-11-10.0.22631-SP0`。
“接入前（legacy）”= OpenDSS cmatrix ON vs 0.6.4 本库（无充电），用于对照接入前后变化。

### 平衡子集 `{150, 150r, 149, 1}`（4 母线 / 3 支路 / 1 负荷；`subset.json`）

| 配对 | max \|dV\| (p.u.) | max \|dI\| (p.u.) | max \|dI0\| (p.u.) | max \|dVUF\| (pp) |
|---|---:|---:|---:|---:|
| **接入后 · cmatrix ON**（OpenDSS ON vs MoonBit ON） | **7.919e-07** @1.1 | **7.091e-07** @sw1.1 | 2.363e-07 @l115 | 2.586e-05 @150 |
| **接入后 · cmatrix OFF**（OpenDSS OFF vs MoonBit OFF） | 7.920e-07 @1.1 | 7.089e-07 @l115.1 | 2.363e-07 @l115 | 2.586e-05 @150 |
| 接入前 · legacy（OpenDSS ON vs MoonBit 无充电） | 7.910e-07 @1.1 | 1.967e-06 @l115.2 | 2.063e-07 @l115 | 2.586e-05 @150 |

开启/关闭 cmatrix 的实际作用量（ON−OFF）：
- OpenDSS：max `|dV|` `1.446e-08 p.u.`、max `|dI|` `1.967e-06 p.u.`、max `|dVUF|` `6.301e-08 pp`；
- MoonBit：max `|dV|` `1.441e-08 p.u.`、max `|dI|` `1.967e-06 p.u.`、max `|dVUF|` `6.268e-08 pp`
  （两侧作用量逐项一致到 `1e-10` 量级，说明 3×3 互容路径的符号与折算口径正确）。
- VUF：ON 时 OpenDSS / MoonBit 最大 `0.014733 % / 0.014710 %`（@1），OFF 时
  `0.014733 % / 0.014710 %`（@1）；`max |dVUF|` 主要由 `150` 母线（`0.000026 % vs 0`）决定。
- 接入前后变化：`max |dV|` `7.910e-07 → 7.919e-07`（基本不变，+0.1%），
  `max |dI|` `1.967e-06 → 7.091e-07`（**下降约 2.8 倍**），
  `max |dI0|` `2.063e-07 → 2.363e-07`（仍 <`2.4e-7`），
  `max |dVUF|` `2.586e-05 → 2.586e-05 pp`（不变）。

### 多负荷不平衡子集（25 母线 / 24 支路 / 9 条 phase-1 负荷；`imbalance_multi.json`）

| 配对 | max \|dV\| (p.u.) | max \|dI\| (p.u.) | max \|dI0\| (p.u.) | max \|dVUF\| (pp) |
|---|---:|---:|---:|---:|
| **接入后 · cmatrix ON**（OpenDSS ON vs MoonBit ON） | **5.455e-06** @150.1 | **5.552e-06** @l61.2 | 5.584e-07 @l115 | 1.819e-04 @150 |
| **接入后 · cmatrix OFF**（OpenDSS OFF vs MoonBit OFF） | 5.456e-06 @150.1 | 1.613e-06 @sw1.1 | 5.375e-07 @sw1 | 1.819e-04 @150 |
| 接入前 · legacy（OpenDSS ON vs MoonBit 无充电） | 6.785e-06 @63.1 | 4.615e-05 @sw1.2 | 3.820e-07 @sw3 | 1.819e-04 @150 |

开启/关闭 cmatrix 的实际作用量（ON−OFF）：
- OpenDSS：max `|dV|` `3.858e-06 p.u.`、max `|dI|` `4.615e-05 p.u.`、max `|dVUF|` `2.187e-05 pp`；
- MoonBit：max `|dV|` `3.857e-06 p.u.`、max `|dI|` `4.615e-05 p.u.`、max `|dVUF|` `2.186e-05 pp`
  （两侧逐项吻合）。
- 接入前后变化：`max |dV|` `6.785e-06 → 5.455e-06`（下降约 20%，现在落在母线 `150.1`，
  即 OpenDSS 源阻抗 vs 本库理想 slack 的既有差值，不在负荷母线），
  `max |dI|` `4.615e-05 → 5.552e-06`（**下降约 8.3 倍**），
  `max |dI0|` `3.820e-07 → 5.584e-07`（仍 <`6e-7 p.u.`；电流约定残差，远低于 `1e-3`），
  `max |dVUF|` `1.819e-04 → 1.819e-04 pp`（不变）。
- 最大 VUF：ON 时 OpenDSS `0.433761 % @51` / MoonBit `0.433610 % @51`（差 `1.516e-04 pp`）；
  OFF 时 OpenDSS `0.433739 % @51` / MoonBit `0.433588 % @51`。VUF 仍在 `<0.5%`，
  本任务不改变「规则内上限」的结论，也不改变 M1b 未做的口径。

### 单负荷不平衡子集（参考，非本任务强制四组）

`check_ieee123_imbalance.py` 用默认（充电开启）算例与 OpenDSS ON 比对仍 exit 0 PASS
（tol `1e-3` 未改）：max `|dV|` `1.455e-06 p.u.` @150.3、max `|dI|` `1.013e-05 p.u.` @l64.3、
max `|dI0|` `6.113e-07 p.u.` @l115、max `|dVUF|` `4.853e-05 pp` @150；
最大 VUF OpenDSS `0.326454 % @66` / MoonBit `0.326429 % @66`。

## 文件与复现

| 文件 | 内容 |
|---|---|
| `subset.json` | 平衡子集四组比较（ON/OFF/legacy）与 ON−OFF 作用量（由 `check_ieee123_subset.py` 写） |
| `imbalance_multi.json` | 多负荷子集四组比较（ON/OFF/legacy）与 ON−OFF 作用量（由 `check_ieee123_imbalance_multi.py` 写） |
| `README.md` | 本文件 |

```sh
# 用带 opendssdirect 的 Python（3.13.16 / opendssdirect 0.9.4）在仓库根目录：
<python> scripts/check_ieee123_imbalance_multi.py --dump-only
<python> scripts/gen_ieee123_subset.py
<python> scripts/gen_ieee123_imbalance.py
<python> scripts/gen_ieee123_imbalance_multi.py
<python> scripts/check_ieee123_subset.py        # ON/OFF 两侧四组，exit 0 PASS
<python> scripts/check_ieee123_imbalance_multi.py # ON/OFF 两侧四组，exit 0 PASS
<python> scripts/check_ieee123_imbalance.py     # 单负荷子集（默认充电），exit 0 PASS
```

注：`check_ieee123_*.py` 在 OpenDSS 侧关闭 cmatrix 时逐条执行
`edit line.<name> cmatrix=[0 | ...]`（只改 `linecode` 不会更新已经复制矩阵的 line 对象，
必须改每条 line 自身）；官方 DSS 文件本身未被修改。

## 没做 / 边界

- **M1b 全模型 132 母线**仍未做：本目录只覆盖官方节点子集（三线），不是全模型、不是四线制。
- 不改变 0.5% 缺口的 A/B 选择；0.5% 缺口归因（OpenDSS 敏感度估算）仍见
  `../2026-12-17-ieee123-cmatrix/README.md`。
- 相间充电只接入三线 `sweep`（及 `sweep4` 的 `Y3·V_pn` 项）；四线制/全模型其余元件缺口见
  `docs/ieee123-gap.md`，未改容差与既有 `KNOWN-DIFFERENCE`。
