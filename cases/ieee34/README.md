# IEEE 34 节点测试馈线（OpenDSS 官方模型 Mod 2，三线）

## 来源与许可

- 上游：`tshort/OpenDSS` 的 `Distrib/IEEETestCases/34Bus/`（EPRI OpenDSS 官方测试馈线的镜像仓库），
  `https://raw.githubusercontent.com/tshort/OpenDSS/master/Distrib/IEEETestCases/34Bus/<文件>`。
- 取文件日期：2026-12-19。
- 许可：OpenDSS 为 BSD-3-Clause（与 `cases/ieee13/`、`cases/ieee4/`、`cases/ieee123/` 同源同许可）。
- 选用 `ieee34Mod2.dss`（Mod 2）：官方文件头写明 Mod 2 在线路中点新增 `mid*` 辅助母线，
  把分布负荷挂到中点母线，比 Mod 1 更接近原 IEEE 34 的 distributed load 模型；Mod 2 的
  38 条 `New Load` 全部是显式 Bus 负荷，避免依赖 OpenDSS Line 的分布负荷属性。

| 文件 | 说明 |
|---|---|
| `ieee34Mod2.dss` | 对照主文件：56 母线 / 51 line / 8 变压器 / 6 RegControl / 38 负荷 / 2 电容 |
| `ieee34Mod1.dss` | 上游 Mod 1（68 条显式负荷，含 Model=4 两条）；本仓对照未使用 |
| `Run_IEEE34Mod2.dss`、`Run_IEEE34Mod1.dss` | 上游运行脚本 |
| `IEEELineCodes.DSS` | 线码 300/301（三相）、302/303/304（单相），单位 kft，含 R/X/CMatrix |
| `IEEE34_BusXY.csv` | 上游母线坐标表 |

## 模型要点（读文件得到，不是推测）

- 三个电压等级：`69 kV`（`sourcebus`，Vsource `basekv=69 pu=1.05 angle=30 mvasc3=200000`）→
  `24.9 kV`（`800`，SubXF Δ-Y 69/24.9 kV、25000 kVA、XHL=0.001%、%r=0.0005×2）；
  24.9 → `4.16 kV`（`888`，XFM1 Y-Y 24.9/4.16 kV、500 kVA、XHL=4.08%、%r=0.95×2）。
- 51 条 `Line`（`l1, l2a/l2b …`）含 5 种线码、三相/单相混合、长度用 `units=kft`（含
  `(1.73 2 /)` 行内算式，由 OpenDSS 计算）。
- 6 台单相调节器合并为 2 组三相反相调节器支路：`reg1a/b/c`（814→814r）与 `reg2a/b/c`
  （852→852r），各 14.376 kV、2000 kVA、XHL=0.01、%r=0.0001×2；6 个 `RegControl`
  （`creg1a/b/c` vreg=122 band=2 R=2.7 X=1.6 delay=15；`creg2a/b/c` vreg=124 band=2
  R=2.5 X=1.5 delay=30；ptratio=120、ctprim=100、winding=2）。
- 38 条负荷：Wye 18 / Delta 20；Model=1 20 条、Model=2 11 条、Model=5 7 条；
  三相 5 条、单相 33 条。所有单相负荷都挂在中点母线或末端母线。
- 2 组三相电容：`C844` 300 kvar @24.9 kV、`C848` 450 kvar @24.9 kV。
- `Set VoltageBases = [69, 24.9, 4.16, 0.48]` + `CalcVoltageBases`；本仓按各母线
  `Bus.kVBase()`（LN）折算 p.u.，共用 5000 kVA 容量基准。

## 本仓对照与结果（0.6.10）

- 载入器：`scripts/ieee34_loader.py`（opendssdirect 逐元件读取，不手抄常数，不改官方 DSS）。
- 生成器：`scripts/gen_ieee34.py` → `dist/ieee34.mbt`：
  `ieee34_counts()` / `ieee34_bus_names()` / `ieee34_line_names()` / `ieee34_line_sign()` /
  `case_ieee34()` / `ieee34_regcontrol_specs()` / `case_ieee34_regulated(max_control_steps)`。
- 对照脚本：`scripts/check_ieee34_opendss.py`（两侧同口径 OpenDSS `controlmode=static`；
  逐母线复电压、逐线路导体复电流（按所在电压等级电流基准）、三相 VUF 与 6 个 RegControl
  最终抽头；判据沿用 IEEE 123 的 max |dV| ≤ 5e-3 p.u.，未改容差）。
- 本机结果（2026-12-19，`opendssdirect 0.9.4`）：

| 量 | MoonBit | OpenDSS static |
|---|---:|---:|
| 收敛 / 潮流迭代 / 控制轮 | true / 16 / 9 | true / 35 / 9（ControlIterations） |
| 最终 6 抽头（1a/1b/1c/2a/2b/2c） | `13 / 5 / 5 / 12 / 12 / 12` | `13 / 5 / 5 / 12 / 12 / 12`（逐项一致） |
| 对照 max \|dV\| | **`1.730434e-05 p.u.@890.1`** | — |
| 对照 max \|dI\| | `2.950491e-03 p.u.@l5.1` | — |
| 对照 max \|dVUF\| | `1.564627e-04 pp@888` | — |
| 判据（max \|dV\| ≤ 5e-3 p.u.） | **PASS** | — |

- 说明：OpenDSS `controlmode=static` 按 `RegControl` 的 `Delay` 秒把动作分组排队，
  每轮只执行最近的一组（`DoNearestActions`，静态模式不推进时间）；Mod 2 中 reg1
  `Delay=15` 而 reg2 `Delay=30`，两组先后动作。`dist/regcontrol.mbt` 为此新增
  `run_regcontrol_opendss_static`（抽头步数按 `RegControl.Sample` 的
  `BoostNeeded=(Vreg−Vcomp)·PTRatio/BaseVoltage`、`AtLeastOneTap` 的 `trunc(0.7·|Pending|)`
  档实现，并按 `delay_sec` 最近组排队）；`case_ieee34_regulated` 使用该函数。
  对照证据：`docs/evidence/2026-12-19-ieee34/{baseline.json,moonbit_static_closed_loop.txt}`；
  验证记录：`docs/VERIFICATION.md` §3.1.13。
- 复现：

```sh
python scripts/gen_ieee34.py
python scripts/check_ieee34_opendss.py
moon run examples/ieee34_demo --target native
```
