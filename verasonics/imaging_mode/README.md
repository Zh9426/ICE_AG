# Imaging interface

目前仅定义 `partition.imaging_mask`，没有仿真接收链、B 模式图像或图像质量。等待探头通道映射、采样频率、波形、接收配置和标定后接入。

## 原始成像基准脚本副本

- `SetUpP9_4TSICE_FlashAngles.m`：从本机 `VantageNXT-2.3.2-p2/XJD/SetUpP9_4TSICE_FlashAngles.m` 逐字节复制的未修改基准副本（SHA-256 `F6486733742E376D5F3F8FBE848683789EF3E2F948123523E0E7EF8BCD3A3892`），仅用于跨电脑查阅与差异对照。注意该原版脚本默认带实时运行语句且依赖本机激活的 Vantage NXT 软件与 `P9-4ULts` 探头定义（`existing_code_unverified`）。
