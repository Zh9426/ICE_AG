# ICE 纯发射 Simulator 序列控制诊断驱动（D1–D5）

本目录用于定位 2026-12-09 首轮台架 Simulator 测试中暴露的核心问题：
- **BUG-07**：纯发射驱动下 `Freeze` 按钮无法稳定冻结；
- **BUG-08**：有限照射 `stop` 自动停机无法确认；
- **BUG-09**：`EventAnalysisTool` 提示无 `jump` 异步序列缺少 `sync`；
- **BUG-10**：纯发射序列缺少真实执行反馈；
- **BUG-11**：主机上电（`VDAS == 1`）时点击 `Simulate` 按钮会触发 `VSX.m` 切换至 `simulateMode = 0` 真实硬件模式。

## 1. 控制变量实验矩阵

五套脚本共享完全一致的基础发射参数：`P9-4ULts` 全 64 元、`focus = 20 mm`、`6.0 MHz`、`24` 周期、`halfCycleDuty = 1.0`、`PRI = 5000 μs`（`200 Hz`）、`20` 批 × `50` 发 = `1000` 发（名义总时长 **`5.000 s`**，每批 **`0.250 s`**）、`TPC(1).hv = 1.6 V`、`simulateMode = 1`、`RcvBuffer.rowsPerFrame = 8192`。

| 编号 | 脚本 | 硬件循环 (`loopCnt`/`loopTst`) | `returnToMatlab` | `sync` | `stop` | 验证目标 |
| --- | --- | :---: | :---: | :---: | :---: | --- |
| **D1** | `SetUpP9_4TSICE_Diag_D1_Unrolled_NoRTM.m` | 否（展开 20 批） | 否 | 否 | 是 | 基线有限序列在 Simulator 中的实际推进速度与 `stop` 行为 |
| **D2** | `SetUpP9_4TSICE_Diag_D2_Unrolled_WithRTM.m` | 否（展开 20 批） | 是（每批 1 次） | 否 | 是 | 仅加入 `returnToMatlab` 是否恢复 `Freeze` 响应 |
| **D3** | `SetUpP9_4TSICE_Diag_D3_HwLoop_NoRTM.m` | 是（`loopCnt=19`） | 否 | 否 | 是 | 复现当前 12 套预设架构，对比 `wall` 与 `nominal` 耗时 |
| **D4** | `SetUpP9_4TSICE_Diag_D4_HwLoop_WithRTM.m` | 是（`loopCnt=19`） | 是（每批 1 次） | 否 | 是 | 硬件循环 + `returnToMatlab` 是否同时满足有限循环与稳定 `Freeze` |
| **D5** | `SetUpP9_4TSICE_Diag_D5_HwLoop_RTM_Sync.m` | 是（`loopCnt=19`） | 是（每批 1 次） | 是（独立 Event，`2.0 s` 超时） | 是 | 单独验证 `sync` 对软硬件步调同步及 `EventAnalysisTool` 警告的影响 |

> **安全提醒（BUG-11）**：根据随包 `VantageNXT-2.3.2-p2/System/+vsv/+vsx/VSX.m`（L2907–L2930），当超声主机开机（`VDAS == 1`）时，在 VSX 界面中将 `Simulate` 按钮点掉会把 `Resource.Parameters.simulateMode` 改写为 `0` 并以真实硬件模式重启序列。运行 D1–D5 期间**禁止关闭 `Simulate` 按钮**；脚本回调每次打印都会核对 `simMode`，若偏离 `1` 会以红字 `[WARN]` 报警。

## 2. 真实事件驱动观测机制（Task 04）

五套脚本均通过 Verasonics 官方 `Process(1..3).classname = 'External'`（`Parameters = {'srcbuffer','none'}`）+ `EF(1..3).Function = vsv.seq.function.ExFunctionDef(...)` 在 Event 序列中直接挂接回调，而非 MATLAB 软件定时器猜测：
- `diagOnStart`：序列首事件执行，打印 `[MODE]` 与 `[START]`，并初始化 base 工作区结构体 `iceDiagState`；
- `diagOnBatch`：每批末尾由软件序列器实际执行一次，累加真实批次数并打印 `[PROGRESS] ... | wall=... s | nominal=... s | freeze=... | simMode=...`；
- `diagOnEnd`：最终 `stop` 事件前执行，打印 `[END]` 与 `[STOP]`。

关闭 VSX 后，可在 MATLAB 命令行直接查看 `iceDiagState`（含 `batchCount`、`batchWallS`、`freezeObserved`、`simModeChanged`、`endReached`）。

## 3. 实验室执行步骤（按顺序 D1 → D2 → D3 → D4 → D5）

1. 在实验室控制电脑 MATLAB 中先执行：
   ```matlab
   cd('D:\VantageNXT-2.3.2-p2');
   activate;
   ```
2. 运行对应诊断脚本（如 `run('<repo>\verasonics\curing_mode\diagnostics\SetUpP9_4TSICE_Diag_D1_Unrolled_NoRTM.m')`），确认命令行输出 `[INIT]`、`[MODE]`、`[SAVE]` 后再执行 `VSX`。
3. 对每个脚本分别记录两轮现象：
   - **自动停机测试**：不点击任何按钮，观察命令行 `[PROGRESS]` 推进速率（`wall` vs `nominal`）、是否打印 `[END]` / `[STOP]`，以及 `Freeze` 按钮是否自动进入按下（冻结）状态；
   - **手动 Freeze 测试**：点击 `Freeze`（若已自动冻结则先解除再重新触发），观察中途点击 `Freeze` 能否稳定停住，以及再次点击能否从头重新运行。
4. 在 `VSX` 之外可用 `EventAnalysisTool` 对 D3/D4/D5 的 `.mat` 复查 BUG-09 警告是否随 D5 的 `sync` 消除。

---

## 4. 2026-12-10 Simulator 实测结案与 D6 / D7 空载实机验证

2026-12-10 实验室 Simulator（`simulateMode = 1`, `VDAS = 1`, `1.6 V`）已实跑完成 `D1 → D5`，完整日志归档于 [diag_log_2026-12-10.txt](../../../results/bench_diagnostics_2026-12-10/diag_log_2026-12-10.txt)（并结合现场手写观察记录）：
- `D1`（5 轮）：`0.008–0.018 s`；`D2`（2 轮）：`0.043–0.056 s`；`D3`（3 轮）：`0.006–0.009 s`；`D4`（3 轮）：`0.044–0.056 s`；`D5`（5 轮）：`0.036–0.056 s`；全部精确完成 `20/20` 批、`endReached = 1`、`simModeChanged = 0`、零报错。
- **根因结案（BUG-07 / BUG-08）**：Simulator 下纯 TX 序列不执行硬件微秒倒计时（`timeToNextAcq` 不阻塞），`6–56 ms` 内即跑完全部 `1000` 发并命中 `stop` 自动置位 `freeze = 1`（按钮凹陷）；手动点按 `Freeze` 解冻后立即重跑并在几十毫秒内再次命中 `stop` 弹回凹陷态。因此**序列计数、`stop` 停机与 `returnToMatlab`（D2/D4/D5 比 D1/D3 多 ~35 ms）均工作正常**，但硬件真实走时精度与运行中途 `Freeze` 急停只能在真实硬件时钟下验证。

### D6 / D7 空载实机对照矩阵（`simulateMode = 0`, `fakeScanhead = 1`, 锁定 `1.6 V`）

两套脚本沿用 D5 的 `硬件循环 + returnToMatlab + 独立 sync + EF 事件日志` 架构，**将每批末位 TX 设为 `seqControl = 0`** 以避免跨批 `sync + returnToMatlab` 引发误报 `missed timeToNextAcq`（同时保留其余 `timeToNextAcq` 不加 `'ignore'`，以便真实暴露任何定时滑移）：

| 编号 | 脚本 | 频率 / 周期 | PRI | 批次配置（名义总时长） | 安全锁 | 验证目标 |
| --- | --- | :---: | :---: | :---: | --- | --- |
| **D6** | [SetUpP9_4TSICE_Diag_D6_HwDryRun_5s_PRI5000us.m](SetUpP9_4TSICE_Diag_D6_HwDryRun_5s_PRI5000us.m) | `6.0 MHz` / `24` | `5000 μs` | `20 × 50` = `1000` 发（`5.000 s`） | `simulateMode=0`, `fakeScanhead=1`, `TPC(1).hv=max=1.6 V` | 保守频率真机定时（`wall ≈ 5.00 s`）、中途 `Freeze` 急停与解冻重跑 |
| **D7** | [SetUpP9_4TSICE_Diag_D7_HwDryRun_5s_A1_PRI590us.m](SetUpP9_4TSICE_Diag_D7_HwDryRun_5s_A1_PRI590us.m) | `6.0 MHz` / `24` | `590 μs` | `20 × 425` = `8500` 发（`5.015 s`） | `simulateMode=0`, `fakeScanhead=1`, `TPC(1).hv=max=1.6 V` | 复现 `A1` 高频 PRI 真实走时（`wall ≈ 5.015 s`）、零 `missed timeToNextAcq` 与 `<0.3 s` 急停 |

> **空载实机物理安全条件（必须严格执行）**：依据随包 `VSX.m`（L1924–L2040）与 `HelpText/Resource/Parameters/fakeScanhead.pdf`，`fakeScanhead = 1` 仅允许在**未连接任何真实探头**时使用（`VSX` 会同时将所有 `TPC.hv` 与 `maxHighVoltage` 强制钳位在最低电压 `1.6 V`）。如果物理连接了探头，必须先拔下探头或确认探头处于水耦合状态，再运行 `D6 → D7`。

### D6 → D7 实验室执行与通过门槛

1. **物理检查**：确认探头已拔下（`fakeScanhead` 空载），打开主机电源；在 MATLAB 执行 `cd('D:\VantageNXT-2.3.2-p2'); activate; diary('I:\hw_dryrun_log.txt');`。
2. **先跑 `D6` 再跑 `D7`**：分别运行脚本后执行 `VSX`，每个脚本测三轮：
   - **第 1 轮（自动停机）**：不按按钮，确认每 ~`0.25 s` 打印一行 `[PROGRESS]`，约 `5.0 s` 到达 `[END]` / `[STOP]` 后 `Freeze` 自动凹陷；
   - **第 2 轮（中途急停）**：点击 `Freeze` 解冻重跑，行至第 `6–10` 批（~`1.5–2.5 s`）时**再次点击 `Freeze`**，确认 `1` 批内（`<0.3 s`）立即停住且保持凹陷；
   - **第 3 轮（恢复重跑）**：再次解冻确认从 `Batch 1/20` 完整跑完 `5.0 s` 停机，关闭 `VSX` 后执行 `disp(iceDiagState); disp(iceDiagState.batchWallS);`。
3. **放行标准**：`endWallS ≈ 5.00 s`（D6）/ `≈ 5.015 s`（D7）、中途 `Freeze` 即时生效、无 `missed timeToNextAcq` / `sync` 超时 / `24` 周期波形校验报错后，方可将该架构回合至 12 套 `bench_presets/`。
