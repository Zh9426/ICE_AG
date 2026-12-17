# 2026-12-17 首轮规范水耦合带载实测归档与崩溃分析

## 一、来源与实验环境

- **实验室主机与软件**：`D:\VantageNXT-2.3.2-p2`，MATLAB R2024a（`24.1.0.2537033`），Windows 10 企业/工作站版，`VDAS = 1`，`simulateMode = 0`（真实硬件），探头声窗浸水。
- **探头检测输出**（Session 1 [loaded_bench_formal_20261217_112241.txt](loaded_bench_formal_20261217_112241.txt#L1-L22)）：
  - `[PROBE] Connector 1 | connected=1 | selected=0 | probeId=0 (0x0) | name=InvalidProbeID`（硬件在位检测为 `1`，无有效 EEPROM ID，脚本以 `Trans.id = -1` 忽略继续运行）。
  - 原版成像对照组 `SetUpP9_4TSICE_FlashAngles` 跑通（`runAcq frame rate Hz = 15.12`，`Overall software frame rate Hz = 14.09`）。
- **归档文件**（均逐字节复制自实验室桌面原件）：
  1. [loaded_bench_formal_20261217_112241.txt](loaded_bench_formal_20261217_112241.txt)（Session 1，807 行）：`ice_check_probe`、`FlashAngles`、`A22_5s`、`A1_5s`、`A24_5s`、`B1_1s`、`B15_1s`、`B25_1s`（至首轮崩溃前）。
  2. [loaded_bench_formal_20261217_113626.txt](loaded_bench_formal_20261217_113626.txt)（Session 2，91 行）：崩溃重启后补测 `B25_1s`（`1.6 -> 6 -> 10 -> 1.6 V`）。
  3. [matlab_crash_dump_4640-1_20261217_113820.txt](matlab_crash_dump_4640-1_20261217_113820.txt)（70 行）：Session 2 结束后的 MATLAB 原生崩溃转储（`2026-12-17 11:38:20 +0800`）。

---

## 二、6 套台架预设实测通过 / 提前退出汇总

> 注：本表所有通过/退出行为仅反映主机能否完成目标时长序列（`endReached=1` vs `vsExit=1, endReached=0`），**不代表声输出、温升或固化安全阈值已标定**。

| 预设 ID | 频率 / 周期 / PRI | 名义有效占空比 | 目标时长 | 实测通过最高电压 | 提前退出电压及退出批次数 | 备注 |
| --- | --- | :---: | :---: | :---: | --- | --- |
| `SetUpP9_4TSICE_A22_6p5MHz_8cyc_1000us_5s` | `6.5 MHz / 8 cyc / 1000 μs` | `~0.13%` | `5 s` | **`35.00 V`**（`wall=5.006 s`, `20/20` 批） | 无 | `1.6 / 5 / 25 / 35 V` 全通过 |
| `SetUpP9_4TSICE_A1_6MHz_24cyc_590us_5s` | `6.0 MHz / 24 cyc / 590 μs` | `~0.70%` | `5 s` | **`15.00 V`**（`wall=5.027 s`, `20/20` 批） | **`16.00 V`**（`batches=1`, `0.258 s`）；**`20.00 V`**（`batches=1` / `batches=16`, `4.015 s`） | 低占空比 `5 s` 反低于 `B1_1s` |
| `SetUpP9_4TSICE_A24_4p5MHz_24cyc_1000us_5s` | `4.5 MHz / 24 cyc / 1000 μs` | `~0.54%` | `5 s` | **`6.00 V`**（`wall=5.005 s`, `20/20` 批） | **`7.00 V`**（`batches=10`, `2.495 s` / `batches=4`, `1.005 s`）；**`10.00 V`**（`batches=1` / `batches=8`） | `4.5 MHz` 退出门槛最低 |
| `SetUpP9_4TSICE_B1_6MHz_24cyc_Duty2pct_1s` | `6.0 MHz / 24 cyc / 200 μs` | `~2.06%` | `1 s` | **`35.00 V`**（`wall=1.014 s`, `5/5` 批） | 无 | `1.6→5→10→15→20→25→35 V` 全通过 |
| `SetUpP9_4TSICE_B15_6MHz_24cyc_Duty3pct_1s` | `6.0 MHz / 24 cyc / 137 μs` | `~3.00%` | `1 s` | **`10.00 V`**（`wall=1.015 s`, `10/10` 批） | **`11.00 V`**（`batches=6`, `0.616 s`）；**`15.00 V`**（`batches=8`, `0.810 s`） | 连续 1 V 步长至 10 V 全过 |
| `SetUpP9_4TSICE_B25_6MHz_24cyc_Duty7p5pct_1s` | `6.0 MHz / 24 cyc / 55 μs` | `~7.48%` | `1 s` | **`6.00 V`**（`wall=1.017 s`, `20/20` 批） | **`10.00 V`**（两轮均 `batches=1`） | 随后两次触发 MATLAB 崩溃 |

---

## 三、核心异常与根因定位

1. **物理反常（“B1 悖论”与随机批次数）**：
   - `B1_1s`（`6.0 MHz / 24 cyc / 2.06%`）连续两天稳过 `35 V`，而 `TW` 与 `TX` 完全相同、占空比反低 `3` 倍的 `A1_5s`（`0.70%`）在 `16 V` 第 1 批（`0.258 s`）退出，`B15_1s`（`3.00%`）在 `11 V` 退出，`A24_5s`（`4.5 MHz, 0.54%`）在 `7 V` 退出。
   - 同一电压下的退出批次数存在随机性（`A1 @ 20 V`：1 批 vs 16 批；`A24 @ 7 V`：10 批 vs 4 批；`A24 @ 10 V`：1 批 vs 8 批）。
2. **`VSX.m` 状态口径解释（为何 `hwFault=0 | vsExit=1`）**：
   - 核对 [VSX.m](../../VantageNXT-2.3.2-p2/System/+vsv/+vsx/VSX.m#L2604-L2609) 与 [VSX.m](../../VantageNXT-2.3.2-p2/System/+vsv/+vsx/VSX.m#L3067-L3078)：硬件异步错误事件在 `while vsExit==0` 循环顶部触发 `hwEventHandler.didErrorEventOccur()` 并直接置 `vsExit = 1`，**不经过 `catch` 块**，因此 `isHwInFaultState` 仍为 `0`。
3. **MATLAB 原生崩溃根因（HAL 空指针解引用）**：
   - [matlab_crash_dump_4640-1_20261217_113820.txt](matlab_crash_dump_4640-1_20261217_113820.txt#L36-L66) 记录 `Access violation`（`RAX = 0`）发生在 `D:\VantageNXT-2.3.2-p2\System\libVerasonicsHal.dll` 的 `VantageHelper::ascBar0`，调用链为：`InterruptHandlerGen4::interruptWorkerThread -> VantageState::reset -> ShiBoard::updateConnectedProbes -> ShiBoard::getShiScanheadStatus -> ChipMemoryFpga::peek -> VantageHelper::ascBar0`。
   - 这表明硬件中断线程触发板卡复位并读取 SHI 探头在位状态时遇到 Vantage NXT 2.3.2-p2 HAL 空指针缺陷，同时提示高压发射下的 SHI 探头检测/硬件中断可能是关键线索。
4. **`ice_dump_post_run.m` 首轮漏打印故障的原因（已修复待重测）**：
   - 原脚本第 51 行对 MATLAB 枚举 `com.verasonics.hal.hardware.FaultConditionResult` 调用了 `.toString()`，抛出异常进入 `catch`，跳过 `Faults.getFirstFault().faultReport`。已在仓库新版 [ice_dump_post_run.m](../../verasonics/curing_mode/diagnostics/ice_dump_post_run.m) 中拆分 4 个独立 `try/catch` 块（`FAULT_COND` / `FAULT_REPORT` / `HW_EVT` / `POST_PROBE`）并改用安全类型转换。

---

## 四、当前限制与未确认项

- 真实硬件故障原因（`Faults.getFirstFault().faultReport`、究竟是 SHI 连接检测 EMI 误触发还是特定频段/PRF 供电故障）、单通道复阻抗 $Z(f)$、实际声压与温升/固化阈值仍为 `unknown`，需使用修复后的 `ice_dump_post_run.m` 重测直接抓取 `[FAULT_REPORT]` 与 `[POST_PROBE]` 确认。
