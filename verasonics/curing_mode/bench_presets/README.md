# ICE 全 64 元 Profile 1 台架驱动总表（短时首测 + 60 s 照射分组）

本目录基于未修改原基线 `../SetUpP9_4TSICE_All64_HighPower_P1.m`，将 **6 组核心参数（基线 A1、通带内频段对比 A22 / A24、高占空比阶梯 B1 / B2 / B3）** 拆分为两个子目录，共 **12 套独立脚本**，可直接按名调用，输出各自独立的 `MatFiles/<ScriptName>.mat` 互不覆盖：

- `short_check/`：**短时首测组**（A 组 `5 s`、B 组 `1 s`），用于 Simulator 检查、空载时序核对、水耦合初测与测温。
- `expose_60s/`：**60 s 照射组**（全部 `60 s` 自动 `stop`），仅在对应 `short_check/` 档位确认无 `TPC error` 且探头温升可控后启用。

> **口径与安全说明**：所有脚本均面向 TPC Profile 1（`<25` 周期、`sysExtendBL = 0`），全 64 元聚焦至 `[0, 0, 20] mm`（`assumed`），默认离线安全设置（`simulateMode = 1`、`TPC(1).hv = 1.6 V`、`VSX` 注释关闭）。`P9-4ULts` 的 `4–9 MHz` / `6.5 MHz`、`35 V` 软上限及 `50 Ω` 占位阻抗均为 `existing_code_unverified`；单通道真实复阻抗、声压、温升与固化阈值均 `unknown`。主机 `TPC error` 与硬件电流保护**仅保护主机，不保护探头**（`D00108 Rev. L` §1.4 p. 8；`D00163 Rev. L` §12.1 p. 97、p. 101）。

## 1. 短时首测组（`short_check/`）

| 档位 | 脚本文件 | 频率 | 周期数 | PRI / PRF | 占空比（含均衡约） | 时长（总发数 / `loopCnt`） | 定位与备注 |
| --- | --- | ---: | ---: | --- | ---: | --- | --- |
| **A1 基线** | `short_check/SetUpP9_4TSICE_A1_6MHz_24cyc_590us_5s.m` | `6.0 MHz` | `24` | `590 μs` / `1695 Hz` | `0.70%` | `5.015 s` (`8500` / `84`) | 与 `../SetUpP9_4TSICE_All64_HighPower_P1.m` 参数一致；默认高电压探索基准 |
| **A22 频段** | `short_check/SetUpP9_4TSICE_A22_6p5MHz_8cyc_1000us_5s.m` | `6.5 MHz` | `8` | `1000 μs` / `1000 Hz` | `0.13%` | `5.000 s` (`5000` / `49`) | 标称中心频短脉冲对比（平均电流最低，适合首测） |
| **A24 频段** | `short_check/SetUpP9_4TSICE_A24_4p5MHz_24cyc_1000us_5s.m` | `4.5 MHz` | `24` | `1000 μs` / `1000 Hz` | `0.54%` | `5.000 s` (`5000` / `49`) | 标称通带下沿低频长脉冲对比 |
| **B1 阶梯 1** | `short_check/SetUpP9_4TSICE_B1_6MHz_24cyc_Duty2pct_1s.m` | `6.0 MHz` | `24` | `200 μs` / `5000 Hz` | `2.06%` | `1.000 s` (`5000` / `49`) | 高占空比阶梯 1（超 `50 Ω/阵元` 预算，低压起步） |
| **B2 阶梯 2** | `short_check/SetUpP9_4TSICE_B2_6MHz_24cyc_Duty5pct_1s.m` | `6.0 MHz` | `24` | `82 μs` / `12.2 kHz` | `5.01%` | `1.000 s` (`12200` / `121`) | 高占空比阶梯 2（超 `50 Ω/阵元` 预算，低压起步） |
| **B3 阶梯 3** | `short_check/SetUpP9_4TSICE_B3_6MHz_24cyc_Duty10pct_1s.m` | `6.0 MHz` | `24` | `41 μs` / `24.4 kHz` | `10.02%` | `1.000 s` (`24400` / `243`) | 高占空比阶梯 3（超 `50 Ω/阵元` 预算，低压起步） |

## 2. 60 s 照射组（`expose_60s/`）

| 档位 | 脚本文件 | 频率 | 周期数 | PRI / PRF | 占空比（含均衡约） | 时长（总发数 / `loopCnt`） | 启用前提 |
| --- | --- | ---: | ---: | --- | ---: | --- | --- |
| **A1 基线 60s** | `expose_60s/SetUpP9_4TSICE_A1_6MHz_24cyc_590us_60s.m` | `6.0 MHz` | `24` | `590 μs` / `1695 Hz` | `0.70%` | `60.003 s` (`101700` / `1016`) | 同档 `5s` 确认无 `TPC error` 且温升可控 |
| **A22 频段 60s** | `expose_60s/SetUpP9_4TSICE_A22_6p5MHz_8cyc_1000us_60s.m` | `6.5 MHz` | `8` | `1000 μs` / `1000 Hz` | `0.13%` | `60.000 s` (`60000` / `599`) | 同档 `5s` 确认无 `TPC error` 且温升可控 |
| **A24 频段 60s** | `expose_60s/SetUpP9_4TSICE_A24_4p5MHz_24cyc_1000us_60s.m` | `4.5 MHz` | `24` | `1000 μs` / `1000 Hz` | `0.54%` | `60.000 s` (`60000` / `599`) | 同档 `5s` 确认无 `TPC error` 且温升可控 |
| **B1 阶梯 1 60s** | `expose_60s/SetUpP9_4TSICE_B1_6MHz_24cyc_Duty2pct_60s.m` | `6.0 MHz` | `24` | `200 μs` / `5000 Hz` | `2.06%` | `60.000 s` (`300000` / `2999`) | 同档 `1s` 确认不掉压且水耦合测温可控 |
| **B2 阶梯 2 60s** | `expose_60s/SetUpP9_4TSICE_B2_6MHz_24cyc_Duty5pct_60s.m` | `6.0 MHz` | `24` | `82 μs` / `12.2 kHz` | `5.01%` | `59.999 s` (`731700` / `7316`) | 同档 `1s` 确认不掉压且水耦合测温可控 |
| **B3 阶梯 3 60s** | `expose_60s/SetUpP9_4TSICE_B3_6MHz_24cyc_Duty10pct_60s.m` | `6.0 MHz` | `24` | `41 μs` / `24.4 kHz` | `10.02%` | `59.999 s` (`1463400` / `14633`) | 同档 `1s` 确认不掉压且水耦合测温可控 |

## 3. 上机操作顺序与当前状态（2026-12-09 更新）

> **当前阶段提示**：2026-12-09 首轮台架 Simulator 测试已完成平台兼容性修复（12 套脚本已统一加入 `activate` 环境检查、`RcvBuffer.rowsPerFrame = 8192` 与基于 `which('VSX')` 的 `MatFiles` 路径解析），但纯发射序列的 `Freeze` 响应与 `stop` 自动停机尚未验证可靠。请先运行同级诊断目录 [../diagnostics/README.md](../diagnostics/README.md) 中的 `D1–D5` 定位根因；**在可靠停止机制验证通过前，禁止进入实机发射或探头带载步骤（第 2–4 步）**。主机开机（`VDAS == 1`）时切勿在 VSX 中关闭 `Simulate` 按钮（会切回 `simulateMode = 0` 真实硬件模式）。

1. **先走 `diagnostics/`（`D1–D5`）与 `short_check/` 离线 Simulator（`simulateMode = 1`）**：在激活的 Vantage NXT MATLAB 中运行脚本生成 `.mat` 并用 `VSX` 加载，验证 `Freeze`、`stop` 与 `24` 周期加均衡脉冲校验（若触发 `< 25` 周期限制，将 `P.txCycles` 改为 `23`）。
2. **再走 `short_check/` 空载实机（`simulateMode = 0`、不插探头）**：仅在 Simulator 停止控制验证通过后执行，确认硬件无 `missed timeToNextAcq` 警告且按时自动 `stop`。
3. **接水耦合探头走 `short_check/` 升压**：从 `A22 → A1 → A24 → B1 → B2 → B3` 顺序，每档从 `1.6 V`（或 B 组 `10–15 V`）起步，观察是否报 `TPC error` 并监测探头头端温升。
4. **启用 `expose_60s/` 正式照射**：仅对已在 `short_check/` 验证稳定的档位与电压，切换至对应 `60s` 脚本执行。发射过程中严禁直接按主机前面板电源键硬关机（`D00107 Rev. L` §2.7 p. 11）。
