# ICE 全 64 元 Profile 1 台架驱动总表（短时首测 + 60 s 照射分组）

本目录基于未修改原基线 `../SetUpP9_4TSICE_All64_HighPower_P1.m`，最初将 **6 组核心参数（基线 A1、通带内频段对比 A22 / A24、高占空比阶梯 B1 / B2 / B3）** 拆分为两个子目录（共 12 套标准驱动），并在 2026-12-17 依据水耦合带载校准需要新增 **3 套细化标定档（`B15_1s`、`B25_1s`、`B1_5s`）** 置于 `short_check/`（现共 15 套，输出各自独立的 `MatFiles/<ScriptName>.mat` 互不覆盖；带载实验命令本与首轮记录表见 [loaded_bench_protocol_2026-12-17.md](../../docs/verasonics/loaded_bench_protocol_2026-12-17.md)，2026-12-18 功率遥测与最高驱动标定规程见 [loaded_bench_power_calibration_2026-12-18.md](../../docs/verasonics/loaded_bench_power_calibration_2026-12-18.md)）：

> **2026-12-18 遥测升级**：全部 15 套预设已更新外部回调函数，在实机（`simulateMode = 0`）运行时通过只读辅助函数 [ice_read_tpc_telemetry.m](../diagnostics/ice_read_tpc_telemetry.m) 自动打印 `[TPC_INIT]`、`[PROGRESS]` 实时 `busV` / `tpcPwr` / `oemPwr` / `replI` 及 `[TPC_END]` 峰值摘要（离线 Simulator 模式保持零开销，全部物理发射参数与安全默认值 `simulateMode = 1`、`1.6 V`、`% VSX;` 不变）。

- `short_check/`：**短时首测与标定组**（A 组 `5 s`、B 组 `1 s` 及 `B1_5s` 过渡档），用于 Simulator 检查、空载时序核对、水耦合初测、临界跳闸标定与测温。
- `expose_60s/`：**60 s 照射组**（全部 `60 s` 自动 `stop`），仅在对应 `short_check/` 档位确认无 `TPC error` 且探头温升可控后启用。

> **口径与安全说明**：所有脚本均面向 TPC Profile 1（`<25` 周期、`sysExtendBL = 0`），全 64 元聚焦至 `[0, 0, 20] mm`（`assumed`），默认离线安全设置（`simulateMode = 1`、`TPC(1).hv = 1.6 V`、`VSX` 注释关闭）。`P9-4ULts` 的 `4–9 MHz` / `6.5 MHz`、`35 V` 软上限及 `50 Ω` 占位阻抗均为 `existing_code_unverified`；单通道真实复阻抗、声压、温升与固化阈值均 `unknown`。主机 `TPC error` 与硬件电流保护**仅保护主机，不保护探头**（`D00108 Rev. L` §1.4 p. 8；`D00163 Rev. L` §12.1 p. 97、p. 101）。

## 1. 短时首测与标定组（`short_check/`）

| 档位 | 脚本文件 | 频率 | 周期数 | PRI / PRF | 占空比（含均衡约） | 时长（总发数 / `loopCnt`） | 定位与备注 |
| --- | --- | ---: | ---: | --- | ---: | --- | --- |
| **A1 基线** | `short_check/SetUpP9_4TSICE_A1_6MHz_24cyc_590us_5s.m` | `6.0 MHz` | `24` | `590 μs` / `1695 Hz` | `0.70%` | `5.015 s` (`8500` / `loopCnt=19`) | 与 `../SetUpP9_4TSICE_All64_HighPower_P1.m` 发射参数一致；每 `425` 发（约 `0.25 s`）同步并打印进度 |
| **A22 频段** | `short_check/SetUpP9_4TSICE_A22_6p5MHz_8cyc_1000us_5s.m` | `6.5 MHz` | `8` | `1000 μs` / `1000 Hz` | `0.13%` | `5.000 s` (`5000` / `loopCnt=19`) | 标称中心频短脉冲对比（每 `250` 发约 `0.25 s` 打印一次） |
| **A24 频段** | `short_check/SetUpP9_4TSICE_A24_4p5MHz_24cyc_1000us_5s.m` | `4.5 MHz` | `24` | `1000 μs` / `1000 Hz` | `0.54%` | `5.000 s` (`5000` / `loopCnt=19`) | 标称通带下沿低频长脉冲对比（每 `250` 发约 `0.25 s` 打印一次） |
| **B1 阶梯 1** | `short_check/SetUpP9_4TSICE_B1_6MHz_24cyc_Duty2pct_1s.m` | `6.0 MHz` | `24` | `200 μs` / `5000 Hz` | `2.06%` | `1.000 s` (`5000` / `loopCnt=4`) | 高占空比阶梯 1（超 `50 Ω/阵元` 预算，低压起步；每 `0.20 s` 打印一次） |
| **B15 标定** | `short_check/SetUpP9_4TSICE_B15_6MHz_24cyc_Duty3pct_1s.m` | `6.0 MHz` | `24` | `137 μs` / `7.3 kHz` | `3.00%` | `1.0001 s` (`7300` / `loopCnt=9`) | `2026-12-17` 新增细化档：探明 `35 V` 下最高可用占空比天花板（每 `0.20 s` 打印一次） |
| **B2 阶梯 2** | `short_check/SetUpP9_4TSICE_B2_6MHz_24cyc_Duty5pct_1s.m` | `6.0 MHz` | `24` | `82 μs` / `12.2 kHz` | `5.01%` | `1.0004 s` (`12200` / `loopCnt=9`) | 高占空比阶梯 2（超 `50 Ω/阵元` 预算，低压起步；每 `0.20 s` 打印一次） |
| **B25 标定** | `short_check/SetUpP9_4TSICE_B25_6MHz_24cyc_Duty7p5pct_1s.m` | `6.0 MHz` | `24` | `55 μs` / `18.2 kHz` | `7.48%` | `1.0010 s` (`18200` / `loopCnt=19`) | `2026-12-17` 新增细化档：拟合 $V_{\text{trip}}(D)$ 供电规律与等效阻抗（每 `0.20 s` 打印一次） |
| **B3 阶梯 3** | `short_check/SetUpP9_4TSICE_B3_6MHz_24cyc_Duty10pct_1s.m` | `6.0 MHz` | `24` | `41 μs` / `24.4 kHz` | `10.02%` | `1.0004 s` (`24400` / `loopCnt=19`) | 高占空比阶梯 3（超 `50 Ω/阵元` 预算，低压起步；每 `0.20 s` 打印一次） |
| **B1 5s 过渡** | `short_check/SetUpP9_4TSICE_B1_6MHz_24cyc_Duty2pct_5s.m` | `6.0 MHz` | `24` | `200 μs` / `5000 Hz` | `2.06%` | `5.000 s` (`25000` / `loopCnt=24`) | `2026-12-17` 新增：仅在 `B1_1s @ 35 V` 稳定可控后做 `5 s` 电源与热稳态过渡（每 `0.20 s` 打印） |

## 2. 60 s 照射组（`expose_60s/`）

| 档位 | 脚本文件 | 频率 | 周期数 | PRI / PRF | 占空比（含均衡约） | 时长（总发数 / `loopCnt`） | 启用前提 |
| --- | --- | ---: | ---: | --- | ---: | --- | --- |
| **A1 基线 60s** | `expose_60s/SetUpP9_4TSICE_A1_6MHz_24cyc_590us_60s.m` | `6.0 MHz` | `24` | `590 μs` / `1695 Hz` | `0.70%` | `59.929 s` (`101575` / `loopCnt=238`) | 同档 `5s` 确认无 `TPC error` 且温升可控（约每 `1.0 s` 打印一次） |
| **A22 频段 60s** | `expose_60s/SetUpP9_4TSICE_A22_6p5MHz_8cyc_1000us_60s.m` | `6.5 MHz` | `8` | `1000 μs` / `1000 Hz` | `0.13%` | `60.000 s` (`60000` / `loopCnt=119`) | 同档 `5s` 确认无 `TPC error` 且温升可控（约每 `1.0 s` 打印一次） |
| **A24 频段 60s** | `expose_60s/SetUpP9_4TSICE_A24_4p5MHz_24cyc_1000us_60s.m` | `4.5 MHz` | `24` | `1000 μs` / `1000 Hz` | `0.54%` | `60.000 s` (`60000` / `loopCnt=119`) | 同档 `5s` 确认无 `TPC error` 且温升可控（约每 `1.0 s` 打印一次） |
| **B1 阶梯 1 60s** | `expose_60s/SetUpP9_4TSICE_B1_6MHz_24cyc_Duty2pct_60s.m` | `6.0 MHz` | `24` | `200 μs` / `5000 Hz` | `2.06%` | `60.000 s` (`300000` / `loopCnt=299`) | 同档 `1s` 确认不掉压且水耦合测温可控（约每 `1.0 s` 打印一次） |
| **B2 阶梯 2 60s** | `expose_60s/SetUpP9_4TSICE_B2_6MHz_24cyc_Duty5pct_60s.m` | `6.0 MHz` | `24` | `82 μs` / `12.2 kHz` | `5.01%` | `60.024 s` (`732000` / `loopCnt=599`) | 同档 `1s` 确认不掉压且水耦合测温可控（约每 `1.0 s` 打印一次） |
| **B3 阶梯 3 60s** | `expose_60s/SetUpP9_4TSICE_B3_6MHz_24cyc_Duty10pct_60s.m` | `6.0 MHz` | `24` | `41 μs` / `24.4 kHz` | `10.02%` | `60.024 s` (`1464000` / `loopCnt=1199`) | 同档 `1s` 确认不掉压且水耦合测温可控（约每 `1.0 s` 打印一次） |

> **2026-12-10 同步升级（来自 D7 空载实机验证）**：全部 12 套脚本已回合 `D7` 验证通过的 **`sync + returnToMatlab + EF` 实时脉冲数进度报告**架构（批末 TX 设 `seqControl = 0`、独立 `sync`、`returnToMatlab` 与 `Process('External','srcbuffer','none')` 回调），在无 B 超画面时于 MATLAB 命令行实时输出 `[START]` / `[PROGRESS] pulses=.../% (wall=... s | nominal=... s | hv=...)` / `[END]` / `[STOP]`（轨迹存入 `icePresetState`），并保证运行中途点击 `Freeze` 可在 1 批内（`<0.5 s`）立即急停。所有物理发射参数与安全默认值（`simulateMode = 1`、`1.6 V` 起步、`35 V` 软上限）保持不变。

## 3. 上机操作顺序与当前状态（2026-12-10 更新）

> **当前阶段提示**：`D1–D5`（Simulator）、`D6–D7`（`1.60 V` 空载实机）以及已回合进度架构的 `short_check/` 6 组波形（`A1` 等效 `D7`；`A22 / A24 / B1 / B2 / B3` 在 `simulateMode = 0`、`1.60 V` 空载实机实测，含 `41 μs` PRI 极限 `B3`）均已通过验证：`0` 错误、`0` `missed timeToNextAcq`、`0` `sync` 超时，且中途 `Freeze` 急停与到期自动 `stop` 均响应可靠（归档见 [../../docs/verasonics/bench_simulator_test_2026-12-09.md](../../docs/verasonics/bench_simulator_test_2026-12-09.md) §9）。
>
> **跨电脑安全说明**：仓库内全部 12 套 `.m` 脚本默认仍保持 `simulateMode = 1`、`TPC(1).hv = 1.6 V`、`VSX` 注释关闭，且**刻意未写入 `fakeScanhead`**（`D6`/`D7` 才有 `fakeScanhead = 1` 并锁定 `1.6 V` 上限），以便后续带载实验可在 VSX 中逐步升压。若在实验室本机副本直接把 `simulateMode` 改为 `0`，运行后会立刻进入真实硬件发射（`1.60 V` 起步、`35 V` 软上限），请确保探头已规范水耦合或确认空载安全后再解冻。

1. **离线 / 空载复核（已完成首轮）**：在激活的 Vantage NXT MATLAB 中运行 `short_check/`（Simulator 默认 `simulateMode = 1`；空载实机须确认未接探头并由脚本/命令行双锁 `fakeScanhead = 1` 与 `TPC(1).hv = maxHighVoltage = 1.6 V`），确认 `[END]`/`[STOP]` 与中途 `Freeze` 响应正常。
2. **接水耦合探头走 `short_check/` 升压（下一阶段）**：务必保证探头完整浸入脱气水并持续测温、**不要设 `fakeScanhead = 1`**（有条件时优先实测浸水单通道复阻抗 $Z(f)$ 填入 `Trans.impedance`），按 `A22 → A1 → A24 → B1 → B2 → B3` 顺序，每档从 `1.6 V` 起步手动逐档推高 `TPC(1).hv`。**重要警示**：实测 `B3_1s`（`10%` 占空比）在 Profile 1 下 `TPC(1).highVoltageLimit` 仍为 `35 V`，说明 `TXEventCheck` **不会替用户按 ~10 W 总功率提前限压**；`B1–B3` 超出 `50 Ω/阵元` 假设下 Profile 1 预算，尤须保守升压，全靠人工紧盯命令行 `hv=` 是否掉压、是否报 `TPC error` 及探头头端温升。
3. **启用 `expose_60s/` 正式照射**：仅对已在 `short_check/` 目标电压验证稳定、无 `TPC error` 且温升可控的档位，切换至对应 `60s` 脚本执行（约每 `1.0 s` 刷新一次进度）。发射过程中严禁直接按主机前面板电源键硬关机（`D00107 Rev. L` §2.7 p. 11），急停请点击 VSX `Freeze`（`< 0.5 s` 内停发）；每次关闭 VSX 窗口前请先确认已打印 `[STOP]` 或处于 `Freeze` 停稳态，避免 `VSX.m:3117` 收尾同步报错。
