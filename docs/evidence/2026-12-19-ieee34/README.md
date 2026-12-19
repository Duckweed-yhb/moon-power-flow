# IEEE 34（Mod 2）与 OpenDSS 静态闭环对照证据（0.6.10，2026-12-19）

- 模型：`cases/ieee34/ieee34Mod2.dss`（官方 IEEE 34 Mod 2，56 母线 / 51 线路 /
  8 变压器（SubXF Δ-Y、XFM1 Y-Y + 6 台单相调节器）/ 6 RegControl / 38 负荷 / 2 电容）。
- 脚本：`scripts/ieee34_loader.py` → `scripts/gen_ieee34.py` →
  `dist/ieee34.mbt`、`examples/ieee34_demo`；对照 `scripts/check_ieee34_opendss.py`。
- 口径：两侧同为 OpenDSS `controlmode=static`，初始抽头为加载时档位（0），
  MoonBit 侧 `run_regcontrol_opendss_static` 按 OpenDSS `RegControl` 的 Delay 秒
  最近组队列（reg1 Delay=15 / reg2 Delay=30）与 `AtLeastOneTap` 0.7 步长规则闭环。
- 判据：max |dV| ≤ 5e-3 p.u.（0.5%，沿用 IEEE 123 同档）；容差未改。
- 结果：
  - 最终抽头两侧逐项一致：`creg1a=13, creg1b=5, creg1c=5, creg2a=12, creg2b=12, creg2c=12`；
  - `max |dV| = 1.730434e-05 p.u. @ 890.1`；
  - `max |dI| = 2.950491e-03 p.u. @ l5.1`；
  - `max |dVUF| = 1.564627e-04 pp @ 888`；
  - **PASS**。
- 原始文件：`baseline.json`（全部计数 / 抽头 / 对照数值 / 判据）、
  `moonbit_static_closed_loop.txt`（MoonBit 逐母线 / 逐线路输出）。
- 复现：`python scripts/check_ieee34_opendss.py`。
