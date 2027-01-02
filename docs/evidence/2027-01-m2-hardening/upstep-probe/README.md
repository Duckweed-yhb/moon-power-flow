# 升台阶探索性曲线诊断记录（诊断记录、非通过性门禁）

> 本目录是 **诊断记录、非通过性门禁**：`scripts/diagnose_ieee34_timing_upstep_opendss.py`
> 与 `examples/ieee34_timed_upstep_probe` 均只用于定位/留档探索性升台阶曲线的差异与
> 修复验证，不接入 CI 门禁、不改变已通过的两步降负荷验收曲线
> `scripts/check_ieee34_timing_step_opendss.py`（53/53）及其原验收证据。
> 原 `docs/evidence/2027-01-m2-hardening/` 根目录文件保持 2027-01-02 修复前快照不动；
> 本目录补记根因、修复前/后与受控扰动证据。验证日期 2027-01-02。

## 0. 结论与选择

**选择方案①（复现并定位根因；确认为实现缺陷并修复）。**

- 旧实现（基线 `a5995ca`）在探索性升台阶剖面 A `(0,1.0)->(30,1.06)->(75,0.94)` 与
  剖面 B `(0,1.0)->(30,1.03)->(75,0.90)` 上出现事件差：A 为 75/75 事件但首个分歧
  `event[43]`（OpenDSS 在 t=43 s 有 `creg1a 14->15`，旧库下一事件是 t=44 s
  `creg2a 7->8`，旧库把 `creg1a 14->15` 推迟到 t=57 s）；B 为 OpenDSS 68 事件 vs
  旧库 72 事件，首个分歧 `event[39]`（OpenDSS t=41 s `creg1a 13->14`，旧库下一事件
  t=42 s `creg2a 6->7`）；两剖面终态抽头均相同。镜像见
  `pre_fix_upstep_probe.txt` 与 `library_upstep_*.txt` / `post_fix_upstep_probe.txt`。
- **根因**：不是求解器浮点精度或负荷缩放误差（关键拍库内与 OpenDSS 的补偿控制电压差
  仅 `0.00058~0.00064 V`，而距 band 边界余量为 `+0.0225 V` / `-0.0422 V`，两侧对
  “入带/出带”的判断一致），而是旧 `dist/regcontrol_timing.mbt` 的 **Delay/TapDelay
  控制队列语义没有完整复现 OpenDSS TIMEDRIVEN 队列**：
  OpenDSS `RegControl.DoPendingAction` 每次动作后按 `TapDelay` 推入一个**不保存句柄**
  的后续队列项；回带时 `RegControl.Sample` 只删除 `ControlActionHandle` 对应的 Delay
  动作并清 `PendingTapChange`，删不掉这个后续项。若控制器短暂回带后又在 TapDelay 到期
  前被其他控制器动作再次推出带，该后续项仍会在 TapDelay 到期时动作。旧库只有
  `pending_dir` / `pending_since` / `blocked_until` 的简化模型，回带后重新起算
  Delay（15 s），漏掉该 TapDelay 后续动作。
- **修复**：`dist/regcontrol_timing.mbt` 按 OpenDSS 源码头实现 TIMEDRIVEN 队列状态：
  `armed`（`RegControl.Armed`）、可被回带取消的 handle Delay 动作
  （`handle_live` / `handle_due`）、以及不保存句柄的 TapDelay 后续项
  （`orphan_dues`）；并在所有控制器入带时仍处理到期队列项（`PendingTapChange=0`
  时仅清 `Armed`、不动作）。修复后 A 75/75、B 68/68 以及两个受控扰动均与 OpenDSS
  逐事件零偏移一致（`post_fix_upstep_probe.txt`）；已通过的两步降负荷验收曲线
  53/53、线性 46/46、恒定 60/60 与旧判定/容差均不变。
- 新增白盒回归 1 条（`dist/regcontrol_load_profile_test.mbt`：
  `timed regcontrol OpenDSS stale TapDelay queue upstep regression`）锁定 A/B 两剖面
  事件数、终态与关键事件 t=43 / 69 / 90 s；四后端计数见最终验证记录。

## 1. 完整参数与两侧事件对照

诊断脚本 `scripts/diagnose_ieee34_timing_upstep_opendss.py` 固定并打印：
IEEE 34 Mod 2，`dt=1 s`、`horizon=120 s`、`max_tap_operations=100`、
`tol=1e-10`、`max_iter=300`、`ieee34_regcontrol_specs()`；
OpenDSS 0.9.4 `LoadShape.default` `npts=121`、`sinterval=1`、
`PMult=[f(1)..f(120),f(0)]`、回读断言；
`set mode=daily → stepsize=1s → number=1 → controlmode=time` 并回读断言；
t=0 预采样（`SolveNoControl()+SampleDoControlActions()`）总有功 `-1801.747190 kW`，
每步 `Solution.Converged()=True`。OpenDSS 0.9.4 未暴露 `Solution.Tolerance` 属性
（模型未显式设置容差，使用 OpenDSS 默认），`MaxIterations=15`、
`MaxControlIterations=10`、本诊断中单步求解迭代最大 `6~7`。

剖面与完整结果（`post_fix_upstep_probe.txt`、`pre_fix_upstep_probe.txt`）：

| 剖面 | 分段常数参数（t 秒，倍率） | 修复前（a5995ca） | 修复后（0.6.21 候选） |
|---|---|---|---|
| `upstep_A` | `(0,1.0) -> (30,1.06) -> (75,0.94)` | 75/75 事件但 strict **False**；首分歧 `event[43]`：OpenDSS t=43 `creg1a 14->15` vs 旧库 t=44 `creg2a 7->8`；终态 `14/5/6/10/11/11` 相同；旧库 `sweeps=157` | **75/75 事件 strict True**；首分歧 none；终态一致；`sweeps=156` |
| `upstep_B` | `(0,1.0) -> (30,1.03) -> (75,0.90)` | OpenDSS 68 vs 旧库 72 事件 strict **False**；首分歧 `event[39]`：OpenDSS t=41 `creg1a 13->14` vs 旧库 t=42 `creg2a 6->7`；终态 `12/5/5/11/10/11` 相同 | **68/68 strict True**；终态一致；`sweeps=153` |
| `perturb_1.062_no_inband` | `(0,1.0) -> (30,1.062) -> (75,0.94)` | 75/75 strict **True**（tap14 在 t=41 动作后已不在带内，无短暂回带） | 75/75 strict True（对照） |
| `perturb_1.058_narrow_inband` | `(0,1.0) -> (30,1.058) -> (75,0.94)` | OpenDSS 73 vs 旧库 75，首分歧同 `event[43]`；终态相同 | **73/73 strict True** |

完整两侧事件序列（修复前与修复后）逐行见 `pre_fix_upstep_probe.txt` 与
`post_fix_upstep_probe.txt` 中的 `event[..] OpenDSS=... library=...` 列表。

## 2. 首个分歧拍的补偿电压与 band 边界差值

`upstep_A` 关键状态（库内 snapshot `horizon=t` 是 tick t 动作前评估；OpenDSS 快照为
`Solve(t)` 之后，即同拍动作并重解之后；因此库内 snapshot t=42 对应 OpenDSS post-Solve
t=41，库内 snapshot t=43 对应 OpenDSS post-Solve t=42）：

| 状态 | creg1a 档位 | 库内 `v_comp` (V) | OpenDSS `Vcontrol` (V) | 差值 (V) | band (V) | 库内边界余量 | OpenDSS 边界余量 |
|---|---:|---:|---:|---:|---|---:|---:|
| pre-t42（lib snap 42 / ODSS post 41） | 14/14 | 121.022515838 | 121.021935762 | +0.000580076 | [121,123] | +0.022515838 | +0.021935762 |
| pre-t43（lib snap 43 / ODSS post 42） | 14/14 | 120.957793959 | 120.957153826 | +0.000640132 | [121,123] | -0.042206041 | -0.042846174 |
| 修复后 post-t57（lib snap 57 / ODSS post 57） | 15/15 | 121.231356168 | 121.231061541 | +0.000294627 | [121,123] | +0.231356168 | +0.231061541 |

（修复前 t=57 状态：旧库 tap 14 / `v_comp=120.530203006`，OpenDSS tap 15 /
`Vcontrol=121.231061541`，差值 `-0.700858535 V`；这正是旧库漏掉 t=43 动作后的后续偏差。）

判读：两侧控制电压差 `~6e-4 V` 远小于 `+0.0225 V` 和 `-0.0422 V` 的边界余量，且两侧
同拍均判定为入带（t=41 动作后）/ 出带（t=42 动作后），说明不是浮点精度或负荷缩放
误差；触发条件是**短暂回带（tap14 v_comp 121.022 > 121）后再出带（120.958 < 121）发生在
TapDelay=2 s 内**（t=41 动作 → t=42 creg2a/b/c 动作 → t=43 TapDelay 后续项到期）。
`perturb_1.062_no_inband` 消除了该回带（tap14 在 t=41 后已 <121），旧库与 OpenDSS
也 75/75 一致；`perturb_1.058_narrow_inband` 保留短暂回带（+0.06 V / -0.0046 V），
旧库再次出现同一首分歧，修复后 73/73 一致。受控扰动支持“回带+未取消 TapDelay 后续项”
的机制而不是数值噪声。

## 3. OpenDSS 源码依据与修复说明

`opendss_source_excerpt.txt` 摘录 dss_capi master（commit
`f5728aec36becd20c19ad2dfc98fa8cf181f8835`，DSS C-API 0.14.5 / OpenDSS SVN 3723）
关键行号：

- `RegControl.pas` `DoPendingAction`（TIMEDRIVEN，约 780–830 行）：动作后
  `if PendingTapChange <> 0.0 then ActiveCircuit.ControlQueue.Push(TapDelay, 0, 0, Self)`
  **未保存返回句柄**；`PendingTapChange` 也未清零。
- `RegControl.pas` `Sample`（约 1082–1135 行）：出带且 `not Armed` 时
  `ControlActionHandle := ControlQueue.Push(ComputeTimeDelay(Vactual), ...)` 并
  `Armed := TRUE`；回带时 `PendingTapChange := 0`，`if Armed then
  ControlQueue.Delete(ControlActionHandle); Armed := FALSE`。被删除的只有
  `ControlActionHandle`，删不掉上一条不带句柄的 TapDelay 后续项。
- `ControlQueue.pas` `Push(Delay,...)` 使用当前时间 `+ Delay`；`DoActions` 弹出并执行
  所有 `actionTime <= t` 的动作。
- `Solution.pas` `SolveSnap` / `Sample_DoControlActions`：同一时间步循环
  `SolveCircuit + CheckControls`；`Sample_DoControlActions` 先采样全部控制器再执行到期
  队列动作。

时间线（`upstep_A`，t=41/42/43）：
1. t=41：creg1a `13->14` 动作，`DoPendingAction` 推入 due t=43 的 TapDelay 后续项
   （无句柄）；同拍重解重采样 tap14 `v_comp=121.022` 入带 → `Pending=0`、
   `Delete(ControlActionHandle)` 删的是旧句柄、`Armed=false`；**t=43 后续项残留**。
2. t=42：初始采样仍在带内；creg2a/b/c `6->7` 动作后重解，creg1a tap14
   `v_comp=120.958` 出带 → `Armed` 为 false，推入新的 Delay=15 s 动作（due t=57），
   但 t=43 残留后续项仍在。
3. t=43：残留项到期，`Pending` 非零 → creg1a `14->15` 动作（OpenDSS 事件 t=43）；
   同拍重解入带后取消 t=57 的新 Delay 动作。

旧库 `pending_dir` / `pending_since` / `blocked_until` 没有建模“动作后 TapDelay 后续项
不保存句柄、回带仍残留”的行为，回带后在 t=42 重新起算 Delay 15 s，于是把
`creg1a 14->15` 推迟到 t=57，并造成 A 的后续事件错位、B 的 4 个多余事件。
修复（`dist/regcontrol_timing.mbt`，0.6.21 候选）：按上述源码头加入
`armed` / `handle_live` / `handle_due` / `orphan_dues` 状态机；每次动作后推入
`orphan_dues += tick + tap_delay_ticks`；回带时仅取消 handle 动作；所有控制器入带时
仍消费到期队列项（`pending=0` 时只清 Armed，不产生事件）。修复后旧 60/60、46/46、
53/53 与 OLTC/M8/M3 等回归不变（见最终验证与 `docs/VERIFICATION.md` §3.14 更新）。

## 4. 复现命令

```sh
# 修复后诊断（当前工作树；4 个剖面，含完整事件与状态表）
python scripts/diagnose_ieee34_timing_upstep_opendss.py

# 库内单剖面输出（默认 A；显式参数为 t1 m1 t2 m2）
moon run examples/ieee34_timed_upstep_probe --target native
moon run examples/ieee34_timed_upstep_probe --target native 30 1.03 75 0.90

# 新增白盒回归（A/B 两剖面）
moon test --target native --filter "*stale TapDelay queue upstep*"
```

修复前复现：在 `git worktree add --detach <tmp> a5995ca` 的基线源码树中复制本候选的
`examples/ieee34_timed_upstep_probe/` 与 `scripts/diagnose_ieee34_timing_upstep_opendss.py`
（仅用该基线已有的公开 API），在该 worktree 运行同一诊断命令，输出即
`pre_fix_upstep_probe.txt`（同一诊断脚本在旧实现上返回 exit 1 并报告首分歧）。

## 5. 文件

| 文件 | 内容 |
|---|---|
| `pre_fix_upstep_probe.txt` | 基线 `a5995ca` 工作树跑同一诊断脚本的完整输出（A/B/2 扰动、修复前首分歧与完整事件列表、状态表；诊断结果 mismatch present，exit 1） |
| `post_fix_upstep_probe.txt` | 修复后工作树诊断脚本完整输出（A/B/2 扰动全部 strict exact、状态表、完整事件列表；exit 0） |
| `library_upstep_A.txt` | 修复后 `moon run examples/ieee34_timed_upstep_probe --target native` 输出（默认剖面 A：75 事件、终态、t=41/42/43/57 快照） |
| `library_upstep_B.txt` | 修复后同一示例显式参数 B（`30 1.03 75 0.90`）输出（68 事件） |
| `whitebox_upstep_regression.txt` | 新增白盒回归测试输出（1/1 pass） |
| `opendss_source_excerpt.txt` | OpenDSS dss_capi 源码摘录（RegControl/Sample/DoPendingAction/ComputeTimeDelay、ControlQueue.Push/DoActions、Solution.SolveSnap/Sample_DoControlActions），含 URL 与 commit |
| `environment.txt` | 时间、环境、moon 版本、HEAD 与生成证据前工作树状态 |

本目录不修改原验收证据（`docs/evidence/2027-01-m2-hardening/` 根目录）与旧判定/容差；
所有数字与命令可复跑。
