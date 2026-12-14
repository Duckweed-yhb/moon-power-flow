# 发布与验证

## 安装

```sh
moon add Duckweed/moon-power-flow@0.4.0
```

安装到的是**已发布**的 `0.4.0` 包，与发布提交 `f9e31a7` 一致；tag 之后有四次提交（三次文档校订、一次功能：CIGRE MV 残差根因修复与 Kerber 算例接入），
所以本文下面的实测数字默认对应源码树 HEAD——测试数是 `244`，`0.4.0` 包里是 `240`；CIGRE MV 与 Kerber 两项对照只在源码树上，包内没有。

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

示例输出统一负荷倍率序列、带时间标签的节点级快照、逐步 CSV 和风险摘要 CSV。2026-12-14 本机实测 Native、JavaScript、Wasm、Wasm-GC 四后端均为 244/244（`0.4.0` 发布时点为 240，其后 +1 CIGRE MV 自洽、+1 CIGRE MV 对照（原 `#skip`）、+2 Kerber；js 后端需先把 node 目录加入 PATH）；OpenDSS 对照本机已跑通，环境与最大误差见 `docs/VERIFICATION.md` §3.1 / §3.1.3 / §3.6（第五组 RegControl 对照判 `KNOWN-DIFFERENCE`、非通过性证据）；与 pandapower 的对照分两层，层口径与**三个同解算例的唯一口径表**只在 `docs/SCOPE.md` §4 出现一次，本节不复述数字；能力状态与边界同样以 `docs/SCOPE.md` 为准。上面全部数字对应源码树 HEAD 与 `0.4.0` 发布包（tag 之后只有文档提交，无代码变更）。`scan_single_phase_outages` 形成逐支路、逐相的 N-1 开相风险清单：按场景分级（拒绝/未收敛/合格/越限/失电），统计受影响节点、失电相、整节点断电与失供有功，并给出严重度排序，可通过 `phase_contingencies_to_csv` / `phase_contingencies_to_json` 导出。

[使用说明](README.md) · [版本记录](CHANGELOG.md) · [代码与数据来源](PROVENANCE.md) · [数值验证与误差/性能报告](docs/VERIFICATION.md)
