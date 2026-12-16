# 发布与验证

## 安装

```sh
moon add Duckweed/moon-power-flow@0.6.3
```

安装到的是**已发布**的 `0.6.3` 包，与 git tag `v0.6.3` 指向同一提交（`0.6.3` 新增 IEEE 123
官方多负荷不平衡子集（9 条 phase-1 单相负荷，25 母线 / 24 支路）对照与
`dist/ieee123_imbalance_multi.mbt`，库求解器代码未改；`0.6.2` 的单负荷不平衡子集 `S66c`
保留为对照算例；`0.6.1` 相对 `0.6.0` 只含 IEEE 123 对照脚本的跨平台修复与文档校准）；
所以本文下面的实测数字（含四后端 `249/249`、M1 四线制内核与 IEEE 123 官方节点子集
平衡 + 单负荷不平衡 + 多负荷不平衡三组 E1）全部对应这一版。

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

示例输出统一负荷倍率序列、带时间标签的节点级快照、逐步 CSV 和风险摘要 CSV。2026-12-18 本机实测 Native、JavaScript、Wasm、Wasm-GC 四后端均为 249/249（`0.5.0` 发布时点为 244，其后 M1 第 1 段新增 5 条四线制测试；js 后端需先把 node 目录加入 PATH）；OpenDSS 对照本机已跑通（2026-12-18 全量重跑 17 个 `check_*.py` 全部 exit 0），环境与最大误差见 `docs/VERIFICATION.md` §3.1 / §3.1.3 / §3.1.4 / §3.1.5 / §3.1.6 / §3.6（第五组 RegControl 与 pandapower 第二层均判 `KNOWN-DIFFERENCE`、非通过性证据）；M1 第 1 段显式四线制内核、验收 ① 显式四线制参考算例与验收 ②③ IEEE 123 官方节点子集（平衡子集 + 单负荷不平衡 S66c、最大 VUF 0.326454% @66 + 多负荷不平衡 9 条 phase-1 负荷、最大 VUF 0.433761% @51，均未达 0.5% 目标；后者为规则内上限）对照已交付（M1a 完成，M1b 全模型未做，见 `docs/ieee123-gap.md`）；与 pandapower 的对照分两层，层口径与**三个同解算例的唯一口径表**只在 `docs/SCOPE.md` §4 出现一次，本节不复述数字；能力状态与边界同样以 `docs/SCOPE.md` 为准。上面全部数字对应源码树 HEAD 与 `0.6.3` 发布包。`scan_single_phase_outages` 形成逐支路、逐相的 N-1 开相风险清单：按场景分级（拒绝/未收敛/合格/越限/失电），统计受影响节点、失电相、整节点断电与失供有功，并给出严重度排序，可通过 `phase_contingencies_to_csv` / `phase_contingencies_to_json` 导出。

[使用说明](README.md) · [版本记录](CHANGELOG.md) · [代码与数据来源](PROVENANCE.md) · [数值验证与误差/性能报告](docs/VERIFICATION.md)
