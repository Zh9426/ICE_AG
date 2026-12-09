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
