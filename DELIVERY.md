# 发布与验证

## 安装

```sh
moon add Duckweed/moon-power-flow@0.3.0
```

## 从源码复现

在仓库根目录检查格式、编译并运行测试：

```sh
moon fmt --check
moon check --target native --deny-warn
moon test --target native
```

## 查看馈线调档轨迹

```sh
moon run examples/dist_demo --target native
```

示例在三相辐射状馈线上逐档求解电压，输出末端各相的供电状态和功率平衡残差。运行 `moon run examples/oltc_zip_demo --target native` 可比较不同 ZIP 负荷下的调压结果。

## 复现时间序列与风险报告

```sh
moon run examples/profile_demo --target native
```

示例输出统一负荷倍率序列、带时间标签的节点级快照、逐步 CSV 和风险摘要 CSV。2026-12-12 本机实测 Native、JavaScript、Wasm、Wasm-GC 四后端均为 230/230（js 后端需先把 node 目录加入 PATH）；OpenDSS 对照（IEEE 4 ×2 模长、IEEE 13 星形模长与相角、IEEE 13 三角变体模长与相角、IEEE 13 固定档位调压器星形 / 三角两组、IEEE 13 xfm1 跨基准星形 / 三角 / 逐绕组 %R 不等三个变体另加 634 物理读数核对，含两组并联电容，线路对地电容的增量对照，以及 OpenDSS RegControl 停位与本库分相闭环停位的第五组对照：本库 +8/+5/+7 vs OpenDSS +9/+6/+9，最大差 2 档 / 1.239e-2 p.u.）本机已跑通，环境与最大误差见 `docs/VERIFICATION.md` §3.1 / §3.1.3 / §3.6；pandapower 3.5.6 在隔离 venv 内可跑，对照脚本口径已对齐（残差 7.828e-2 → 1.236e-2 p.u.），仍超容差、已降级为有书面归因的已知差异（§3.2、§6.2），不用 OpenDSS 结论代偿。`scan_single_phase_outages` 形成逐支路、逐相的 N-1 开相风险清单：按场景分级（拒绝/未收敛/合格/越限/失电），统计受影响节点、失电相、整节点断电与失供有功，并给出严重度排序，可通过 `phase_contingencies_to_csv` / `phase_contingencies_to_json` 导出。

[使用说明](README.md) · [版本记录](CHANGELOG.md) · [代码与数据来源](PROVENANCE.md) · [数值验证与误差/性能报告](docs/VERIFICATION.md)
