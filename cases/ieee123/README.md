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

## 状态（重要）

**这一目录只完成了「官方模型搬进仓库」这一步；②③ 的对照脚本 `scripts/check_ieee123_opendss.py`
还没写，②零序电流 / ③VUF 的 E1 数字还没有。M1 仍是「后续里程碑」，0.6.0 未发。**

口径铁律（写给下一位，避免混说）：

- 官方 IEEE 123 是**三线**模型：②③ 要用它，写「**同一份三线模型两侧对照**」；
- ① 的逐条中性线电流是另一个算例（本仓自建的**显式四线制**算例，见
  `docs/evidence/2026-12-16-four-wire-reference/`），不能写成「与官方 IEEE 123 一致」；
- 也不得用 33 节点或星形等效替代（SCOPE §5 M1 验收 ④）。
