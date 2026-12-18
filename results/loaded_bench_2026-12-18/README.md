# 2026-12-18 水耦合带载直达复测归档与 TPC 故障解码

## 一、来源与实验环境

- **实验室主机与软件**：`D:\VantageNXT-2.3.2-p2`，`VDAS = 1`，`simulateMode = 0`（真实硬件），`benchRoot = D:\VantageNXT-2.3.2-p2\XJD\ICE_P1_bench_2026-12-17`，`ice_dump_post_run.m` v3（`Fault.id()` / `getReports()` + `PowerController` 总线电压转储）。本次共 3 轮独立会话，**全程 0 次 MATLAB 崩溃**。
- **归档文件**（均逐字节复制自 `I:\loaded_bench_formal_20261218_*.txt`）：
  1. **Session 1（冷机复测 `B1_1s` + 探头自检 + B 超前测）**：[loaded_bench_formal_20261218_162836.txt](loaded_bench_formal_20261218_162836.txt)（76 行）：
     - 探头自检：`[PROBE] Connector 1 | connected=1 | selected=0 | probeId=0 (0x0) | name=InvalidProbeID`（`Trans.id = -1` 忽略继续运行）。
     - 前测 B 超对照（`SetUpP9_4TSICE_FlashAngles`）：正常跑通（`runAcq frame rate Hz = 14.66`，`Overall software frame rate Hz = 14.73`）。
     - `B1_1s`（`SetUpP9_4TSICE_B1_6MHz_24cyc_Duty2pct_1s`）：`1.60 V`、`16.00 V`、`25.00 V`、**`35.00 V` 全部通过**（`5000/5000` 发，`wall = 1.018 / 1.021 / 1.011 / 1.018 s`），确认冷重启后恢复至 `35 V` 水平（未停在 12-17 下午的 `17 V` 阈值）。
     - 退出后诊断：`hwFault=0 | vsExit=1 | endReached=1 | batches=5 | faultCondition=none | isNone=1 | numFaults=0 | isVoltageOff=0 | filteredBusV=1.48 V | conn1 connected=1`。
  2. **Session 2（`A1_5s` 直达升压与首条真实硬件故障抓取）**：[loaded_bench_formal_20261218_163309.txt](loaded_bench_formal_20261218_163309.txt)（101 行）：
     - `A1_5s`（`SetUpP9_4TSICE_A1_6MHz_24cyc_590us_5s`，`PRI = 590 us`，目标 `8500` 发 = `5.015 s`）：`1.60 V`（`5.024 s`）、`10.00 V`（`5.028 s`，event #4 slew `369 us`）、**`20.00 V` 通过**（`5.016 s`，slew `530 us`，高于 12-17 上午 `15/16 V` 与下午 `5–7/6–10 V`）。
     - **`25.00 V` 于 Batch 1 后退出**（`425/8500` 发，`wall = 0.254 s`，slew `223 us`，`hwFault=0 | vsExit=1 | endReached=0 | batches=1`）。
     - 首次抓获真实故障原文：`[FAULT_COND] faultCondition=hardwareFault | isNone=0`，`[FAULT] numFaults=1`，**`[FAULT_FIRST] id=tpc | reports=Bus Error bits: 0x013E2000 |`**，`[FAULT_VF] hasFaults=1 | numFaults=1 | numCached=1`（`FAULT_LAST` / `FAULT_IDX_0` 一致），`[TPC_BUS] isVoltageOff=0 | filteredBusV=1.48 V`，`[HW_EVT] errOccurred=0 | numErr=0`，`[POST_PROBE] conn1 connected=1 | selected=0 | probeId=0 (0x0)`。
  3. **Session 3（新开 MATLAB 复核 `B25_1s` 故障源）**：[loaded_bench_formal_20261218_163636.txt](loaded_bench_formal_20261218_163636.txt)（44 行）：
     - `B25_1s`（`SetUpP9_4TSICE_B25_6MHz_24cyc_Duty7p5pct_1s`，`PRI = 55 us`，目标 `18200` 发 = `1.001 s`）：`1.60 V`（`1.017 s`）、**`8.00 V` 通过**（`1.146 s`，event #4 slew `747 us`，首 4 批块 `0.337 s` 含高压爬坡延迟，高于 12-17 `6/7 V`）。
     - **`9.00 V` 于 Batch 0 同步触发退出**（`hwFault=1 | vsExit=1 | endReached=0 | batches=0`）。
     - 第二次抓获真实故障原文（与 `A1_5s` 完全一致）：`[FAULT_COND] faultCondition=hardwareFault | isNone=0`，`[FAULT] numFaults=1`，**`[FAULT_FIRST] id=tpc | reports=Bus Error bits: 0x013E2000 |`**，`[TPC_BUS] isVoltageOff=0 | filteredBusV=1.50 V`，`[HW_EVT] errOccurred=0 | numErr=0`，`[POST_PROBE] conn1 connected=1 | selected=0 | probeId=0 (0x0)`。

---

## 二、12-17 上午 / 下午 vs 12-18 复测对比（`B1_1s` / `A1_5s` / `B25_1s`）

> 注：本表“通过/退出”仅反映主机是否触发 `hardwareFault` 提前退出，**不代表声输出、温升或固化安全阈值已标定**。

| 预设 ID | 参数（频率 / 周期 / PRI / 占空比 / 时长） | 2026-12-17 上午 | 2026-12-17 下午 | 2026-12-18 复测（冷机后） | 2026-12-18 故障源与退出点 |
| --- | --- | --- | --- | --- | --- |
| `B1_1s` | `6.0 MHz / 24 cyc / 200 us / ~2.06% / 1.000 s` | **`35.00 V` 通过** | `16 V` 过 / `17 V (b3)` 退 | **`35.00 V` 通过**（`1.018 s`） | `faultCondition=none, numFaults=0` |
| `A1_5s` | `6.0 MHz / 24 cyc / 590 us / ~0.70% / 5.015 s` | `15 V` 过 / `16, 20 V` 退 | `5–7 V` 过 / `6, 8, 10 V (b14–15)` 退 | **`20.00 V` 通过** / **`25.00 V` 退** | `id=tpc \| Bus Error bits: 0x013E2000`（`batches=1, wall=0.254 s`） |
| `B25_1s` | `6.0 MHz / 24 cyc / 55 us / ~7.48% / 1.001 s` | `6 V` 过 / `10 V (b1)` 退 | `6 V` 过 / `7 V (b2)` 退 | **`8.00 V` 通过** / **`9.00 V` 退** | `id=tpc \| Bus Error bits: 0x013E2000`（`hwFault=1, batches=0`） |

---

## 三、HAL 故障解码（`id=tpc | Bus Error bits: 0x013E2000`）

基于随包 `VantageNXT-2.3.2-p2/System/libVerasonicsHal.dll` 与 `VantageNXT-2.3.2-p2/System/verasonics-hal.jar`（`com/vsv/hal/TpcReg.class`）反汇编与常量池核查：

1. **故障板卡 100% 实锤为 TPC（Transmit Power Controller）**：
   - 低占空比 5 秒档 `A1_5s @ 25 V` 与高占空比 1 秒档 `B25_1s @ 9 V` 均报 `id=tpc` 与完全相同的 `Bus Error bits: 0x013E2000`，彻底排除 `shi`（探头连接器 EMI 误检测）、`acq1..4`、`bkp` 或 `watchdog` 故障。
2. **`TpcReg.errorCause (0x0E)` 位域排除（仅 bit 13 置位）**：
   - `vsv::hal::TpcBrdFaultHandler::handleFault`（`libVerasonicsHal.dll` RVA `0x1c2820..0x1c2da0`）读取 `TpcReg.errorCause (0x0E)` 并检查 14 个标志位（bit 0–7、bit 9–12、bit 13、bit 15）。
   - 因为输出中**只有** `Bus Error bits: 0x013E2000` 而未打印其他 13 项错误字符串，可确证 `errorCause (0x0E)` 中**仅 bit 13（`0x2000`）被置位**，明确排除了以下 13 类已知故障位：
     - `ERROR_TXBUS_ADC_MASK` (`0x0001`, bit 0)
     - `ERROR_TEMP_HIGH_MASK` (`0x0002`, bit 1)
     - `ERROR_REPLENISH_STAGE_MASK` (`0x0004`, bit 2)
     - `ERROR_SYSTEM_12_VOLTS_LOW_MASK` (`0x0008`, bit 3)
     - `ERROR_TXBUS_SEPIC_VOLTS_HIGH_MASK` (`0x0010`, bit 4)
     - `ERROR_HVMUX_TO_TXBUS_DELTA_MASK` (`0x0020`, bit 5)
     - `ERROR_EXCESSIVE_TXBUS_RAMP_DURATION_MASK` (`0x0040`, bit 6)
     - `ERROR_TXBUS_CABLE_NOT_CONNECTED_MASK` (`0x0080`, bit 7)
     - `ERROR_HVMUX_BIAS_MASK` (`0x0200`, bit 9)
     - `ERROR_TXBUS_10_VOLT_RAIL_COLLAPSED_MASK` (`0x0400`, bit 10)
     - `ERROR_PROFILE_5_CAP_VOLTS_HIGH_MASK` (`0x0800`, bit 11)
     - `ERROR_PROFILE_OVER_LIMIT_MASK` (`0x1000`, bit 12)
     - `ERROR_TEST_FAULT_MASK` (`0x8000`, bit 15)
3. **`0x013E2000` 字节格式与 `TpcReg.errorExpansion (0x3E)` 解码**：
   - 当 `errorCause (0x0E)` bit 13 置位时，`handleFault` 调用 `addExtraErrorBits(chipMem, 0x3E, "Bus Error bits", fault)`（RVA `0x1c25c0`），对寄存器 `0x3E`（`TpcReg.errorExpansion`）执行 `ChipMemoryFpga::peek(0x3E)` 并将原始 32 位通信返回字按 `"%s: 0x%08X"` 格式化。
   - 对照 `PowerController::getFilteredBusVoltageValue`（RVA `0x1049f0` 对 `peek(0x08)` 取低 12 位掩码 `0x0FFF`），`0x013E2000` 为 TPC 通信端口读回帧字：`0x01` 为读响应帧头字节，`0x3E` 回显寄存器地址 `0x3E`（`TpcReg.errorExpansion`），**低 16 位 `0x2000`（bit 13）才是 `errorExpansion` 寄存器的真实错误位**。
   - 随包 `libVerasonicsHal.dll`、`verasonics-hal.jar` 与随包文档（包括 `D00115 Rev. D`、`HelpText/TPC.pdf`）均**未定义 `TpcReg.errorExpansion (0x3E)` 各 bit 的可读硬件子电路名称**，因此 `0x3E` bit 13（`0x2000`）的具体物理子项名称仍为 **`unknown`**（无法从当前随包静态资料中确认）。
4. **`[HW_EVT] errOccurred=0` 与 `[TPC_BUS] filteredBusV=1.48–1.50 V` 的解释**：
   - `TpcBrdFaultHandler::generateEvents`（RVA `0x1c2190..0x1c25a0`）仅针对上述 13 个具名位发布 `TpcFaultChangeEventState` 事件，未为 bit 13 生成硬件事件，因此出现 `faultCondition=hardwareFault` 同时 `[HW_EVT] errOccurred=0 | numErr=0`。
   - `B1_1s @ 35 V` 正常通过后与 `A1_5s` / `B25_1s` 故障退出后的 `[TPC_BUS]` 读数几乎相同（`isVoltageOff=0 | filteredBusV=1.48–1.50 V`），反映 `VSX` 退出关闭流程将高压回落到最低待机电平（~1.5 V），并非故障瞬间母线塌陷的锁存快照。

---

## 四、当前限制与可选下一步

- **本机资料限制**：`F:/xwechat_files/wxid_quwpem6vchzg22_3c29/msg/file/2026-10/` 在本机不可访问，以上硬件/寄存器依据来自随包 `VantageNXT-2.3.2-p2/System/` 二进制及 `VantageNXT-2.3.2-p2/Documentation/`（含 `Vantage NXT System Troubleshooting Guide.pdf` D00115 Rev. D 与 `HelpText/TPC.pdf`）。
- **尚未明确的问题（`unknown`）**：
  1. `TpcReg.errorExpansion (0x3E)` bit 13（`0x2000`）的官方硬件定义；
  2. 为何 `B1_1s`（`5 kHz`, `2.06%`, `35 V`）冷机后可通过 `1 s`，而占空比更低的 `A1_5s`（`1.69 kHz`, `0.70%`）在 `25 V` 于 Batch 1 触发同款 `0x013E2000`，以及同一套参数在跨时段/冷热机下阈值发生漂移（`B1`: `17 -> 35 V`、`A1`: `6–10 -> 16 -> 25 V`、`B25`: `7 -> 9 V`）；
  3. 探头真实单通道复阻抗 $Z(f)$、实际声压输出、探头温升与固化阈值。
- **后续可选推进方向**：
  - **方向 A（板载遥测采集 + 热态对照实验）**：在 `ice_dump_post_run.m` 中补充通过 `com.vsv.hal.TpcReg` 枚举读取 TPC 遥测寄存器（`tpcStatus`、`errorCause`、`errorExpansion`、`tpcPowerMonitor`、`tpcPowerLimit`、`txBusSepicTemp`、`txSubstrateTempGen4`、`txBusReplenishStageCurrent` 等），并对照测试 `B1_5s` 与冷/热机连续发射下的 `B1_1s` 门限变化，以区分“累积时长/温升触发”还是“特定 PRIs/峰值脉冲耦合触发”。
  - **方向 B（厂商诊断包核实 `0x3E` bit 13）**：按 `D00115 Rev. D` §2（pp. 8–10）在实验室采集 `Version X`、`systemInfo` 与 Verbose `SST` 日志，向 Verasonics 技术支持核实 `TpcReg.errorExpansion (0x3E)` bit 13 (`0x2000`) 的确切硬件含义。
