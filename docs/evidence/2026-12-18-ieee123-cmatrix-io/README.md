# 相间充电导纳 Y3 的 JSON 往返 + 单负荷不平衡子集 cmatrix ON/OFF（0.6.6，2026-12-18）

**一句话**：0.6.6 补上上一轮留下的两个尾巴：(a) 把线路相间充电导纳矩阵 `Y3`
（`with_line_charging_matrix` 并入母线的那一项）纳入 `dist/network_io.mbt` 的 JSON
序列化/反序列化往返——非零才写 `shunt_matrix`、旧 JSON 缺键可读且默认零矩阵、导出
→ 读回逐项相等；(b) 把第三个官方节点子集（单负荷不平衡 `S66c`）也改成 OpenDSS 与
本库各自 cmatrix ON/OFF 各跑一次、同模式配对逐项比对，容差 `1e-3` **未改**，与另两个
子集口径对齐。

**口径边界（必须和数字一起读）**

- 仍是**官方三线模型 + 官方节点子集**（M1a 对照），**不是全模型（M1b）**、**不是四线制**；
  不把 M1b 写成「部分支持」或「已完成」，也不替 0.5% 缺口选 A/B 方案。
- 官方 DSS 文件未改（编译时的 `IEEELinecodes.DSS` 大小写别名仍只暂存在临时目录）；
  不拿 33 节点或星形等效代替 IEEE 123；既有 `KNOWN-DIFFERENCE` 与容差均未改。
- 本轮不扩范围：CSV 输入格式未新增相间矩阵列（只做任务指定的 JSON 往返）；
  M1b 全模型仍未做。

## (a) `network_io` JSON 往返（`dist/network_io.mbt`）

- 导出：`dist_net_to_json` 在每个母线对象上，**仅当** `y_shunt_matrix` 非零时写可选键
  `shunt_matrix`；其形状为对象 `{aa, bb, cc, ab, ac, bc}`，每个元素是并联导纳相量
  `{g, b}`（与既有逐相 `shunt` 的 `{g, b}` 同口径，区别于负荷的 `{p, q}`）。矩阵为零
  （旧算例、无充电变体）时**不写该键**，旧档输出形状不变。
- 读入：`dist_net_from_json` 缺 `shunt_matrix` 键按 `y3_zero()` 读入（旧 JSON 继续可读、
  行为不变）；出现时按 `parse_y3_admittance` 严格校验，接受缺失元素为零（与 `parse_z3`
  口径一致），拒绝未知矩阵键、未知元素键、缺 `g`/`b` 或非有限数，全部走 `Result::Err`。
  读入保留原有 `shunt`、`load_delta` 字段（先 `make_with_shunt_delta` 再
  `with_shunt_matrix(shunt, matrix)`）。
- 回归单测（`dist/network_io_test.mbt`，新增 2 条，四后端 255 → **257**）：
  1. `json round trip preserves 3x3 shunt admittance matrix with mutual terms`：
     构造含互导纳非零（`ab = -0.0005j` 等）的 3×3 矩阵母线，导出 → 读回六个矩阵元
     逐项相等（`1e-15`），逐相 `shunt` 与负荷保持不变、根节点缺省零矩阵；两次求解
     电压模长差 ≤ `1e-9 p.u.`，再次导出语义一致（`json_doc_close`，`1e-12`）；生成
     算例 `case_ieee123_subset()` 的 `l115` 矩阵（含负虚部互容）同样逐项往返保真；
     无充电变体 `case_ieee123_subset_no_charging()` 导出文本**不含** `shunt_matrix` 键。
  2. `legacy json without shunt_matrix reads zero matrix and bad matrix is rejected`：
     旧 JSON（只有 `id` / `load`）读入后矩阵为零且求解收敛；四种非法矩阵（未知键、
     错误元素键、非 `{g,b}` 子键、非有限数）均被拒绝。
- 对应 JSON 键示例：

```json
"shunt_matrix": {
  "aa": {"g": 0.0, "b": 7.44189e-7},
  "bb": {"g": 0.0, "b": 7.840955e-7},
  "cc": {"g": 0.0, "b": 7.075595e-7},
  "ab": {"g": 0.0, "b": -2.40162e-7},
  "ac": {"g": 0.0, "b": -9.1534e-8},
  "bc": {"g": 0.0, "b": -1.52666e-7}
}
```

（数值以 `dist/ieee123_subset.mbt` 的 `l115` 每端半矩阵为准（整条线路 `y_l115` 的一半）；`dist/charging_matrix_test.mbt`
已有闭式锁定。）

## (b) 单负荷不平衡子集 `S66c` cmatrix ON/OFF 双跑（`imbalance.json`）

子集：18 官方母线 / 17 官方支路，单相 spot load `S66c`（75 kW + j35 kvar，Wye，
Model=1，phase 3，母线 66），其余元素两侧禁用。环境：`opendssdirect 0.9.4` /
Python `3.13.16` / `Windows-11-10.0.22631-SP0`；容差 `1e-3`（未改）。
“接入前（legacy）”= OpenDSS cmatrix ON vs 0.6.5 之前本库（无充电），此处按 0.6.6 脚本
以 MoonBit `case_ieee123_imbalance_no_charging()` 复现。

| 配对 | max \|dV\| (p.u.) | max \|dI\| (p.u.) | max \|dI0\| (p.u.) | max \|dVUF\| (pp) |
|---|---:|---:|---:|---:|
| **接入后 · cmatrix ON**（OpenDSS ON vs MoonBit ON） | **1.455e-06** @150.3 | **1.013e-05** @l64.3 | 6.113e-07 @l115 | 4.853e-05 @150 |
| **接入后 · cmatrix OFF**（OpenDSS OFF vs MoonBit OFF） | 1.456e-06 @150.3 | 1.826e-06 @l63.3 | 6.088e-07 @l64 | 4.853e-05 @150 |
| 接入前 · legacy（OpenDSS ON vs MoonBit 无充电） | 1.174e-05 @66.1 | 8.161e-05 @l115.2 | 6.918e-07 @l65 | 4.853e-05 @150 |

- 开启/关闭 cmatrix 的实际作用量（ON−OFF）：
  - OpenDSS：max `|dV|` `1.194e-05 p.u.`、max `|dI|` `8.161e-05 p.u.`、max `|dVUF|` `5.845e-05 pp`；
  - MoonBit：max `|dV|` `1.193e-05 p.u.`、max `|dI|` `8.161e-05 p.u.`、max `|dVUF|` `5.845e-05 pp`
    （两侧逐项吻合到 `1e-10` 量级）。
- 接入前后变化：max `|dV|` `1.174e-05 → 1.455e-06`（**下降约 8.1 倍**，现在落在母线
  `150.3` 即源阻抗既有残差），max `|dI|` `8.161e-05 → 1.013e-05`（**下降约 8.1 倍**），
  max `|dI0|` `6.918e-07 → 6.113e-07`，max `|dVUF|` `4.853e-05 pp`（不变）。
- 最大 VUF：ON 时 OpenDSS `0.326454 %` / MoonBit `0.326429 %` @66（差 `2.573e-05 pp`），
  OFF 时 OpenDSS `0.326513 %` / MoonBit `0.326487 %` @66；MoonBit 迭代次数 ON/OFF 均 7。
  最大 VUF 仍 `<0.5%`，本任务不改变「规则内上限」的结论，也不改变 M1b 未做的口径。

## 文件与复现

| 文件 | 内容 |
|---|---|
| `imbalance.json` | 单负荷子集 ON/OFF/legacy 三组比较、ON−OFF 作用量与最大 VUF（由 `check_ieee123_imbalance.py` 写） |
| `README.md` | 本文件 |

```sh
# 用带 opendssdirect 的 Python（3.13.16 / opendssdirect 0.9.4）在仓库根目录：
<python> scripts/check_ieee123_imbalance.py   # ON/OFF 两侧四组，exit 0 PASS
moon test --target native                     # 257/257，含 2 条 JSON 往返新测试
```

注：`check_ieee123_imbalance.py` 仍将 ON 模式 dump 写到
`docs/evidence/2026-12-16-ieee123-imbalance/{opendss,moonbit}.json`（生成器输入），
新的三组对照写本目录 `imbalance.json`。OpenDSS 侧关闭 cmatrix 时逐条执行
`edit line.<name> cmatrix=[0 | ...]`（只改 linecode 不会更新已复制矩阵的 line 对象）。

## 没做 / 边界

- **M1b 全模型 132 母线**仍未做：本目录只覆盖官方节点子集（三线），不是全模型、不是四线制。
- 不改变 0.5% 缺口的 A/B 选择；归因仍见 `../2026-12-17-ieee123-cmatrix/README.md`
  与 `docs/ieee123-gap.md`。
- 未改容差与既有 `KNOWN-DIFFERENCE`，未改官方 DSS 文件，未新增 CSV 相间矩阵列。
