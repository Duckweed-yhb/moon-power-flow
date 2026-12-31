# M6 IEEE 13 官方 ZIP 剖面外部对照证据（0.6.14，2026-12-31）

## 目的与口径

关闭 `docs/SCOPE.md` §5 **M6「ZIP 静态负荷的外部对照」**：按官方台账
`cases/ieee13/IEEE13-official.dss` 与 opendssdirect 0.9.4 回读参数，新增独立的
IEEE 13「官方 ZIP」变体剖面，两侧同为 ZIP（同指数、同比例、同输入）时比较逐相
电压。判据严格按 SCOPE M6：**逐相电压 `≤ 3.0e-4 p.u.`**，未放宽容差、未改判据。

本机实测：**PASS**，32 个带电相最大模长误差 `3.476e-05 p.u.@611.3`
（MoonBit `0.904095161` / OpenDSS `0.904129920`），相角差 `7.522e-04°`（仅报告）。
环境：Windows 本机，Python 3.13.5，`opendssdirect` 0.9.4；日期 2026-12-31。

既有星形基线剖面、三角变体剖面、旧算例输入、旧脚本与旧判定均不改（它们仍按
恒功率 model=1 展平）；本证据只覆盖新增的独立官方 ZIP 剖面。复跑旧脚本时旧证据
`baseline.json` 的 Python 版本字段被脚本改写，已用 `git restore` 还原，旧证据未改。

## 参数来源（逐字取自 `cases/ieee13/IEEE13-official.dss`）

官方台账中标为 model=2 / model=5 的负荷共 4 条（既有简化剖面把四条都展平为
model=1）。两侧同口径接入：

| 负荷 | 相别 / 接法 | 官方 model | 额定 kV | kW / kvar | MoonBit `LoadZip`（a0,a1,a2） | v0（p.u.） |
|---|---|---|---:|---:|---|---:|
| 646 | delta b-c（646.2.3） | 2 恒阻抗 | 4.16 | 230 / 132 | (0, 0, 1) | √3 = 1.7320508075688772 |
| 692 | delta c-a（692.3.1） | 5 恒电流 | 4.16 | 170 / 151 | (0, 1, 0) | √3 = 1.7320508075688772 |
| 611（DSS 名为 611c） | wye c 相（611.3） | 5 恒电流 | 2.4 | 170 / 80 | (0, 1, 0) | 2.4/(4.16/√3) = 0.9992600812897368 |
| 652（DSS 名为 652a） | wye a 相（652.1） | 2 恒阻抗 | 2.4 | 128 / 86 | (0, 0, 1) | 2.4/(4.16/√3) = 0.9992600812897368 |

- 三角支路电压基准是线电压 4.16 kV，而本库 p.u. 相电压基准为 4.16/√3 kV，
  故额定线电压模长 `4.16/(4.16/√3) = √3`，`v0 = √3`；
- 星形单相负荷额定相电压 2.4 kV 对 4.16/√3 kV 基准，`v0 = 2.4/(4.16/√3)`；
- 其余负荷（含 671 三相 delta 1155/660 model=1）保持 model=1 恒功率；
- 缩放公式 `S(V) = S0·(a0 + a1·|V|/v0 + a2·(|V|/v0)²)`；三角支路按线电压逐支路
  缩放后求电流再差流为线注入（`dist/delta.mbt::delta_line_current_model`），
  星形负荷按相电压逐相缩放（`dist/zip.mbt::load_current`）。

## 文件

| 文件 | 内容 |
|---|---|
| `check_ieee13_zip_opendss.txt` | `scripts/check_ieee13_zip_opendss.py` 完整 stdout（含 OpenDSS 负荷回读、ZIP vs 展平效果、PASS 汇总行） |
| `whitebox_test_output.txt` | `moon test --target native --filter "*ieee13 zip*"` 输出（4 条新增白盒测试 4/4） |
| `regression_rerun.txt` | 旧 `check_ieee13_*.py`（星形 / 相角 / 三角 / 固定档位 / xfm1 / 电容）与 `check_ieee123_full.py`、`check_ieee34_opendss.py` 复跑原始输出 |

## OpenDSS 回读（脚本先核对再比较）

```text
OpenDSS load readback: 646=model2(4.16kV,230.0kW,132.0kvar), 692=model5(4.16kV,170.0kW,151.0kvar), 611c=model5(2.4kV,170.0kW,80.0kvar), 652a=model2(2.4kV,128.0kW,86.0kvar)
```

脚本断言四条负荷的 model / kV / kW / kvar 与上表逐项一致，否则抛错退出 1。

## 实测结果

```text
ZIP vs flattened constant-power delta profile: OpenDSS max |dV|=4.318e-03 pu @611.3, MoonBit max |dV|=4.314e-03 pu @611.3 (must exceed 1.0e-05 pu)
IEEE 13 official ZIP profile: PASS (32 phases, max |dV|=3.476e-05 pu @611.3 [MoonBit |V|=0.904095161, OpenDSS |V|=0.904129920], max |dang|=7.522e-04 deg; tol 0.0003 pu / 0.02 deg info)
```

- 判据：逐相电压模长 `≤ 3.0e-4 p.u.`（SCOPE §5 M6），32 相全部通过；
- 最大误差位置 `611.3`（c 相单相 wye 负荷，model=5），误差 `3.476e-05 p.u.`；
- 非空过：ZIP 相对恒功率展平三角剖面的效果两侧都约 `4.3e-3 p.u.@611.3`
  （约为残差的 124 倍）；脚本另设 `≥ 1.0e-5 p.u.` 下限，若 ZIP 剖面与展平
  剖面无法区分则拒绝报告 PASS；
- 相角差 `7.522e-04°` 仅作信息输出，不影响幅度判据。

## 新增白盒测试（4 条，`dist/cases_ieee13_zip_test.mbt`；四后端 277 → 281）

1. `ieee13 zip: official model 2/5 coefficients and voltage bases` — 646/652
   为 `(0,0,1)`、692/611 为 `(0,1,0)`，v0 分别为 √3 与 0.999260，其余负荷恒功率；
2. `ieee13 zip: model 2 scales quadratically and model 5 linearly` — 0.9 倍额定
   电压下 model=2 缩放 0.81、model=5 缩放 0.9；
3. `ieee13 zip: ZIP profile converges and satisfies power balance` — 收敛、
   `root_injection_active = 实际取用 + 损耗`（<1e-9）、实际取用小于铭牌恒功率总和、
   与展平剖面电压差在 `1e-5 ~ 1e-2 p.u.`；
4. `ieee13 zip: existing delta profile stays constant power` — 既有三角剖面
   全节点恒功率；新剖面仅 8/9/12/13 节点启用 ZIP，节点 s / s_delta / shunt 与
   旧剖面逐项相同。

四后端 `moon test` 各 **281/281**（native / js / wasm / wasm-gc）。

## 回归复跑（数字与 0.6.13 完全一致，全部 exit 0）

- `scripts/check_ieee13_opendss.py`：32 相模长 `4.028e-05 p.u.`
- `scripts/check_ieee13_angles_opendss.py`：32 相相角 `7.921e-04°`
- `scripts/check_ieee13_delta_opendss.py`：32 相 `3.027e-05 p.u.` / `6.277e-04°`
- `scripts/check_ieee13_reg_opendss.py`：星形 `4.050e-05 p.u.` / `7.930e-04°`；
  三角 `3.046e-05 p.u.` / `6.320e-04°`
- `scripts/check_ieee13_xfm1_opendss.py`：三变体 `4.734e-05` / `3.395e-05` /
  `4.745e-05 p.u.`，634 读数 `6.719e-06` / `4.714e-06` / `6.802e-06 kV`
- `scripts/check_ieee13_charging_opendss.py`：增量差 `3.695e-09 p.u.`
- `scripts/check_ieee123_full.py`：两种口径 PASS，`max |dV| 5.486210e-06 p.u.@83.1`
  / `2.464782e-03 p.u.@114.1`
- `scripts/check_ieee34_opendss.py`：PASS，`max |dV| 1.730434e-05 p.u.@890.1`

## 复现命令

```sh
python scripts/check_ieee13_zip_opendss.py
moon test --target native --filter "*ieee13 zip*"
moon run examples/ieee13_zip_demo --target native
```

## 边界（如实）

- 本剖面仍是简化 IEEE 13 三线剖面：调压器控制器（LDC）、633→634 跨基准变压器
  与线路对地电容两侧仍旁路；不覆盖完整官方馈线；
- 星形基线剖面仍把 671/646/692 记为等总功率星形等效作为对照基准；三角变体剖面
  仍按恒功率 model=1 展平；两条旧剖面均未改；
- 官方台账中的 611 model=5 与 652 model=2 同属 model2/model5 电压敏感负荷，
  一并接入；若只比较 646/692，判据同样满足，但这里按官方台账完整建模四条；
- 未改求解器核心、容差、既有算例输入、既有脚本判定或任何旧数字；未删旧证据。
