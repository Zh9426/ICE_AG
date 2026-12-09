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
