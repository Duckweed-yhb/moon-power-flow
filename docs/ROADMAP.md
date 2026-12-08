# ROADMAP

本文件记录模型能力、验证口径与发布事项的现状与待办。状态只取：**已完成 /
进行中 / 未开始 / 阻塞**；阻塞条目在「备注」列写明原因与前置条件。
实测数字与口径以 `docs/VERIFICATION.md` 为准；本表不把计划写成现状。

| 条目 | 现状 | 验收标准 | 证据来源 | 状态 | 备注 |
|---|---|---|---|---|---|
| 三角（delta）负荷方程与剖面对照 | 模型层已接入 `s_delta` 三分量 S_ab/S_bc/S_ca；`dist/delta.mbt` 按线电压求支路电流再差流为线注入；IEEE 13 三角变体剖面 `case_ieee13_delta_profile()` 已接入 671 三相、646 b-c、692 c-a，并与 OpenDSS 三角变体 DSS 同口径对照通过 | 两侧同输入、同恒功率口径；32 个带电相模长误差 ≤ 3.0e-4 p.u.、相角误差 ≤ 0.02°；本机实测最大模长 3.027e-5 p.u.、最大相角 6.277e-4° | `dist/model.mbt`、`dist/delta.mbt`、`dist/sweep.mbt`、`dist/cases.mbt`；`dist/delta_test.mbt`；`cases/ieee13/IEEE13-series-delta.dss`；`scripts/check_ieee13_delta_opendss.py`；`docs/VERIFICATION.md` §3.1.1、§6.1 | 已完成 | 剩余子缺口：星形基线剖面保留等总功率星形等效作为对照基准；646 model2、692 model5 的电压敏感负荷特性未建模（两侧统一恒功率 model=1 展平）；`s_delta` 的 JSON/CSV 序列化往返未导出 |
| 调压器 + 控制器（分相档位 + LDC） | 现有 `dist/oltc.mbt` 为一台三相共用一个整数档位，直接读母线电压模长判带；无 PT/CT 变比，无线路压降补偿。三台单相调压器 reg1/2/3 在 IEEE 13 剖面旁路 | 三台单相调节器各自独立停位；按 I·(R+jX) 折算 LDC 补偿量测；PT/CT 变比可读，目标电压用 V 而非 p.u.；接入后与 OpenDSS 控制器工况同口径对照 | `docs/VERIFICATION.md` §6.1 调压器行；`cases/ieee13/IEEE13-official.dss`（官方台账参数） | 未开始 | 阻塞层级：控制律层。前置条件：先补量测变比与 LDC 折算，再做分相独立档位；当前无对照 harness 覆盖自动调压 |
| xfm1 跨基准变压器变比 | `TxSpec.ratio` 在单一 p.u. 基准内做非额定变比偏移；网络只声明一组基准（S=100 kVA、相电压 230 V），无分绕组额定 kV 与第二电压基准，漏阻抗按单一基准归算。633→634 的 4.16/0.48 kV 变比在剖面旁路 | 支持分绕组电压基准声明；跨基准漏阻抗按各自基准正确归算；低压侧电压基准与额定变比可表达；接入后与 OpenDSS 同口径对照 | `docs/VERIFICATION.md` §6.1 变压器行；`cases/ieee13/IEEE13-official.dss` | 未开始 | 阻塞层级：p.u. 基准 / 数据模型层。前置条件：先扩网络基准声明结构，再补归算公式与对照用例 |
| 单次求解峰值 RSS 测量 | 稳态驻留 RSS（`repeats=5000`）已实测：4/13/100/1000 节点 8.098/8.062/8.133/8.816 MiB；单次峰值 RSS（`repeats=1`）本轮 `samples=0` 记未测，未用稳态值或历史值填充 | 单次进程存活跨过宿主首次采样，取存活期 `WorkingSet64` 最大值；记录样本数、进程存活 ms；与稳态驻留口径分列不混列 | `docs/VERIFICATION.md` §4.2.1、§4.2.2、§4.4；`examples/bench_memory`；`scripts/bench_memory_rss.ps1` | 未开始 | 阻塞原因：core 与 runtime 未暴露进程内堆 / 分配计数接口；短寿命进程在首次读取前退出。可测方法：拉长单次进程存活（求解后短等待）、启动即采样宿主、或进程内暴露分配计数接口（见 §4.2.1） |
| pandapower 交叉对照 | 本机 Python 3.13.16 已装 pandapower 3.5.6 且 `import` 正常；仓库未接对照模型 / 脚本，无 pandapower 参考数值，不用 OpenDSS 结论代偿 | 另建 pandapower 模型（同拓扑、同负荷、同电容），与 MoonBit 逐相模长 / 相角同口径比较并单独标注容差与口径；脚本纳入可复现命令 | `docs/VERIFICATION.md` §6.2；`README.md`、`DELIVERY.md` 口径备注 | 未开始 | 接入成本待评估：需先把 MoonBit 剖面导出为 pandapower 可建网的模型，或在 pandapower 侧重写同口径算例；做不完保留本条目，不硬凑对照数字 |
| 发布版本与源码分叉 | README 安装命令写 `Duckweed/moon-power-flow@0.2.6`；源码 Unreleased 段已含本轮 delta 变体剖面、对照脚本与文档口径收敛，内容超出已标记的 0.2.6。本轮不改版本号、不建 tag、不 publish | 发版前核对：README / README.en / DELIVERY 安装命令与源码一致；CHANGELOG Unreleased 转正式版本段；版本号、tag、publish 动作由用户决定后再执行 | `README.md`、`README.en.md` L125、`CHANGELOG.md` Unreleased；`moon.mod` | 阻塞 | 阻塞原因：是否升版本号、是否打 tag、是否发布到 mooncakes 属于用户决定项；本轮只收口源码与文档口径，不代做发版动作 |
