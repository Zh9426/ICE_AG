# ICE_AG 台架首轮 Simulator 测试与序列控制诊断记录（2026-12-09）

## 1. 测试概况与环境（实验室实测记录）

- **测试对象**：`verasonics/curing_mode/bench_presets/` 下 12 套 Profile 1 纯发射驱动（首轮重点加载 `expose_60s/` 中的 A1、A22 及已测 B 组，并以 `SetUpP9_4TSICE_FlashAngles.m` 原版成像驱动作阳性对照）。
- **实验室环境**（本机专有路径，跨电脑可能不可用）：Verasonics Vantage NXT、`VantageNXT-2.3.2-p2`（`D:\VantageNXT-2.3.2-p2`）、MATLAB R2024a、Windows 10 专业工作站版；许可含 `Hardware / Simulator / Reconstruction / Triggers`（2026-07-17 至 2027-07-17）；默认 `simulateMode = 1`、`TPC(1).hv = 1.6 V`、探头未连接。
- **首轮已确认项**：
  1. 执行 `activate` 且开启超声主机后，Simulator 授权恢复，已测纯发射驱动可正常加载至 VSX 并生成原生控制面板（`High Voltage P1`、`TGC`、`Tools`、`Simulate`、`Freeze`、窗口正常退出）。
  2. 静态核查确认 Event 与 SeqControl 表结构与源码一致（例如 A1 60s：103 Events、100 TX/批、`loopCnt = 1016`、`loopTst -> Event 2`、末尾 `stop`、名义 101700 发 / 60.003 s）。
  3. 原版成像驱动（`simulateMode = 1`）在同一环境下可正常 `Freeze`，将故障排查范围收窄至纯发射改版的序列控制架构。
- **首轮暴露的问题**：
  - 已定位并修复基础兼容性：`BUG-01/02`（未 `activate` 导致缺 `computeTrans` / `vsv.seq.getBaseComp`）、`BUG-04`（`RcvBuffer.rowsPerFrame = 4096` 导致未使用 `Receive(1).endSample` 越界，需扩至 `8192`）、`BUG-05`（相对路径 `MatFiles/...` 依赖 `pwd`）。
  - 尚未定位根因的运行问题：`BUG-07`（纯发射驱动下 `Freeze` 无法稳定冻结）、`BUG-08`（60 s 自动停机在等待 >90 s 后无明显 UI 反馈）、`BUG-09`（`EventAnalysisTool` 提示无 `jump` 异步序列缺 `sync`）、`BUG-10`（纯发射缺少真实执行可观测性）、`BUG-11`（`Simulate` 按钮可能切换运行模式）。

## 2. 厂商源码与手册核查结论（Task 02）

> 说明：指定 `F:/xwechat_files/.../2026-10/` 目录在本机不可访问；以下全部依据仓库旁随包 `VantageNXT-2.3.2-p2/` 官方文档与源码（跨电脑可能不可用）。

1. **`Freeze`、`stop` 与 `returnToMatlab` 交互机制**（`HelpText/SeqControl/command/KW/returnToMatlab.pdf`、`stop.pdf`；`System/+vsv/+vsx/VSX.m` L2603–L3105；`Utilities/vsx_gui.m` L658–L676）：
   - `VSX.m` 主循环为 `while vsExit == 0`：先 `drawnow`、检查 `if freeze == 1`（调用 `stopSequence` 并阻塞于 `waitfor(Freeze, 'Value', 0)`，解除后发 `startSequence`），再执行 `runAcq(VSX_Control)`；返回后若 `runAcq` 将 `freeze` 置 `1`（由 `stop` 触发），`VSX.m` L3098–L3104 自动将界面 `Freeze` 按钮设为 `Value = 1`。
   - `returnToMatlab` 是 `runAcq` 在序列运行期间把控制权交还 MATLAB 处理 GUI 回调的唯一机制；无 `returnToMatlab` 时，软件序列器在单次 `runAcq` 调用内持续推进直到 `stop`。
   - **对 BUG-07 / BUG-08 的直接推论**：纯 TX 序列不含 `Receive`/`Recon`/`Process`/`transferToHost` 且无 `sync` 和 `returnToMatlab`，在 Simulator 下软件序列器可能与底层时序脱节并在毫秒级跑完循环直接命中 `stop`（将 `freeze` 置 `1`；用户点击 `Freeze` 将 `Value` 改为 `0` 后立即重跑并再次命中 `stop` 弹回 `1`），或在 `runAcq` 内无法及时响应中断。该推论须由 D1–D5 的真实事件日志实证。
2. **`sync` 规则与 `EventAnalysisTool` 警告（BUG-09）**（`HelpText/SeqControl/command/KW/sync.pdf`；`Tools/EventAnalysis_Tool/EventAnalysisTool.m` L551–L568、L584–L586）：
   - `sync` 使硬件与软件序列器在指定 Event 双向等待（软件默认超时 `500000 μs`，可由 `argument` 指定；硬件无超时）。
   - `EventAnalysisTool` 明确禁止 `sync` 与 `timeToNextAcq` 同处一个 Event，必须拆分为独立 Event。
3. **`Simulate` 按钮模式切换风险（BUG-11）**（`System/+vsv/+vsx/VSX.m` L2907–L2930）：
   - 源码确认：当超声主机开机（`VDAS == 1`）时，将 `Simulate` 按钮切换为 OFF（`simButton == 0`）会把 `Resource.Parameters.simulateMode` 改为 `0` 并通过 `Control.Command = 'set&Run'` 以**真实硬件模式重启序列**。
4. **`RcvBuffer.rowsPerFrame` 容量需求（BUG-04）**（`Utilities/computeTrans.m` L1859）：
   - `P9-4ULts` 标称 `Trans.frequency = 6.5 MHz`，在 `P.endDepth = 400` 波长、`sampleMode = 'NS200BW'`、`demodFrequency = 12 MHz` 下，未调度的 `Receive(1)` 仍由 `runAcq` 校验 `endSample`（约 `6016–6144` 采样点，大于 `4096`）；扩大至 `8192`（`64 × 128`）即可提供充足余量。

## 3. 本轮代码更新（Task 01 / Task 03 / Task 04）

1. **Task 01 — 12 套台架预设基础兼容性修复**（`verasonics/curing_mode/bench_presets/{short_check,expose_60s}/SetUpP9_4TSICE_*.m`）：
   - 保留全部 12 套预设原有频率、周期数、PRI、焦距、照射时长与安全起步标志（`simulateMode = 1`、`TPC(1).hv = 1.6 V`、`VSX` 注释关闭）；
   - 统一加入 Verasonics `activate` 环境依赖检查（`computeTrans`、`computeTXDelays`、`computeRegions`、`computeTGCWaveform`、`vsv.seq.getBaseComp`、`VSX`）；
   - 统一将 `Resource.RcvBuffer(1).rowsPerFrame` 由 `4096` 增至 `8192`；
   - 统一改用 `vantageRoot = fileparts(which('VSX'))` 与 `fullfile(vantageRoot, 'MatFiles', ...)` 保存 `.mat`，消除 `pwd` 依赖且不硬编码 `D:\`；
   - 统一输出 `[INIT]` / `[MODE]` / `[SAVE]` / `[NEXT]` 启动与防误切提醒。
2. **Task 03 & Task 04 — 5 套控制变量 Simulator 诊断驱动与事件驱动日志**（[diagnostics/README.md](../../verasonics/curing_mode/diagnostics/README.md)）：
   - `D1`（展开有限序列、无 `returnToMatlab`）、`D2`（展开有限序列 + `returnToMatlab`）、`D3`（硬件循环 `loopCnt/loopTst`、无 `returnToMatlab`，复现当前架构）、`D4`（硬件循环 + `returnToMatlab`）、`D5`（硬件循环 + `returnToMatlab` + 独立 `sync` 对照）；
   - 共享一致基准参数（`6.0 MHz`、`24` 周期、`PRI = 5000 μs`、`20 × 50 = 1000` 发、名义 `5.000 s`、`1.6 V`、`simulateMode = 1`）；
   - 通过官方 `Process(1..3).classname = 'External'`（`'srcbuffer','none'`）+ `EF(1..3)` 在序列首、每批末与 `stop` 前直接输出真实事件执行日志（`[MODE]` / `[START]` / `[PROGRESS]` / `[CONTROL]` / `[END]` / `[STOP]`），并将轨迹写入 base 工作区 `iceDiagState`。

## 4. 实际核验与未执行项

- **已验证**：12 套预设静态参数与安全检查全通过（`ALL_12_PRESETS_OK=True`）；5 套诊断脚本控制变量与 `EF`/`Process`/`SeqControl` 静态核查全通过（`ALL_5_DIAGS_OK=True`）；4 份厂商基线文件 SHA-256 与 `results/curing_only_2026-11-03/vendor_hashes_before.json` 全匹配；`git diff --check` 通过。
- **尚未执行**：尚未在实验室 Vantage NXT 电脑上运行修改后的 12 套预设与 D1–D5 诊断脚本。**在 D1–D5 完成 Simulator 下的稳定 `Freeze` 与可靠 `stop` 验证前，不进入真实硬件发射或探头带载照射。**

---

## 5. 2026-12-10 D1–D5 实验室 Simulator 实测结果与 BUG-07/08 结案

实验室控制电脑（`D:\VantageNXT-2.3.2-p2` / MATLAB R2024a，`simulateMode = 1`，`VDAS = 1`，`TPC(1).hv = 1.6 V`）已顺序运行 `D1 → D5` 并记录完整日志与现场按钮观察，原始日志归档于 [diag_log_2026-12-10.txt](../../results/bench_diagnostics_2026-12-10/diag_log_2026-12-10.txt)：

| 编号 | 实测轮数 | 单轮 `[END]` `wall`（名义 `5.000 s`） | `batchCount` / `endReached` | `simModeChanged` | `runAcq` 速率 | 现象与结论 |
| --- | :---: | :---: | :---: | :---: | :---: | --- |
| **D1** | 5 轮 | `0.008–0.018 s` | `20/20` / `1` | `0` | `1.34 Hz` | 全速跑完后自动冻结；手动点击 `Freeze` 即触发下一轮并瞬间弹回凹陷 |
| **D2** | 2 轮 | `0.043–0.056 s` | `20/20` / `1` | `0` | `13.10 Hz` | 20 次 `returnToMatlab` 带来 ~`35 ms` 额外耗时，其余同 D1 |
| **D3** | 3 轮 | `0.006–0.009 s` | `20/20` / `1` | `0` | `1.20 Hz` | `loopCnt=19` 精确循环 20 批后 `stop` |
| **D4** | 3 轮 | `0.044–0.056 s` | `20/20` / `1` | `0` | `44.88 Hz` | 硬件循环 + `returnToMatlab` 精确跑满 20 批并回 MATLAB |
| **D5** | 5 轮 | `0.036–0.056 s` | `20/20` / `1` | `0` | `297.87 Hz` | 加独立 `sync` 在 Simulator 下同样毫秒级放行，20 批计数与 `stop` 正常 |

**结案判断**：
1. **`BUG-07` 与 `BUG-08` 实证闭环**：在 `simulateMode = 1` 下，纯 TX 序列不执行硬件微秒倒计时，`VSX` 启动后 `6–56 ms` 内即跑完全部 `1000` 发并触发 `stop` 自动置位 `freeze = 1`（按钮凹陷）；操作者点按 `Freeze` 将 `Value` 设为 `0` 时，`VSX.m`（L2625–2720、L3098–3104）立即从 `Event(1)` 重跑并在几十毫秒内再次撞到 `stop` 把 `Freeze` 弹回凹陷态。因此序列计数、`stop` 停机与 `returnToMatlab` 均属正常，昨天的异常为 Simulator 无实时定时引起的视觉假象。
2. **修复验证通过**：`activate` 校验、`rowsPerFrame = 8192`（`BUG-04` 消除，仅见正常的 `VsUpdate status: Setting Receive(1).startDepth to 1`）、自动 `MatFiles` 路径保存与 `EF` 日志均无错通过。
3. **遗留待真机确认项**：Simulator 无法测试硬件实时走时（`wall ≈ 5.0 s`）及运行中途按 `Freeze` 急停，亦未覆盖 `A1`（`590 μs` PRI）批间无 `missed timeToNextAcq` 校验。

---

## 6. 2026-12-10 新增 D6 / D7 空载实机验证脚本（待实验室执行）

基于 `D5` 新增两套不插探头空载真机定时验证脚本（见 [diagnostics/README.md](../../verasonics/curing_mode/diagnostics/README.md)）：
- [SetUpP9_4TSICE_Diag_D6_HwDryRun_5s_PRI5000us.m](../../verasonics/curing_mode/diagnostics/SetUpP9_4TSICE_Diag_D6_HwDryRun_5s_PRI5000us.m)：`PRI = 5000 μs`、`20 × 50 = 1000` 发（`5.000 s` 名义）；
- [SetUpP9_4TSICE_Diag_D7_HwDryRun_5s_A1_PRI590us.m](../../verasonics/curing_mode/diagnostics/SetUpP9_4TSICE_Diag_D7_HwDryRun_5s_A1_PRI590us.m)：`PRI = 590 μs`、`20 × 425 = 8500` 发（`5.015 s` 名义，对齐 `A1`）；
- 两套脚本均锁定 `simulateMode = 0`、`fakeScanhead = 1`（依据 `VSX.m` L1961–2040 及 `HelpText/Resource/Parameters/fakeScanhead.pdf`，须在**确认无探头连接**下运行，且系统与脚本双保险锁定 `TPC(1).hv = maxHighVoltage = 1.6 V`），并将每批末位 TX 设 `seqControl = 0` 以避免跨批 `sync + returnToMatlab` 触发误报 `missed timeToNextAcq`。
- **当前状态**：`D6` / `D7` 已编写并计划在本机做静态/语法核查，**尚未在实验室授权 Vantage 主机上实跑**；待 `D6 → D7` 实证 `wall ≈ 5.0 s`、中途 `Freeze` 即时停机及零错误后，再将验证架构回合至 12 套 `bench_presets/`。

---

## 7. 2026-12-10 D6 / D7 空载实机（`simulateMode = 0`, `fakeScanhead = 1`）实测通过记录

实验室控制电脑（`D:\VantageNXT-2.3.2-p2` / MATLAB R2024a，主机开机 `VDAS = 1`，未插探头，`fakeScanhead = 1`，锁定 `TPC(1).hv = 1.60 V`）已按顺序完成 `D6` 与 `D7` 全部三轮空载实机测试，完整日志归档于 [hw_dryrun_log_2026-12-10.txt](../../results/bench_diagnostics_2026-12-10/hw_dryrun_log_2026-12-10.txt)：

| 编号 | 第 1 轮（自动停机） | 第 2 轮（中途手动 `Freeze`） | 第 3 轮（解冻重跑） | 报错 / 丢时告警 |
| --- | --- | --- | --- | --- |
| **D6** (`PRI=5000 μs`, 名义 `5.000 s`) | `20/20` 批，`wall = 4.924 s`（每批 `0.235–0.258 s`）后 `[STOP]` | 行至 `Batch 12/20`（`2.951 s`）点按 `Freeze` **立即停住** | 从 `Batch 1/20` 完整跑满，`endWallS = 4.9157 s` | `0` 错误、`0` `missed timeToNextAcq`、`0` `sync` 超时、`maxHv = 1.60 V` |
| **D7** (`PRI=590 μs`, 名义 `5.015 s`) | `20/20` 批，`wall = 5.018 s`（误差 `+3 ms`）后 `[STOP]` | 行至 `Batch 9/20`（`2.252 s`）点按 `Freeze` **立即停住** | 从 `Batch 1/20` 完整跑满，`endWallS = 5.0156 s`（误差 `+0.6 ms`） | `0` 错误、`0` `missed timeToNextAcq`、`0` `sync` 超时、`maxHv = 1.60 V` |

**实机验证结论**：
1. 硬件实时定时器、`loopCnt = 19` 循环、`sync` 同步、`returnToMatlab` 中途 `Freeze` 急停与 `stop` 自动冻结均在真实 Vantage NXT 主机与 `A1` 高频（`590 μs` PRI）下工作正常。
2. `P.txCycles = 24`（`TW = [6, 1.0, 48, 1]`）计及默认均衡脉冲未触碰 `< 25` 周期门槛，无需退回 23 周期。
3. 本次验证为**空载 `1.6 V`** 控制流与时序验证，尚未验证带载升压（至 `35 V`）是否报 `TPC error`、探头复阻抗、水听器声压、温升或材料固化效果。

---

## 8. 2026-12-10 将 D7 控制与实时进度报告架构回合至 12 套 `bench_presets/`

基于 `D7` 实机通过结果，统一更新 `verasonics/curing_mode/bench_presets/{short_check,expose_60s}/` 全部 12 套脚本（详见 [bench_presets/README.md](../../verasonics/curing_mode/bench_presets/README.md)）：
- 保持每套预设原有 `txFreqMHz`、`txCycles`、`priUs`、`totalDurationS`、`focusMm = 20`、`steerDeg = 0`、`simulateMode = 1`、`TPC(1).hv = 1.6 V`、`TPC(1).maxHighVoltage = 35 V`（不加 `fakeScanhead`，允许后续带载手动升压）；
- 统一接入 `批末 seqControl = 0` + 独立 `sync` + `returnToMatlab` + `Process('External','srcbuffer','none')` / `EF(1..3)` 实时脉冲数/秒数进度打印（写入 `icePresetState`），解决纯发射无图像时的进程盲区并保证 `expose_60s` 运行中途随时可在 `<0.5 s` 内一键 `Freeze` 急停。
- 尚未在实验室电脑实跑更新后的 `expose_60s/` 60 s 预设，亦尚未执行水耦合带载升压（`> 1.6 V`）与测温/声压验证；更新后的 `short_check/` 空载实机结果见下方 §9。

---

## 9. 2026-12-10 升级后 AB 组 `short_check/` 空载实机（`simulateMode = 0`, `1.60 V`）实测通过记录

实验室控制电脑（`D:\VantageNXT-2.3.2-p2`，`VDAS = 1`，**确认空载未接探头**，脚本仅将 `simulateMode` 改为 `0`；因 AB 组未设 `fakeScanhead`，UTA/转接板返回 `InvalidProbeID` 并由 `Trans.id = -1` 忽略，`TPC(1).maxHighVoltage = 35.0 V` 保持未钳位，而实际运行全程保持初始安全电压 `TPC(1).hv = 1.60 V`）完成了升级后 `short_check/` 全 6 套预设的验证。`A1_5s` 在本次先以默认 `simulateMode = 1` 跑通（其真实硬件 `simulateMode = 0` 时序已由等效 `D7` 在 §7 验证通过），随后 `A22_5s`、`A24_5s`、`B1_1s`、`B2_1s`、`B3_1s` 均在 `simulateMode = 0` 下完成自动跑满与中途 `Freeze` 急停验证。完整日志从原始记录切分归档于 [ab_short_check_dryrun_log_2026-12-10.txt](../../results/bench_diagnostics_2026-12-10/ab_short_check_dryrun_log_2026-12-10.txt)：

| 预设 | 模式与电压 | 自动跑满实测 `wall` vs 名义时长 | 中途手动 `Freeze` 表现 | 报错 / 丢时告警 |
| --- | --- | --- | --- | --- |
| **`A1_5s`** (`6.0 MHz / 24 cyc / PRI 590 μs`) | `simulateMode = 1`, `1.60 V` | `0.072 s` / `0.046 s`（Simulator，`8500/8500`）后 `[END]`/`[STOP]` | 真实硬件 `simulateMode = 0` 已由 `D7` 验证（§7：`5.018 s` / `5.0156 s`、`Batch 9` 急停） | `0` 错误、`0` 丢时、`0` 超时 |
| **`A22_5s`** (`6.5 MHz / 8 cyc / PRI 1000 μs`) | `simulateMode = 0`, `1.60 V` | 第 2 轮 `5000/5000`，`wall = 5.001 s`（名义 `5.000 s`，`+1 ms`）后 `[STOP]` | 第 1 轮在 `3500/5000`（`70.0%`, `3.493 s`）点按 `Freeze` 立即停住；解冻从头跑满 | `0` 错误、`0` 丢时、`0` 超时 |
| **`A24_5s`** (`4.5 MHz / 24 cyc / PRI 1000 μs`) | `simulateMode = 0`, `1.60 V` | 第 2 轮 `5000/5000`，`wall = 5.005 s`（名义 `5.000 s`，`+5 ms`）后 `[STOP]` | 第 1 轮在 `4750/5000`（`95.0%`, `4.738 s`）点按 `Freeze` 立即停住；解冻从头跑满 | `0` 错误、`0` 丢时、`0` 超时；`4.5 MHz / 24 cyc` 含均衡未触 `< 25` 限制 |
| **`B1_1s`** (`6.0 MHz / 24 cyc / PRI 200 μs`, `2%`) | `simulateMode = 0`, `1.60 V` | 第 1 轮 `1.024 s`、第 3 轮 `1.009 s`（名义 `1.000 s`，`5000/5000`） | 第 2 轮在 `4000/5000`（`80.0%`, `0.801 s`）点按 `Freeze` 立即停住；解冻从头跑满 | `0` 错误、`0` 丢时、`0` 超时 |
| **`B2_1s`** (`6.0 MHz / 24 cyc / PRI 82 μs`, `5%`) | `simulateMode = 0`, `1.60 V` | 第 1/2/4 轮 `1.011 s` / `1.018 s` / `1.023 s`（名义 `1.000 s`，`12200/12200`） | 第 3 轮在 `9760/12200`（`80.0%`, `0.800 s`）点按 `Freeze` 立即停住；解冻从头跑满 | `0` 错误、`0` 丢时、`0` 超时 |
| **`B3_1s`** (`6.0 MHz / 24 cyc / PRI 41 μs`, `10%`, `24.4 kHz`) | `simulateMode = 0`, `1.60 V` | 第 2 轮 `24400/24400`，`wall = 1.027 s`（名义 `1.000 s`，20 批累计 `+27 ms`） | 第 1 轮在 `14640/24400`（`60.0%`, `0.601 s`）点按 `Freeze` 立即停住；解冻从头跑满 | `0` 错误、`0` 丢时、`0` 超时；极限高频批间 `sync` 稳定 |

**阶段结论与适用边界**：
1. 全部 6 组发射参数（`4.5–6.5 MHz`、`8–24` 周期、`PRI 41–1000 μs`）的空载 `1.60 V` 真实硬件控制流、批间 `sync`、进度打印、运行中途 `Freeze` 急停与到期自动 `stop` 现已全部实证通过。
2. **`B3_1s` 实测 `TPC(1).highVoltageLimit = 35 V`（Profile 1 不因 50 Ω 占位而提前截断高压，双刃剑）**：实验室运行极限档 `B3_1s`（`10%` 占空比、`PRI = 41 μs`、`Trans.impedance = 50`）后在 MATLAB 执行 `disp(TPC(1))`，实测返回 `maxHighVoltage = 35`、`hv = 1.6000`、`inUse = 1`、`highVoltageLimit = 35`。对照 `VSX.m`（L2449–L2454）、`HelpText/TW/fluxHVlimit.pdf`、`HelpText/Trans/impedance.pdf` 与 `D00108 Rev. L`：在 `35 V / (50 + 5 Ω)` 假设下，单通道峰值电流 `~0.636 A < 2 A`、变压器磁通 `2.94 V·μs ≪ 67 V·μs`、单通道 RMS 热限 `0.4 A` 对应临界占空比 `~39.5%`（`B3` 为 `10%`），因此 `TXEventCheck` 对 Profile 1（`sysExtendBL = 0`）未按约 `10 W` 共享总电源预算提前压低 `highVoltageLimit`（严格的总电源/压降拦截主要面向 Extended Transmit / HIFU `sysExtendBL = 1`）。这意味着：一方面**不会**因未标定占位 `50 Ω` 而“软件认死理”锁死真实高阻探头的高压滑块；另一方面**软件层也不会替用户拦截 `B1–B3` 的带载超功率**，后续带载超限全靠硬件供电掉压 / `TPC error` 兜底（只护主机不护探头）。
3. **VSX 关闭收尾操作规范**：`B3_1s` 退出时曾观测到 `VSX.m` 第 `3117` 行（`Closing VSX: copyBuffers` 阶段调用 `runAcq(Control)`）弹出 `There was an error in synchronizing the sequenc...` 同步错误；关闭 VSX 窗口前应先确认命令行已输出 `[STOP]` 或在界面手动 `Freeze` 停稳，再关闭窗口。
4. 以上结果均为**未接探头空载、`1.60 V`** 条件；尚未在真实探头水耦合带载下升压至 `> 1.6 V` 乃至 `35 V`，亦未跑 `expose_60s/` 60 s 实机照射。实际 `TPC error` 阈值、单通道复阻抗、水听器声压、探头温升与材料固化效果仍为 `unknown`；推荐先实测浸水状态下的单通道复阻抗 $Z(f)$ 填入 `Trans.impedance`，再在实验室跑 `short_check/` 从 `1.6 V` 起步水耦合逐档升压监测掉压、`TPC error` 与温升，且不得假设 `35 V` 对探头或电源无过载风险。
