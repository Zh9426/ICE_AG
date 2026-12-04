# 全 64 元高功率发射驱动分析与最小改动实现（Profile 1 版）

首次创建：2026-11-23 | 最后更新：2026-12-04（拉高宏观占空比与 5 s 硬件循环升级）
新增驱动：[SetUpP9_4TSICE_All64_HighPower_P1.m](../../verasonics/curing_mode/SetUpP9_4TSICE_All64_HighPower_P1.m)
对应测试：[test_all64_high_power_p1.m](../../tests/test_all64_high_power_p1.m)
改动基准：[SetUpP9_4TSICE_FlashAngles.m](../../VantageNXT-2.3.2-p2/XJD/SetUpP9_4TSICE_FlashAngles.m)

---

## 1. 资料来源、版本核对与可用边界

### 1.1 指定手册目录在本机不可访问
本机检查确认 `AGENTS.md` 指定的 `F:/xwechat_files/wxid_quwpem6vchzg22_3c29/msg/file/2026-10/` 目录不存在（`PathNotFound`）。依据规则，不猜测该路径下三份不同修订版文件的内容，以下全部硬件依据均直接读取自本机仓库内软件包 `VantageNXT-2.3.2-p2/` 随附文档、源码与 `systemInfo.txt`：

| 文档 / 文件 | 实际版本 / 标识符 | 本报告引用依据 |
|---|---|---|
| `Documentation/Vantage NXT System Product Specification.pdf` | **D00108 Rev. L**（SHA-256 与指定基准一致） | §1.4 pp. 8–9，§1.5 Table 4 pp. 10–11，§3.1.2–3.1.12 Tables 6–12 pp. 15–18，§3.2.1 pp. 18–19，§5 p. 24 |
| `Documentation/Vantage NXT System User Manual.pdf` | **D00107 Rev. L**（随包版；指定版为 Rev. K） | §4.2 p. 28，§4.4.1–4.4.2 pp. 28–29，§7 Table 4 p. 36，§9.2 & §13.3–13.4 pp. 44, 50–51，Appendix A pp. 56–58 |
| `Documentation/Vantage NXT Sequence Programming Manual.pdf` | **D00163 Rev. L**（随包版；指定版为 Rev. K） | §7 p. 57（跨控制事件 `timeToNextAcq`），§12.1 p. 97（TPC 限制），§12.2.3 pp. 101–102, A128（`TXEventCheck`），pp. A106–A107, A111（`loopCnt`、`loopTst`、`timeToNextAcq`） |
| `Documentation/Vantage NXT System Initial Setup Instructions.pdf` | **D00109 Rev. E**（随包版；指定版为 Rev. D） | §4.3–4.5 pp. 8–10 |
| `Documentation/Application Note - Vantage NXT System Features and Vantage Script Changes.pdf` | **D00112 Rev. D** | §1.3, §1.5, §1.8, §1.11 pp. 3–6，§2.2–2.3 pp. 7–9 |
| `Documentation/Vantage NXT System Release Notes 2.3.2.pdf` | **D00297 Rev. C** | §4 Issue 7160 p. 3，§5 Issues 10404, 7454, 7606 pp. 3–5 |
| `Documentation/HelpText/*.pdf` | 官方单页字段文档 | `TPC.pdf`、`TW.pdf`、`TW/Parameters.pdf`、`TW/sysExtendBL.pdf`、`TW/Bdur.pdf`、`TW/CumOnTime.pdf`、`TW/fluxHVlimit.pdf`、`TW/equalize.pdf`、`TW/clampHoldTimeus.pdf`、`TW/CStates.pdf`、`TX.pdf`、`Receive.pdf`、`Trans/maxHighVoltage.pdf`、`Trans/impedance.pdf`、`Resource/HIFU.pdf`、`Resource/HIFU/externalHifuPwr.pdf`、`SeqControl/command.pdf`、`setTPCProfile.pdf`、`timeToNextAcq.pdf`、`timeToNextEB.pdf`、`loopCnt.pdf`、`loopTst.pdf`、`stop.pdf`、`noop.pdf` |
| `VantageNXT-2.3.2-p2/systemInfo.txt` | 系统报告（2026-07-26，HW ID `TMWS0204`） | 本机/实验室设备实际授权许可特征 |
| `VantageNXT-2.3.2-p2/Utilities/computeTrans.m`、`computeTXDelays.m`、`System/+vsv/+vsx/VSX.m` | 软件包工具与运行期源码 | `P9-4ULts` 分支、`computeTXDelays`（125–160 行）、`VSX` 内 `TXEventCheck` / TPC 处理 |
| `Example_Scripts/HIFU/SetUpHIFUsystem.m` 等 | 官方纯发射与推进波示例 | 纯 TX 时 `PData`/`RcvBuffer`/`Receive`/`TGC` 最小占位与 `TW.Parameters` 用法 |

### 1.2 系统许可与两档电源约束（关键发现）
从 `VantageNXT-2.3.2-p2/systemInfo.txt`（lines 44–76）可见：
- 主机 `DESKTOP-2D0K4QC`、硬件序列号 `TMWS0204`（SW `2.3.2-p2`、MATLAB R2024a，有效期 `07/17/2026–07/17/2027`）实际授权的 Feature 仅包括：
  `Hardware`、`Simulator`、`Reconstruction`、`Triggers`。
- **`Extended Transmit`（`extendedTx`）与 `HIFU` 均未出现在 `systemInfo.txt` 许可中。**

对照规范手册：
1. **Tier B（TPC Profile 5：Extended Transmit / HIFU，本版不采用）**：
   - D00108 Rev. L §1.4（pp. 8–9）、§1.5（pp. 10–11，Table 4）、§3.2.1（p. 19）明确规定：未经选装和授权 Extended Transmit 或 HIFU 配置时，**不允许使用 TPC Profile 5**；内部成像电源（Profile 1–4）与 Profile 5 对应不同供电路径。
   - 此外，HIFU 外部电源方案主要面向 **0.5–4.5 MHz**（`Resource/HIFU/externalHifuPwr.pdf`）或 **250 kHz–5 MHz**（D00112 Rev. D §1.11 p. 6），而当前 ICE 探头在 `6–6.5 MHz` 附近工作，频段并不匹配。
   - 在未知 10 Fr 导管探头热额定和介电强度的情况下直接强上毫秒级 Profile 5，极易造成探头不可逆热损或击穿。
2. **Tier A（TPC Profile 1：标准成像供电高占空比上限，本版采用）**：
   - D00107 Rev. L §4.4.1（p. 29）说明：TPC Profile 1–4 使用标准低噪声成像供电，不需额外高功率硬件选件与许可，支持 **相对短的脉冲串与较低占空比，长期平均发射功率约 ~10 W 量级**。
   - `TW.pdf` 与 `TW/sysExtendBL.pdf` 规定：波形周期数 **`< 25 cycles`** 时 `sysExtendBL = 0`（走常规 Profile 1–4）；**`>= 25 cycles`** 时标记为 `sysExtendBL = 1` 并指向 Profile 5。

因此，本版（2026-12-04 升级后）在 **TPC Profile 1** 约束下将宏观占空比推至理论供电极限附近：**严格 `< 25 cycles` 的上限 `P.txCycles = 24`**（`[6, 1.0, 48, 1]`）+ **全 64 元最大半周期占空比（`B = 1.0`）** + **`P.priUs = 590` μs**（假设 35 V / 50+5 Ω 负载下平均供电 ~`9.66–9.94 W`，紧贴 ~10 W Profile 1 限制）+ **硬件循环 `loopCnt`/`loopTst` 连续执行 `5.015 s`（`8500` 发）后自动 `stop`**。

---

## 2. 探头身份与参数溯源边界

按用户 2026-11-07 确认，研究对象为 **TINGSN Sonic Eyes 10 标准版**（软件别名 `P9-4ULts`）。所有来自软件的几何与电气参数均属 `existing_code_unverified`，**不代表厂家实测标定或长脉冲安全额定**：

| 参数 | 当前取值 | 来源与状态 |
|---|---|---|
| 软件名称 / 阵型 / 通道映射 | `P9-4ULts`，`type = 0` 线阵，64 元，`connType = 4`，`ConnectorES = 1:64` | `computeTrans.m:1859–1865`，`existing_code_unverified` |
| 阵元宽度 / 中心距 | `0.11 mm` / `0.13 mm`（全孔径跨度 `8.30 mm`） | `computeTrans.m:1866–1867`，`existing_code_unverified` |
| 标称频率 / 带宽 | `6.5 MHz` / `[4, 9] MHz` | `computeTrans.m:1859–1860`，`existing_code_unverified` |
| 俯仰孔径 / 固定焦距 | `2.02 mm` / `30 mm` | `computeTrans.m:1870–1871`，源码注释为估计值（`assumed`） |
| 等效负载阻抗 | `50 Ω` 标量 | `computeTrans.m:1877`，`existing_code_unverified`（非宽带复阻抗标定） |
| 软件高压上限 | `Trans.maxHighVoltage = 35 V` | 原 `SetUpP9_4TSICE_FlashAngles.m:49`，`existing_code_unverified`（**不是**长脉冲安全额定） |
| 允许长脉冲 / 占空比 / 累计负荷 / 温升接口 | 未知 | `unknown`（热敏电阻读取未在本驱动启用；且 D00108 Rev. L §1.4 p. 8 明确系统检查只保护主机，不保护探头或限制声输出） |

---

## 3. 高功率参数设计与电气 / 时序 / 功率预算

驱动顶部集中管理可调 `assumed` 发射参数（除 `startDepth`/`endDepth` 外，2026-12-04 升级为按目标总时长计算循环批数）：

- `P.focusMm = 20`：沿用 2026-11-19 确定的全 64 元 20 mm 目标距离，`TX.focus = 20 / (1.54 / 6.5) = 84.4156 wavelengths`。
- `P.steerDeg = 0`：与 2026-11-19 偏转聚焦方向兼容，支持不变更延时算法即可按 `TX.Steer = [P.steerDeg*pi/180, 0.0]` 做固定 20 mm 直线距离平面内偏转（`computeTXDelays.m:141–147`）。
- `P.txFreqMHz = 6`：沿用原脚本发射频率 6 MHz。
- `P.halfCycleDuty = 1.0`：由原 `0.67` 提升至 `1.0`（与官方 `SetUpL7_4PushTest.m:90` 及 `SetUpL7_4ShearWaveImaging.m:123` 一致）。对称三电平方波基波幅值正比于 $\sin(\pi B / 2)$：`B = 1.0` 相比 `B = 0.67`（$\sin(0.335\pi)=0.8686$），**基波电压提高 15.12%，基波声功率提升约 32.53%**。
- `P.txCycles = 24`（`C = 48` 半周期，2026-12-04 由 `20` 上调）：在保证严格小于 25 周期阈值（`sysExtendBL = 0`）的前提下取整数周期最大值，包络时长 **`4.0000 μs`**（较 20 周期 `3.3333 μs` 提升 `20%`）。注意：`TW/Parameters.pdf` 注明参数 `C` 不计入可选首尾均衡脉冲；若已激活实验主机的 `computeTWWaveform` 将默认 `TW.equalize = 1` 计入 `< 25` 周期判定门限并报错/置位 `sysExtendBL = 1`，则只需将 `P.txCycles` 降回 `23`（或设 `TW.equalize = 0`）即可单行回退。
- `P.priUs = 590`（2026-12-04 由 `600` 下调至 `< 10 W` 假设上限附近）：PRI = `590 μs`（发射 ~`4.0–4.1 μs`，脉间休息 ~`586 μs`），处于 D00108 Rev. L §5 p. 24 规定的 `10–4,190,000 μs` 范围内；留为顶部直接可调参数，供上机确认真实阻抗与温升后按 §3.1 步骤继续下探。
- `P.totalDurationS = 5` 与 `P.batchPulses = 100`（派生 `P.numPulses = 8500`）：以 `numBatches = max(1, round((P.totalDurationS * 1e6) / (P.batchPulses * P.priUs))) = 85` 批、每批 `100` 发构建 `loopCnt` + `loopTst` + `stop` 硬件循环，无需在单次 `0.3 s` 后手动点击重开即可连续照射 **`5.015 s`（`8500` 发）** 后自动 `stop` 停机；若第一次上机测温确认安全，直接修改 `P.totalDurationS` 即可线性加长（受 `loopCnt.argument = numBatches - 1 <= 65536` 上限约束）。
- `TPC(1).maxHighVoltage = 35`（不突破原 35 V 上限），但 **`TPC(1).hv = 1.6`（安全最低启动电压）**：开机上机或测试时由操作者在 VSX 界面确认负载、耦合和温度后再手动逐级升压。

### 3.1 决定脉冲间休息时间（~590–600 μs）的四层物理与硬件限制

对照 Vantage NXT 随包手册，决定 `P.priUs` 下限的因素共分四层，真正限制 ~590 μs 的不是时序和开关管，而是第 3 层的 TPC Profile 1 平均功率供电与 `TXEventCheck`：

1. **硬件序列时序下限（仅需 ~10–12 μs，不是瓶颈）**：
   - D00108 Rev. L §5（p. 24）及 D00163 Rev. L p. A111（`timeToNextAcq.pdf`）规定：`timeToNextAcq` 硬件允许范围为 **`10 μs` 至 `4,190,000 μs`（4.19 s）**，唯一时序硬约束是必须大于 **`max(TX.Delay) + 波形突发时长 + 硬件开销（约 2–5 μs）`**。
   - 当前全 64 元 20 mm `0°` 聚焦下，`max(TX.Delay) ≈ 0.27 μs`，`24` 周期 @ 6 MHz 含均衡量化时长约 `4.12 μs`，加上 2–5 μs 开销，纯时序下限仅 **~10–12 μs**（远小于 590 μs）。
2. **单通道发射器件与隔离变压器恢复限值（35 V 下不是瓶颈）**：
   - D00108 Rev. L §3.1.3–3.1.12（pp. 16–18）：峰值电流上界 $I_{\text{pk}} = 35 / (50 + 5) = 0.6364\text{ A} < 2\text{ A}$（Table 11）；半周期 `84 ns` 下伏微秒磁通 $35 \times 0.084 = 2.94\text{ V}\cdot\mu\text{s} \ll 67\text{ V}\cdot\mu\text{s}$（Table 7）；同极性脉冲恢复间隔 `~84 ns > 10 ns`（Table 9），支持最高 25 MHz 连续波（§3.1.12）；单通道连续 RMS 电流上限为 `0.4 A RMS`（Table 12）。在 `35 V / 55 Ω`（$I_{\text{pk}} = 0.6364\text{ A}$）下，该连续热限对应的临界占空比高达 $(0.4 / 0.6364)^2 \approx 39.5\%$（即 `PRI` 低至 **~10.4 μs** 时才受单通道器件限制）。
3. **TPC Profile 1 共享成像供电（~10 W 平均）与 `TXEventCheck`（当前系统的实质瓶颈）**：
   - D00107 Rev. L §4.4.1（p. 29）明确说明：TPC Profile 1–4 共用标准低噪声成像供电，长期平均发射功率限定在 **“on the order of 10 Watts”（约 10 W 量级）**；更高占空比需 Profile 5（约 48–50 W Extended Transmit 或 1200 W 外部 HIFU，D00108 Rev. L pp. 8–9，D00163 Rev. L p. 97，而 `systemInfo.txt` 显示无相关授权）。
   - D00163 Rev. L §12.1（p. 97）及 §12.2.3（pp. 101–102, A128）与 `VSX.m:2450, 3036` 说明：一方面若 64 通道总平均功率超出供电恢复速度，高压轨会塌陷甚至触发 **TPC error** 强制停止运行；另一方面运行期由 `vsv.txcheck.TXEventCheck` 读取 `Trans.impedance`（未标定 `50 Ω`）、`TW.CumOnTime`、`TW.Bdur`、有效通道数（`64`）和事件 PRI，若评估过载会直接将 `TPC(1).highVoltageLimit` 钳压至 `< 35 V` 或抛出 `TXeventcheck:UnsafeSequence` 中止。
   - 在 `35 V`、64 通道、24 周期、假设 `50 Ω + 5 Ω` 下，突发期间供电功率 `1425.45 W`：当 `PRI = 590 μs` 时平均供电功率已达 **`9.66 W`（标称）/ `9.94 W`（量化含均衡）**，紧贴 ~10 W 供电边界；若直接压到更低 PRI（如 `300 μs`），按 `50 Ω` 模型估算（~`19.5 W`）极可能触发 `TXEventCheck` 限压或 TPC 告警。
   - **台架下探窗口**：由于真实 10 Fr ICE 探头在 6 MHz 的实际复阻抗很可能不同于 `computeTrans.m` 的标量 `50 Ω`，本版将 `P.priUs` 默认定在 **`590 μs`**（9.94 W < 10 W），实验室可在 `VSX` 中从 `590 → 500 → 400 → 300 μs` 逐步下调 `P.priUs`，观察 `TXEventCheck` 是否限压以及示波器高压是否跌落。
4. **未标定 10 Fr 探头自发热（`unknown` 物理安全瓶颈）**：
   - D00108 Rev. L §1.4（p. 8）与 D00163 Rev. L（p. 101）强调：**`TXEventCheck` 只保护 Vantage 主机硬件，不保护探头或限制声输出**。即便主机在 ~9–10 W 下正常发射 5 秒，细长 10 Fr 导管头端的实际温升仍为 `unknown`，必须依赖外接测温控制暴露时间与 PRI。

### 3.2 500 MHz 时钟量化与硬件器件限值核对（24 周期，假设 35 V、50 Ω 负载）

1. **半周期脉宽与脉间恢复（D00108 Rev. L Tables 8–9, p. 16）**：
   - 6 MHz 理论半周期 `83.333 ns`，500 MHz 时钟（2 ns/tick）量化后约为 `42` 时钟 = `84 ns`（实际约 `5.952 MHz`），处于中频模块 `2–1000` 时钟（`4 ns–2 μs`）范围内；
   - 异极性半周期紧邻交替，同极性脉冲间隔约为 `84 ns > 10 ns`（5 时钟），满足同极性脉冲恢复时间要求。
2. **变压器磁通饱和（D00108 Rev. L Table 7, p. 16）**：
   - 在 `35 V`、`84 ns` 半周期下，单半周期伏微秒积分 $\approx 35 \times 0.084 = 2.94\text{ V}\cdot\mu\text{s}$，远低于中频模块 `67 V·μs` 限值（余量 > 22 倍）。
3. **峰值电流与连续 RMS 电流（D00108 Rev. L Tables 10–12, p. 17）**：
   - 按原软件 `50 Ω` 负载 + 系统内阻 `5 Ω`（纯阻上界 $R_{\text{total}} = 55\ \Omega$；若计及 $0.4\ \mu\text{H}$ 感抗 $X_L = 15.08\ \Omega$，总阻抗模值 $|Z| = 57.03\ \Omega$，电流与功率更小）：
   - 35 V 下峰值电流上界 $I_{\text{pk}} = 35 / 55 = 0.6364\text{ A} < 2\text{ A}$（Table 11）；
   - 计及默认均衡脉冲（约 49 个等效半周期，`49/12 μs = 4.0833 μs`；量化 `49 × 0.084 = 4.1160 μs`），在 `PRI = 590 μs` 下占空比 `0.6921%`（量化 `0.6976%`），单通道 RMS 连续电流 $I_{\text{rms}} = 0.6364\sqrt{0.006976} = 0.05315\text{ A RMS} \ll 0.4\text{ A RMS}$（Table 12）。

### 3.3 三版驱动关键参数与假设功率对照表（均按假设 35 V、50 Ω 负载估算）

> 注意：以下电流、电功率与电能量均基于 `existing_code_unverified` 50 Ω 负载与理想方波模型估算，**不代表实测值、声功率、温升或固化效果**；原成像脚本自身未写 `TPC.hv`（软件缺省启动 1.6 V），仅下表“35 V 对照”用于等压对比脉冲与占空比差异。

| 指标 | 原成像基线 `FlashAngles.m` | 2026-11-23 初版 `HighPower_P1.m` | **2026-12-04 升级版 `HighPower_P1.m`（当前）** |
|---|---|---|---|
| 阵元数 / 焦点 | 全 64 元 / 虚拟顶点发散波（15 角） | 全 64 元 / `[0,0,20]` mm（支持 `P.steerDeg`） | 全 64 元 / `[0,0,20]` mm（支持 `P.steerDeg`） |
| 波形 `TW.Parameters` | `[6, 0.67, 2, 1]`（1 周期） | `[6, 1.0, 40, 1]`（20 周期，`sysExtendBL=0`） | **`[6, 1.0, 48, 1]`（24 周期，`sysExtendBL=0`）** |
| 启动电压 / 上限 | 未设（缺省 `1.6 V`） / `35 V` | `1.6 V` 安全起步 / `35 V` 上限（VSX 可调） | **`1.6 V` 安全起步 / `35 V` 上限（VSX 可调）** |
| 发射时序与总时长 | 15×30 组，400/14400 μs（`jump` 无限） | `600 μs` PRI × 500 发（`0.300 s`）后 `stop` | **`590 μs` PRI × `85×100 = 8500` 发（`5.015 s` `loopCnt`/`loopTst`）后 `stop`** |
| 单脉冲包络 / 有效 ON 时长 | `0.1667 μs` / `0.1117 μs`（无均衡）；`0.1675 μs`（含均衡） | `3.3333 μs`（包络）；`3.4167 μs` / 量化 `3.444 μs` | **`4.0000 μs`（包络）；`4.0833 μs` / 量化 `4.1160 μs`（含均衡）** |
| 全序列 ON 占空比 | `0.0125%` / `0.00838%` / `0.01256%` | `0.5556%` / `0.5694%` / `0.5740%` | **`0.6780%`（包络）/ `0.6921%`（含均衡）/ `0.6976%`（量化）** |
| 64 通道脉冲期电源功率（35 V） | `1425.45 W`（受 `B=0.67` 折减） | `1425.45 W`（`B=1.0` 基波高 `32.53%`） | `1425.45 W`（纯阻上界；`B=1.0` 基波高 `32.53%`） |
| 64 通道时间平均电源功率（35 V） | `0.1194 W` / `0.1791 W`（含均衡） | `7.919 W` / `8.117 W` / `8.182 W` | **`9.664 W`（包络）/ `9.865 W` / `9.944 W`（量化，紧贴 `<10 W` 上限）** |
| 较原成像 35 V 平均功率提升 | 基线（`1×`） | `~66.33×`（无均衡）/ `~45.33×`（含均衡） | **`~80.94×`（无均衡）/ `~55.52×`（含均衡）**（较初版再提 `+21.5%–22.0%`） |
| 64 通道单次完整运行名义电能量（35 V） | `0.0716 J` / `0.1074 J`（450 发） | `2.376 J` / `2.455 J`（`0.300 s`） | **`48.47 J`（包络）/ `49.87 J`（量化含均衡，`5.015 s` 连续曝光）** |
| 64 通道 1.6 V 启动默认平均功率 | `~0.00025–0.00037 W` | `~0.0166–0.0171 W` | **`~0.0202–0.0208 W`**（适合无负载/示波器初查） |

---

## 4. 代码最小改动对照表

| 模块 | 相对 `SetUpP9_4TSICE_FlashAngles.m` 的处理方式 | 依据与说明 |
|---|---|---|
| `Resource.Parameters` | **几乎原样保留**，仅将 `simulateMode` 改为 `1` | 保持 128 TX/RX、`speedOfSound=1540` 等定义；默认离线不自启硬件 |
| `Trans` | **完全原样保留** | 保留 `'P9-4ULts'`、`wavelengths`、`computeTrans(Trans)`、`maxHighVoltage=35`、`id=-1` |
| `TPC(1)` | **最小新增 2 行**（`maxHighVoltage=Trans.maxHighVoltage`, `hv=1.6`） | 显式锁死 Profile 1 上限在 `35 V`，且以最低安全压 `1.6 V` 启动 |
| `P` 参数块 | 保留 `startDepth`/`endDepth`/`theta`/`rayDelta`/`aperture`/`radius`，集中设置 `focusMm=20`、`steerDeg=0`、`txFreqMHz=6`、`halfCycleDuty=1.0`、`txCycles=24`、`priUs=590`、`totalDurationS=5`、`batchPulses=100` 及派生 `numPulses=8500` | 删除 `na`/`dtheta`/`startAngle` 多角度扫角变量，增加 `loopCnt <= 65536` 断言保护 |
| `PData(1)`、`TGC` | **原样保留**（1 个 `PData` 与 `computeRegions`、`TGC` 与 `computeTGCWaveform`） | 按官方纯 TX 示例 `SetUpHIFUsystem.m:68–92` 保持 VSX 加载器结构完整性 |
| `Resource.RcvBuffer(1)` & `Receive` | **最小精简为 1 帧 × 1 项未调度占位**（`rowsPerFrame=4096`，`callMediaFunc=0`） | `4096` 为 128 整数倍（D00297 Rev. C Issue 10404）；仅供 VSX loader 检查，`Event.rcv` 全为 `0` |
| `TW` | 保留 `type='parametric'`，改 `Parameters=[P.txFreqMHz, P.halfCycleDuty, 2*P.txCycles, 1]` | `[6, 1.0, 48, 1]`，仅改占空比 `1.0` 与半周期数 `48`（24 周期） |
| `TX` | 由 15 元数组精简为 **1 项**，`focus` 改用 `P.focusMm` 换算，`Steer` 用 `P.steerDeg`，调原厂 `computeTXDelays(TX)` | 保持全 64 元 `Apod=ones(1,64)` 与原厂延时公式 |
| `SeqControl` & `Event` | `timeToNextAcq(590)` + `loopCnt(84)` + `loopTst(2)` + `stop`；`103` 个 `Event`（`Event(1)=loopCnt`, `Event(2:101)=TX`, `Event(102)=loopTst(2)`, `Event(103)=stop`） | 按 D00163 Rev. L pp. A106–A107 规则 `loopCnt=N-1` 执行 `N=85` 轮共 `8500` 发（`5.015 s`）；全部 TX 事件均挂 `timeToNextAcq`，消除批间额外间隔；无 `transferToHost`（避开 Issue 7454）与 `jump` 死循环 |
| 纯成像对象与回调 | **移除** `Media`、`InterBuffer`、`ImageBuffer`、`DisplayWindow`、`Recon`、`ReconInfo`、`Process`、`UI` 及回调函数、`VSX;` 自动调用 | 纯发射驱动不执行成像重建与显示；由用户审查后手动加载 `VSX` |

---

## 5. 台架启用与安全约束

1. **禁止直接对生物样品或未耦合探头满压运行**：本脚本默认 `simulateMode = 1` 且 `TPC(1).hv = 1.6 V`，严禁未经验证直接改为 `simulateMode = 0` 并拉高至 `35 V`。
2. **建议上机排查顺序**：
   - 先在离线 `simulateMode = 1` 下并在已 `activate` 的 Vantage NXT MATLAB 中加载 `SetUpP9_4TSICE_All64_HighPower_P1`（或重跑 `test_all64_high_power_p1.m`），确认无报错或 `sysExtendBL` 警告；若 `computeTWWaveform` 将均衡脉冲计入 25 周期门限，按 §3 说明把 `P.txCycles` 降回 `23`；
   - 接入 `50 Ω` 假负载核对示波器 `24` 周期波形、`590 μs` PRI 与 `1.6 V → 5 V → ... → 35 V` 逐级升压的电压塌陷；待 `35 V / 590 μs` 稳定后，按需求依次试探 `P.priUs = 500 / 400 / 300`（观察 `TXEventCheck` 是否限压或触发 TPC 错误）与调整 `P.totalDurationS`；
   - 接入水耦合条件下的实支探头后，先从低电压与当前 `5 s` 起步，同步监测探头头端温度（如外接热电偶或独立测温；TINGSN 资料声称标准版有头端温度传感器，但 Vantage 连接映射在本脚本尚未接入），确认温升可控后再在参数区延长 `P.totalDurationS`。
3. **跨电脑路径**：`VantageNXT-2.3.2-p2/` 不随 Git 同步；在接有实际 Vantage 主机且具备对应 MATLAB R2024a 与合法激活的电脑上运行本脚本，应在激活后的 `VantageNXT-2.3.2-p2/` 根目录运行或将其复制到 `VantageNXT-2.3.2-p2/` 对应实验目录后执行，再手动运行 `VSX`。

---

## 6. 本轮实际检查与未执行项

### 6.1 2026-12-04 升级检查记录
- **已核对**：
  - `VantageNXT-2.3.2-p2/` 四基线文件 SHA-256 与 `results/curing_only_2026-11-03/vendor_hashes_before.json` 完全一致，厂商目录未被修改；
  - 读取 `Vantage NXT Sequence Programming Manual.pdf`（**D00163 Rev. L**）及 `loopCnt.pdf`、`loopTst.pdf`、`timeToNextAcq.pdf`、`TPC.pdf`、`TW/*.pdf`、`TX.pdf`、`VSX.m`，核实四层 PRI 约束与 `loopCnt = N - 1` 计数法则；
  - 对升级后的 [SetUpP9_4TSICE_All64_HighPower_P1.m](../../verasonics/curing_mode/SetUpP9_4TSICE_All64_HighPower_P1.m) 与 [test_all64_high_power_p1.m](../../tests/test_all64_high_power_p1.m) 执行定界符配对与安全标志静态检查（`parens=0 brackets=0 braces=0`，`simulateMode = 1`、`TPC(1).hv = 1.6`、`P.txCycles = 24`、`P.priUs = 590`、`P.totalDurationS = 5`、`P.batchPulses = 100`、无未注释 `VSX`/`'jump'`/`'transferToHost'`）以及 `git diff --check`。
- **失败 / 未执行（不得宣称通过）**：
  - **本地无头 MATLAB 批量进程启动失败**：本机执行 `E:\MATLAB\bin\matlab.exe -batch "results = runtests('tests/test_all64_high_power_p1.m'); assertSuccess(results);"` 失败（`Fatal Startup Error: failed to load settings errors_warnings plugin`，退出码 `1`）；**2026-12-04 修改后的驱动与新断言尚未在 MATLAB 会话中执行**，须由用户在已打开的本机 MATLAB GUI（以及激活 Vantage NXT Java HAL 的实验主机）中运行 `results = runtests('tests/test_all64_high_power_p1.m'); assertSuccess(results);` 补齐；
  - **`computeTWWaveform`（含 24 周期是否受均衡脉冲跨 25 周期门限影响）、`checkcode`、VSX 加载、实机 `TXEventCheck` 与实物发射均未运行**：无真实负载电压、温升或固化验证结论，探头安全额定仍为 `unknown`。

### 6.2 2026-11-23 初版检查记录（历史对照）
- **已核对（对应 20 周期 / 600 μs / 500 发初版）**：
  - 厂商基线四文件 SHA-256 与 `results/curing_only_2026-11-03/vendor_hashes_before.json` 完全一致，`VantageNXT-2.3.2-p2/` 未被修改；
  - 读取 `systemInfo.txt`、四份核心随包文档及相关 `HelpText` PDF，核对 `SetUpP9_4TSICE_FlashAngles.m`、`computeTrans.m`、`computeTXDelays.m`、`computeRegions.m`、`computeTGCWaveform.m`、`SetUpHIFUsystem.m`、`SetUpL7_4PushTest.m`；
  - 对新增驱动与测试脚本执行结构、定界符与语法审计（括号配对差值全为 `0`、`simulateMode = 1`、`txCycles = 20 < 25`、无未注释 `VSX`/`transferToHost`/`jump`）；
  - 在修复 [test_all64_high_power_p1.m](../../tests/test_all64_high_power_p1.m) 的测试入口后（改用 `addpath` 保持在临时 `tmpDir` 运行 `SetUpP9_4TSICE_All64_HighPower_P1;` 以生成 `MatFiles/*.mat`，并将 `computeTWWaveform` 校验以 `exist('com.vsv.hal.Vantage', 'class') == 8` 为门控），用户在本机已打开的未 `activate` MATLAB 图形会话中执行 `results = runtests('tests/test_all64_high_power_p1.m'); assertSuccess(results);` 并确认运行通过（覆盖脚本完整构建、`.mat` 保存/加载及全部序列/参数/延时/`Event`/`SeqControl` 断言）。
- **未执行（不得宣称通过）**：
  - **`computeTWWaveform` 波形校验在未 `activate` 会话中被显式跳过**：由于 Vantage NXT Java HAL（`com.vsv.hal.Vantage`）仅在执行 Vantage NXT `activate` 后加载，本轮未运行 `computeTWWaveform` 对 `rc == 0`、`sysExtendBL == 0` 与 `fluxHVlimit >= 35` 的校验，须在已 `activate` 的 Vantage NXT MATLAB 会话中重跑 `test_all64_high_power_p1.m` 补齐；
  - **未运行 MATLAB Code Analyzer（`checkcode`）、VSX、hardware/Simulator 加载与实物发射**：无真实负载电压、声压、温升或固化验证结论，探头厂家额定与安全边界仍为 `unknown`。
