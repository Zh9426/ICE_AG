# 2026-12-17 首轮规范水耦合带载实测归档与崩溃分析

## 一、来源与实验环境

- **实验室主机与软件**：`D:\VantageNXT-2.3.2-p2`，MATLAB R2024a（`24.1.0.2537033`），Windows 10 企业/工作站版，`VDAS = 1`，`simulateMode = 0`（真实硬件），探头声窗浸水。
- **探头检测输出**（Session 1 [loaded_bench_formal_20261217_112241.txt](loaded_bench_formal_20261217_112241.txt#L1-L22)）：
  - `[PROBE] Connector 1 | connected=1 | selected=0 | probeId=0 (0x0) | name=InvalidProbeID`（硬件在位检测为 `1`，无有效 EEPROM ID，脚本以 `Trans.id = -1` 忽略继续运行）。
  - 原版成像对照组 `SetUpP9_4TSICE_FlashAngles` 跑通（`runAcq frame rate Hz = 15.12`，`Overall software frame rate Hz = 14.09`）。
- **归档文件**（均逐字节复制自实验室桌面原件）：
  1. **上午场**：[loaded_bench_formal_20261217_112241.txt](loaded_bench_formal_20261217_112241.txt)（Session 1，807 行）、[loaded_bench_formal_20261217_113626.txt](loaded_bench_formal_20261217_113626.txt)（Session 2，91 行）、[matlab_crash_dump_4640-1_20261217_113820.txt](matlab_crash_dump_4640-1_20261217_113820.txt)（`2026-12-17 11:38:20 +0800`）。
  2. **下午场（使用新版 `ice_dump_post_run.m` v2；两场间主机曾断电，且 B 超前测正常、可明显看到矿泉水瓶壁）**：
     - [loaded_bench_formal_20261217_170829.txt](loaded_bench_formal_20261217_170829.txt)（Session 3，973 行）：覆盖 `ice_check_probe`、`FlashAngles`、`[LOG_SCAN]`、`A22_5s`、`A1_5s`、`A24_5s`、`B1_1s`、`B15_1s`、`B2_1s`（至 `17:17:16` 崩溃前）。
     - [loaded_bench_formal_20261217_172102.txt](loaded_bench_formal_20261217_172102.txt)（Session 4，146 行）：重启后测试 `B25_1s`（两轮）及 `B3_1s`（`7.00 V` 触发 `hwFault=1` 同步退出，随后 `17:21:39` 崩溃）。
     - [matlab_crash_dump_1016-1_20261217_171716.txt](matlab_crash_dump_1016-1_20261217_171716.txt)（`2026-12-17 17:17:16 +0800`，Session 3 崩溃转储）。
     - [matlab_crash_dump_9744-1_20261217_172139.txt](matlab_crash_dump_9744-1_20261217_172139.txt)（`2026-12-17 17:21:39 +0800`，Session 4 崩溃转储）。

---

## 二、全 8 套 `short_check` 预设上午 vs 下午实测对比汇总

> 注：本表所有通过/退出行为仅反映主机能否完成目标时长序列（`endReached=1` vs `vsExit=1, endReached=0`），**不代表声输出、温升或固化安全阈值已标定**。两场之间主机曾断电重启，下午现场 B 超前测显示正常、可明显看到矿泉水瓶壁。

| 预设 ID | 频率 / 周期 / PRI / 占空比 | 目标时长 | 上午实测（`11:22–11:36`） | 下午实测（`17:08–17:21`） | 下午退出批次数 & 关键备注 |
| --- | --- | :---: | --- | --- | --- |
| `A22_5s` | `6.5 MHz / 8 cyc / 1000 μs / ~0.13%` | `5 s` | **`35.00 V` 通过**（`5.006 s`） | **`35.00 V` 通过**（`4.996 s`） | `faultCondition=none, numFaults=0` |
| `A1_5s` | `6.0 MHz / 24 cyc / 590 μs / ~0.70%` | `5 s` | `15 V` 过，`16/20 V` 退 | **`5–7 V` 过，`6/8/10 V` 退** | 下午三次退出均在 **`batches=14–15`**（`~3.5–3.8 s`） |
| `A24_5s` | `4.5 MHz / 24 cyc / 1000 μs / ~0.54%` | `5 s` | `6 V` 过，`7/10 V` 退 | **`5 V` 过，`6/10 V` 退** | `10 V (b2)`、`6 V (b10 / b4)`；门限低于上午 |
| `B1_1s` | `6.0 MHz / 24 cyc / 200 μs / ~2.06%` | `1 s` | **`35.00 V` 通过**（`1.014 s`） | **`16.00 V` 通过，两次于 `17 V` 退** | 两轮均为 `16 V` 过、`17 V (b3)` 退（上午为 `35 V`） |
| `B15_1s` | `6.0 MHz / 24 cyc / 137 μs / ~3.00%` | `1 s` | `10 V` 过，`11/15 V` 退 | **`12.00 V` 通过，`13/15 V` 退** | `15 V (b6)`、`13 V (b8)` |
| `B2_1s` | `6.0 MHz / 24 cyc / 82 μs / ~5.01%` | `1 s` | *(未跑；`diag_log4` `5 V` 过 / `10 V` 退)* | **`7.00 V` 过（一轮曾过 `8 V`），`8/10 V` 退** | `10 V (b1)`、`8 V (b1)` 两轮 |
| `B25_1s` | `6.0 MHz / 24 cyc / 55 μs / ~7.48%` | `1 s` | `6 V` 过，`10 V` 退 | **`6.00 V` 通过，两次于 `7 V` 退** | 两轮均为 `6 V` 过、`7 V (b2)` 退 |
| `B3_1s` | `6.0 MHz / 24 cyc / 41 μs / ~10.02%` | `1 s` | *(未跑；`diag_log4` `5 V` 过 / `10 V` 退)* | **`6.00 V` 通过，`7.00 V` 退** | **`hwFault=1, batches=0`**（同步异常） |

---

## 三、已实锤诊断结论与剩余疑点

1. **所有提前退出 100% 为真实硬件故障（`hardwareFault`）**：
   - 下午每一起提前退出均打印 `[FAULT_COND] faultCondition=hardwareFault | isNone=0`、`[FAULT] numFaults=1`、`[POST_PROBE] conn1 connected=1 | selected=0 | probeId=0 (0x0)`（退出后探头硬件在位检测未断），`B3_1s @ 7 V` 同时出现 `hwFault=1`。
2. **`com.vsv.hal.Fault` 方法名差异定位（从 `verasonics-hal.jar` 字节码验证）**：
   - 下午日志每次会话的**第 1 次故障**均成功返回 `com.vsv.hal.Fault` 对象，报错 `未定义与 'com.vsv.hal.Fault' 类型的输入参数相对应的函数 'faultReport'`；而同会话第 2 次及后续调用 `Faults.getFirstFault()` 则在 JNI `com.vsv.hal.Fault.<init>` 触发 `java.lang.NullPointerException`。
   - 核查随包 `verasonics-hal.jar` 中 `com/vsv/hal/Fault.class` 与 `VantageFaults.class` 字节码确认：`com.vsv.hal.Fault` 的真实公开方法为 **`id()`**（返回 `com.vsv.hal.FaultId`，直接标明 `tpc` / `shi` / `bkp` / `acq1..8` / `watchdog` 等板卡）和 **`getReports()`**，而非 `VSX.m:1876` 中的旧属性名 `.faultReport`。新版 `ice_dump_post_run.m` 已改用 `id()` + `getReports()` 并补充 `Vantage.faults()` 与 `PowerController` 总线电压读数。
3. **下午连续崩溃栈仍完全一致**：
   - [matlab_crash_dump_1016-1_20261217_171716.txt](matlab_crash_dump_1016-1_20261217_171716.txt) 与 [matlab_crash_dump_9744-1_20261217_172139.txt](matlab_crash_dump_9744-1_20261217_172139.txt) 均死在 `libVerasonicsHal.dll+01930088`（`VantageHelper::ascBar0, RAX=0`），调用链同为 `InterruptHandlerGen4::interruptWorkerThread -> VantageState::reset -> ShiBoard::updateConnectedProbes -> getShiScanheadStatus`。
4. **核心待破疑点（早晚跌落 + 5 秒时间累积效应）**：
   - 下午 B 组 5 档（`1 s`）单调递减、高度可重复（`B1 16/17 V -> B15 12/13 V -> B2 7/8 V -> B25 6/7 V -> B3 6/7 V`），但 `B1_1s` 从上午（及前几天）的 `35 V` 跌到下午 `17 V`，`A1_5s`（`0.70%`, `5 s`）在下午反复于 **第 14–15 批（~3.5–3.8 s）** 报 `6–10 V` 故障，明显低于几分钟后功率高 12 倍的 `B1_1s @ 16 V`。在确认 B 超正常且断过电的前提下，必须用新修 `id()` + `getReports()` 抓一次首次故障原文以区分故障源板卡。

---

## 四、当前限制与下一步

- 真实 `FaultId` 与故障原文（`getReports()`）、早晚门限跌落原因、单通道复阻抗 $Z(f)$、实际声压与温升/固化阈值仍为 `unknown`；须对 Vantage 与主机断电冷重启后，新开 MATLAB 只测 **1 次** 典型故障档（如 `A1_5s @ 10 V` 或 `B25_1s @ 7 V`）即刻抓取 `[FAULT_FIRST]`。
