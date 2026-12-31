# M3 RegControl CT rating 直读证据（0.6.16，2026-12-31）

## 目的与结论

目标：按 `docs/SCOPE.md` §5 M3 验收判据「若某版 opendssdirect 暴露该字段，用直读值
重做 §3.6 对照，并与反推区间比对」直接读取 OpenDSS RegControl 的 CT rating 并完成对照。

**结论：M3 达标关闭，移入 `docs/SCOPE.md` §3 第 17 项。**

关键更正：旧记录「opendssdirect 0.9.4 不暴露 `CTRating`」只对「字面属性名 `CTRating`」
成立。OpenDSS 源码 `Controls_RegControl.pas` 中内部字段 `TRegControlObj.CTRating` 由
DSS 属性 `CTPrim` 映射（L355
`PropertyOffset[ord(TProp.ctprim)] := ptruint(@obj.CTRating)`；L1041
`Sample: ILDC := (CBuffer[...]) / CTRating`；L1047–1048
`VLDC := Cmplx(R, X) * ILDC; Vcontrol := Vcontrol + VLDC`），opendssdirect 0.9.4 的
`RegControls.CTPrimary()` 与文本查询 `? regcontrol.<name>.ctprim` 读的就是这个字段
（源码摘录见 `opendss_source_excerpt.txt`）。因此内部系数可直接读，不必只靠停位反推；
旧反推脚本 `scripts/derive_regcontrol_ct_scale.py` 保留作独立交叉校验（仅更正说明文字，
数值方法与输出表不变）。

环境：Windows 本机，Python 3.13.5，`opendssdirect.py 0.9.4`（DSS C-API 0.14.5 /
OpenDSS SVN 3723，DSS-Python 0.15.7）；日期 2026-12-31。

## 实测（原始输出见 `check_regcontrol_ct_rating_opendss.txt`）

`scripts/check_regcontrol_ct_rating_opendss.py`，exit 0：

- **直读值**：IEEE 13 `reg1/reg2/reg3` = 700 A ×3；IEEE 34 `creg1a/1b/1c/2a/2b/2c`
  = 100 A ×6。`CTPrimary()` 与 `? regcontrol.<name>.ctprim` 逐台一致；
  与台账 `CTPrim=700`、`dist/ldc.mbt` 的 `ieee13_regulator` 及 `dist/ieee34.mbt`
  的 6 个 `LdcCompensator::new(120,100,...)` 常数一致。
- **精确控制电压重建**：`Vcontrol = V_wdg/PTRatio + (R+jX)·(I_wdg/CTRating)`（complex；
  winding voltage 取 controlled bus 的 `Bus.VMagAngle()` volts，winding current 取
  `CktElement.Currents()` 的 controlled terminal）。`controlmode=static` 停位处
  `|Vcontrol|` 落入 `[VReg−Band/2, VReg+Band/2]` **9/9**（IEEE 13 3/3，IEEE 34 6/6）；
  容差仅 1e-6 V 浮点舍入，未放宽 band。反事实把电流换成 CT 二次电流
  `I/(CTPrim/5)` 入带 0/9，换成原始安培 `I/1` 入带 0/9。
- **与 §3.6.1 反推区间比对**：IEEE 13 直读精确模长差 `5.476 / 3.551 / 5.542 V`
  落入反推 drop 区间 `[3.82,5.82] / [1.58,3.58] / [3.82,5.82]`（3/3）；
  `k = drop / (|I_terminal1| / 700) = 6.450 / 5.717 / 6.206`（与反推脚本同一电流
  口径）落入 `[4.50,6.85] / [2.54,5.76] / [4.28,6.52]`（3/3）。
- **§3.6 对照重做**（直读值作为 CT 来源）：OpenDSS 停 `+9/+6/+9`
  （rg60 p.u. `1.056033 / 1.037386 / 1.056050`）vs 本库 `+8/+5/+7`
  （`1.049909 / 1.031190 / 1.043662`，9 次求解），max |dtap| 2 档、max |dV|
  `1.239e-2 p.u.`；与既有记录完全一致，回归上界（2 档 / 0.02 p.u.）未变，结论仍
  `KNOWN-DIFFERENCE`（非通过；同馈线替代判据仍属 SCOPE §5 M8）。
- **白盒 1 条**（`dist/ldc_test.mbt`，四后端 281 → 282）钉住 IEEE 13 700 A /
  IEEE 34 100 A 直读值与剖面常数、CT 变比 140 / 20 及标尺电流口径。

| 控制器 | 直读 CTPrimary A | `? ctprim` | 停位 | \|Vpt\| V | \|Vctl\| V | 死区 V | 精确 drop V | 反推 k 区间 | 精确 k |
|---|---:|---:|---:|---:|---:|---|---:|---|---:|
| IEEE13 reg1 | 700 | 700 | +9 | 126.818 | 121.342 | [121,123] | 5.476 | [4.50,6.85] | 6.450 |
| IEEE13 reg2 | 700 | 700 | +6 | 124.578 | 121.028 | [121,123] | 3.551 | [2.54,5.76] | 5.717 |
| IEEE13 reg3 | 700 | 700 | +9 | 126.820 | 121.278 | [121,123] | 5.542 | [4.28,6.52] | 6.206 |
| IEEE34 creg1a | 100 | 100 | +13 | 122.600 | 121.163 | [121,123] | 1.437 | — | — |
| IEEE34 creg1b | 100 | 100 | +5 | 122.818 | 121.672 | [121,123] | 1.147 | — | — |
| IEEE34 creg1c | 100 | 100 | +5 | 122.243 | 121.196 | [121,123] | 1.047 | — | — |
| IEEE34 creg2a | 100 | 100 | +12 | 124.162 | 123.311 | [123,125] | 0.851 | — | — |
| IEEE34 creg2b | 100 | 100 | +12 | 124.559 | 123.684 | [123,125] | 0.875 | — | — |
| IEEE34 creg2c | 100 | 100 | +12 | 124.152 | 123.296 | [123,125] | 0.856 | — | — |

## 文件

| 文件 | 内容 |
|---|---|
| `check_regcontrol_ct_rating_opendss.txt` | `scripts/check_regcontrol_ct_rating_opendss.py` 完整原始输出：环境、属性列表、源码字段说明、IEEE 13 直读与精确重建、§3.6.1 反推区间比对、§3.6 对照重做、IEEE 34 直读与精确重建、M3 PASS 行 |
| `derive_regcontrol_ct_scale.txt` | 更新说明文字后的 `scripts/derive_regcontrol_ct_scale.py` 原始输出（数值表与旧记录一致） |
| `opendss_source_excerpt.txt` | OpenDSS `Controls_RegControl.pas` 摘录：字段 `CTRating`（L183）、`CTPrim` 映射（L355）、默认值（L503）、`Sample` 的 `ILDC` / `VLDC`（L1041–1048） |
| `regression_rerun.txt` | 0.6.16 门禁复跑记录：`moon fmt --check`、`moon check --target all --deny-warn`、四后端测试（各 282/282）、`check-release.ps1`、新脚本、旧 `check_ieee123_full.py` / `check_ieee34_opendss.py` / `check_ieee13_zip_opendss.py` 与 `derive_regcontrol_ct_scale.py` |

旧证据目录（`2026-12-31-m2-timing-probe/`、`2026-12-19-ieee34/` 等）原样保留；
若复跑旧脚本改写了旧 `baseline.json` 的 Python 版本字段，已用精确路径 `git restore` 还原。

## 复现

```sh
python scripts/check_regcontrol_ct_rating_opendss.py
python scripts/derive_regcontrol_ct_scale.py
```

新脚本 exit 0 表示直读、精确重建（9/9 入带、反事实 0/9）、反推区间比对（3/3）与
§3.6 对照重做（回归上界内，结论仍 KNOWN-DIFFERENCE）全部通过。CI examples job 已加入
该步骤。

## 边界

- 直读值只对应本机 `opendssdirect.py 0.9.4` 所带 DSS C-API 0.14.5（OpenDSS SVN 3723）
  的 `controlmode=static` 停位；若其他构建的 `CTPrim/CTRating` 不同，以可读值为准并
  重做 §3.6 对照。
- 只关闭 M3（CT rating 直读与 §3.6 重做）；不关闭 M2（真秒级时序），也不关闭 M8
  （§3.6 仍为 `KNOWN-DIFFERENCE`、不作通过性证据，同馈线变体判据仍属 SCOPE §5 M8）。
- 未改求解器核心、容差、旧算例输入、旧 check 脚本判定数字或旧证据。
