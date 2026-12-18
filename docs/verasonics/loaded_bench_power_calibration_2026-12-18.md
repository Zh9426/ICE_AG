# 水耦合带载 TPC 功率遥测与最高可用驱动定型实验指南（2026-12-18）

> 本指引配套 **`draft.m` v4**（[loaded_bench_draft_2026-12-17.m](../../verasonics/curing_mode/diagnostics/loaded_bench_draft_2026-12-17.m)）、只读遥测函数 [ice_read_tpc_telemetry.m](../../verasonics/curing_mode/diagnostics/ice_read_tpc_telemetry.m)、后处理诊断 [ice_dump_post_run.m](../../verasonics/curing_mode/diagnostics/ice_dump_post_run.m) 及全部 15 套台架预设（已接入发射中 `[TPC_INIT]` / `[PROGRESS] tpcPwr & busV` / `[TPC_END]` 实时采集）。
> **核心目标**：在不盲目强触故障的前提下，一次拿全**三频点电负载规律 + TPC 功率上限/母线压降曲线 + `5 s / 60 s` 长时稳定边界**，以数据支撑选定 Vantage NXT Profile 1 限制内**综合输出能力最高、可稳定复现**的打印/固化驱动工作点。

---

## 一、两条核心操作铁律

1. **小步升压（单步 $\le 5\text{–}8\text{ V}$），避开第 1 批电容充电浪涌**：
   - 依据随包排障手册 [Vantage NXT System Troubleshooting Guide.pdf](../../VantageNXT-2.3.2-p2/Documentation/Vantage%20NXT%20System%20Troubleshooting%20Guide.pdf)（D00115 Rev. D, §3 Table 2, p. 12），在 `Freeze` 暂停点调高电压后，要到恢复发射时的**第 1 个发射事件**才真正启动高压爬坡充电。2026-12-17/18 实测证实从 `1.6 V` 一把拉到 `16–25 V` 会在第 1 批（`~0.25 s`）把电容充电电流与 64 路发射功率叠加而早跳 `0x013E2000`。
   - **正确做法**：每档停在 `Freeze` 后，每次只加 **`5–8 V`**，点 `Freeze` 跑满一轮看稳态功率与母线电压，再加下一档（例如 `A1_5s`：`1.6 → 10 → 15 → 20 → 22 V`）。
2. **盯紧 `tpcPwr %` 与 `busV`，见 `85–90%` 或压降即止，不必故意撞故障**：
   - 本次脚本在每批 `[PROGRESS]` 都会实时打印 `busV` 与 `tpcPwr / Limit (%)`。一旦看到 `tpcPwr` 达到 **`85–90%`** 或 `busV` 相对设定 `hv` 出现明显掉压（Droop），即已取得完整功率定标曲线，可直接停止继续加压。
   - **保护会话规则不变**：若某一轮仍意外触发 `hardwareFault`，本 MATLAB 会话已占用 1 次故障构造机会；如需继续实验，请先关闭并重开 MATLAB 再跑 `%% 0`，避免 Vantage 2.3.2-p2 JNI `NullPointerException` 与 `libVerasonicsHal.dll` 闪退。

---

## 二、4 阶段闭环执行步骤（约 12–15 分钟拿齐定型数据）

> **上机前**：先将 U 盘 `I:\ICE_P1_bench_2026-12-17` 完整覆盖复制到实验室本地 `D:\VantageNXT-2.3.2-p2\XJD\ICE_P1_bench_2026-12-17`，在 MATLAB 打开本地目录下的 **`draft.m`**。按规程先确认探头声窗浸水排净气泡、水程 $\ge 5\text{–}10\text{ cm}$、如有热电偶贴在声窗背面（避开焦区）。

| 阶段 | `draft.m` 章节 | 预设与目标电压步进（`Freeze` 态升压） | 本步要拿的数据与放行判据 |
| :---: | --- | --- | --- |
| **Phase 0**<br>准备与基线 | `%% 0` → `%% 1` → `%% 2` | 初始化日志 → 探头自检 → B 超前测拍照 | 确认 `[HELPER]` 指向最新本地目录（含 `ice_read_tpc_telemetry`）、`connected=1`、B 超 64 通道水杯壁清晰。 |
| **Phase 1**<br>三频电负载与功率标定 | `%% 3` (`A22_5s`)<br>`%% 5` (`A24_5s`)<br>`%% 4` (`A1_5s`) | - **`A22_5s` (`6.5 MHz, 8 cyc`)**：`1.6 → 15 → 25 → 35 V`<br>- **`A24_5s` (`4.5 MHz, 24 cyc`)**：`1.6 → 4 → 5 V`（不强触跳闸）<br>- **`A1_5s` (`6.0 MHz, 24 cyc`)**：`1.6 → 10 → 15 → 20 → 22 → 25 V`（到 `85–90%` 上限停） | 1. 读出硬件锁定的 `tpcPowerLimit` (`0x33`) 与 `oemPowerLimit` (`0x31`) 原始值；<br>2. 对比 `4.5 / 6.0 / 6.5 MHz` 单位 $V^2 D$ 的 `tpcPwr` 增长斜率，确定哪个频点抽电最重（复阻抗最低）及 `A1_5s` 稳态最高电压 $V_{\text{A1,5s}}$。 |
| **Phase 2**<br>`5 s` 甜点与占空比曲线 | `%% 6` (`B1_1s`)<br>**`%% 11` (`B1_5s`)**<br>`%% 7` (`B15_1s`)<br>`%% 8` (`B2_1s`) | - **`B1_1s` (`2.06%, 1 s`)**：`1.6 → 10 → 18 → 25 → 35 V`（看 `1 s` 稳态功率与 `busV`）<br>- **`B1_5s` (`2.06%, 5 s`，核心站)**：`1.6 → 10 → 15 → 20 → 25 → 30 → 35 V`（每档跑满 `5 s`，达 `85–90%` 或 `busV` 明显下掉即停）<br>- **`B15_1s` (`3.00%`)**：`1.6 → 6 → 10 → 12 V`<br>- **`B2_1s` (`5.01%`)**：`1.6 → 5 → 7 V` | 1. 核清 `B1` 从 `1 s` 拉长到 `5 s` 后，是依然稳过 `35 V` 还是因电源热/稳态掉压而停在某电压 $V_{\text{B1,5s}}$；<br>2. 验证 `B1 / B15 / B2 / A1` 的峰值功率 $V^2 D$ 是否落到同一条 `tpcPwr` 红线，彻底拍死 `0x013E2000` 物理诱因。 |
| **Phase 3**<br>`60 s` 长时耐受与收尾 | **`%% 11A` (`B1_60s`)**<br>或 `%% 11B` (`A1_60s`)<br>或 `%% 11C` (`B2_60s`)<br>→ `%% 12` → `%% 13` | - 选 Phase 2 中 $V_{\text{safe,5s}}^2 \cdot D$ 最高的档位（优先 `B1_60s`，若 `B1_5s` 天花板受限则对照 `A1_60s`）：<br>- 取对应 `5 s` 稳过天花板的 **`85–90%` 电压**，小步升压跑满 **`60 s`**（紧盯 `tpcPwr %`、`busV` 与 `tempRaw` 温升漂移，探头或水温异常随时 `Freeze` 急停）；<br>- 最后跑 `%% 12` B 超后测拍照、`%% 13` `diary off`。 | 1. 验证最终选定参数在 **`60 s` 连续照射**下零掉压、零 `TPC error`、功率与板载温度达到热稳态；<br>2. 确认实验后 64 通道 B 超图像与实验前一致无损。 |

---

## 三、命令行遥测字段速读说明

每次实机（`simulateMode = 0`）运行后，日志会自动输出四类遥测行：

- **`[TPC_INIT]`**：开机待机基线（约 `1.5 V`），记录 `tpcPowerLimit` 与 `oemPowerLimit` 上限值，以及起始板载温度 `tempRaw(sepic,sub)`。
- **`[PROGRESS] ... | busV=... V | tpcPwr=X/Lim (P%) | oemPwr=... | txV=... | replI=...`**：发射期间每批实时抓数：
  - **如何区分“功率超限” vs “母线掉压”**：
    - 若随电压升高，`tpcPwr` 线性正比于 $V^2 D$ 逼近 **`100%`** 而 `busV` 始终紧贴滑块设定值 `hv` → `0x013E2000` 主因是 **TPC/OEM 硬件平均功率超限**；
    - 若 `tpcPwr` 百分比还不高，但 `busV` 明显低于滑块 `hv`（例如设 `25 V` 时 `busV` 逐批掉到 `21 V`）且 `replI` 飙升 → 主因是 **TxBus 母线掉压 / 补电跟不上**。
  - **注意原始寄存器刻度**：`tpcPwr`、`oemPwr`、`txV`、`replI`、`tempRaw` 均输出**未经标定的 FPGA 原始整数寄存器值**（`busV` 为 HAL `PowerController.filteredBusVoltageValue()` 返回的真实伏特数，`0.025 V/LSB`）。比例关系（如 `tpcPwr / tpcPowerLimit` 百分比及不同频率间的斜率比）可直接定量使用；绝对瓦特换算须先结合实测对比核定，不得直接把原始整数当瓦数或摄氏度。
- **`[TPC_END]` & `[TPC_PEAK]`**：整轮运行期间记录到的 `busV` 最小值/最大值、峰值 `tpcPwr/oemPwr` 占比及起止温度漂移。
- **`[TPC_REG]`**：退出后完整寄存器快照（含 `status`、`profCtrl`、`err(cause,exp,mux)`），即使故障静默退出也会留下 `0x0E` 与 `0x3E` 锁存状态。

---

## 四、如何据此拍板“限制内的最高打印能力驱动”

回收本次日志后，我们将按以下定量口径比较所有候选工况，选出最终锁定驱动：

1. **硬件安全窗口（必须同时满足）**：
   - 在 **`60 s`** 连续发射中，无 `hardwareFault`、无 `busV` 持续下坠；
   - `maxTpcPwr / tpcPwrLim` 与 `maxOemPwr / oemPwrLim` 留有安全余量（建议 **`<= 85%`**，且从 `1.6 V` 起步或分两步加载均不触发第 1 批浪涌）；
   - `tempRaw(sepic,sub)` 与实验前后 B 超图像稳定、探头未出现异常发热。
2. **打印/固化驱动能力最大化指标**：
   - **稳态时间平均输出指标**：在安全窗口内最大化 $P_{\text{elec,avg}} \propto V_{\text{safe,60s}}^2 \cdot D$（或直接使用实测 `tpcPwrRaw` 的相对功率），代表 60 s 内的总声能/热/辐射力平均输出上限；
   - **峰值声压输出指标**：在同时满足功率上限时，比较有效峰值电压 $V_{\text{safe,60s}}$（例如若 `A1` 在较低占空比下允许更高电压，而 `B1` 在中等电压下提供更高平均功率，则由二者包络确定最优折中点 $(f^*, \text{cycles}^*, \text{PRI}^*, V_{\text{safe,60s}}^*)$）。
3. **科学边界声明**：
   - 本台架测试完成的是 **Vantage NXT Profile 1（`sysExtendBL = 0`, `<25` 周期）电气供电包络与 64 通道硬件稳定性定型**。
   - 本机 `F:/xwechat_files/wxid_quwpem6vchzg22_3c29/msg/file/2026-10/` 手册路径不可访问，相关寄存器与排障依据基于随包 `VantageNXT-2.3.2-p2/Documentation/`（`D00115 Rev. D`、`HelpText/TPC.pdf`）及 `System/` 二进制；
   - 电气发射达标**不直接等于**水听器实测声压（MPa）、热电偶温升或树脂成功固化，最终印刷/固化能力还须在后续水听器标定、测温与单体固化实验中验证（当前均为 `unknown`）。
