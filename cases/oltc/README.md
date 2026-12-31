# OLTC OpenDSS 外部对照算例（M5）

本目录是 M5「OLTC 控制器的外部对照」使用的 **原创合成两母线算例**（不是 IEEE
标准馈线数据），与 MoonBit `examples/oltc_opendss_demo` 使用同一张网与同一组
控制参数，用来把 `dist/oltc.mbt` 的整数档位控制器（死区、限位、每档步进、
最大调档次数）与 OpenDSS `RegControl` 做同口径比较。

## 两侧共同算例

- 根母线 `sourcebus`（OpenDSS）/ 节点 1（MoonBit）为平衡源；
- 支路 `sourcebus → bus2`（OpenDSS：三相 wye-wye 变压器 `tx`；MoonBit：
  `TxSpec::new(1.0, diag(0.03 + j0.05))`）；
- p.u. 基准：100 kVA（三相）、230 V LN（OpenDSS 3 相 `basekv=0.39837168` kV LL）；
- 变压器漏阻抗 `0.03 + j0.05 p.u.` → OpenDSS `XHL=5.0`（5%）、`%Rs=[1.5, 1.5]`
  （逐绕组 1.5%，串联总 3%）；
- 负荷 `0.28 + j0.09 p.u.` = `28 kW + j9 kvar`（OpenDSS `phases=3 conn=wye model=1`；
  MoonBit 三相平衡恒功率负荷）；
- OLTC：整数档位 `−6…+6`，每档 2%（变比 `k = 1 + 0.02·tap`，范围 `0.88…1.12`）；
  OpenDSS 侧 `NumTaps=12 MinTap=0.88 MaxTap=1.12`，初始 `taps=[1.0, 1.0]`；
- OpenDSS `RegControl.oltc`：`winding=2`、`PTRatio=1`、`R=0`、`X=0`（无 LDC）、
  `MaxTapChange=1`（每次控制动作只走一档，对应 MoonBit 每次 `raise_tap` /
  `lower_tap` 一步），`controlmode=static`；`VReg = target × 230 V`，
  `Band = 2 × band_pu × 230 V`（OpenDSS 用 `|V − Vreg| > Band/2`，故总宽为 2 倍）；
- MoonBit 侧 `Oltc::new(2, 0, -6, 6, 0.02, target, band)`，闭环 `run_oltc`。
- `max_moves` 是 MoonBit 侧的调档次数护栏；OpenDSS `RegControl` 没有等价的
  「累计调档次数上限」属性（它靠死区 / 档位限位 / `maxcontroliter` 停止），
  对照场景把 `max_moves` 设为足够大（12），`raise_one_move` 场景设为恰好等于
  所需步数 1；额度耗尽的行为由 `dist/oltc_test.mbt` 白盒测试锁定。

## 场景文件

| OpenDSS 文件 | 源 pu | 目标 p.u. | 死区 | MoonBit max_moves | 预期行为 |
|---|---:|---:|---:|---:|---|
| `oltc_raise.dss` | 1.00 | 1.03 | ±0.01 | 12 | 欠压升档到 +2 档入带 |
| `oltc_raise_one_move.dss` | 1.00 | 1.01 | ±0.01 | 1 | 恰好一次升档到 +1 档入带 |
| `oltc_lower.dss` | 1.05 | 0.99 | ±0.01 | 12 | 过压降档到 −2 档入带 |
| `oltc_limit_high.dss` | 1.00 | 1.15 | ±0.01 | 12 | 目标不可达，顶到上限 +6 档 |
| `oltc_limit_low.dss` | 1.05 | 0.80 | ±0.01 | 12 | 目标不可达，压到下限 −6 档 |

对应 `VReg` / `Band`（OpenDSS 二次伏特，PTRatio=1）：
`236.9 / 4.6`、`232.3 / 4.6`、`227.7 / 4.6`、`264.5 / 4.6`、`184.0 / 4.6`。

## 对照脚本

`scripts/check_oltc_opendss.py`（opendssdirect 0.9.4 实测，无桩）先运行
`moon run examples/oltc_opendss_demo --target native`，再逐个编译本目录 DSS 并
读 `RegControls.TapNumber()` 与 `bus2` 的 `Bus.puVmagAngle()`，按 M5 原判据
（档位差 0、受控母线电压差 ≤0.02 p.u.）严格判定；实测结果与证据见
`docs/VERIFICATION.md` §3.11 与 `docs/evidence/2026-12-31-m5-oltc/`。
