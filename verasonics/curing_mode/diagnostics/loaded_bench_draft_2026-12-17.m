%% ICE-Sonocuring 水耦合带载功率遥测与最高驱动标定命令本 (2026-12-18 修订 v4)
% 用法：在 MATLAB 编辑器中打开本文件，把光标放到对应章节（%% 0 .. %% 13）按 Ctrl+Enter 分段运行。
% 注意：所有 SetUpP9_4TSICE_*.m 内部均含 clear all，因此第 0 节通过 addpath 与 diary 持久化环境，
%       后续各节均不依赖工作区变量，可放心逐节重复或跳节执行。
% 修订(2026-12-18 v4)：接入只读 TPC 实时遥测（[TPC_INIT] / [PROGRESS] tpcPwr & busV / [TPC_END] / [TPC_REG]），
%                     采用“小步升压（单步 <= 5~8 V）+ 看 tpcPwr 接近 85~90% 上限或 busV 掉压即止”，
%                     规避大跨度拉升的第 1 批电容充电浪涌误跳闸，并新增 %% 11A/11B/11C 60 s 耐受验证节。
% 重要提示(2.3.2-p2 约束)：若某次测试仍意外触发 hardwareFault，该会话已记录 1 次故障；
%                          如需继续或再抓故障原文，请关闭并重开 MATLAB 后跑 %% 0 再测，避免 JNI NPE 与 HAL 崩溃。

%% 0. 初始化 Vantage NXT 环境、自动加入脚本路径、开启独立 diary 日志
% （如实验室 Vantage 安装路径不在 D:\VantageNXT-2.3.2-p2，请先修改下一行）
vantageRoot = 'D:\VantageNXT-2.3.2-p2';
if exist(vantageRoot, 'dir')
    cd(vantageRoot);
end
activate;

% 自动查找测试包根目录（优先桌面/Vantage副本，其次 U 盘 I:\ 或仓库目录）
candidates = { ...
    fullfile(vantageRoot, 'XJD', 'ICE_P1_bench_2026-12-17'), ...
    fullfile(getenv('USERPROFILE'), 'Desktop', 'ICE_P1_bench_2026-12-17'), ...
    'I:\ICE_P1_bench_2026-12-17', ...
    fileparts(mfilename('fullpath')), ...
    fullfile(fileparts(mfilename('fullpath')), '..') ...
};
benchRoot = '';
for k = 1:numel(candidates)
    if ~isempty(candidates{k}) && ( ...
            exist(fullfile(candidates{k}, 'short_check'), 'dir') || ...
            exist(fullfile(candidates{k}, 'bench_presets', 'short_check'), 'dir'))
        benchRoot = candidates{k};
        break;
    end
end
if isempty(benchRoot)
    error('ICE_AG:BenchRootNotFound', ...
        '未找到 ICE_P1_bench_2026-12-17 目录，请手动把 U 盘上的该目录复制到桌面或指定路径。');
end

if exist(fullfile(benchRoot, 'short_check'), 'dir')
    addpath(fullfile(benchRoot, 'short_check'), '-begin');
    addpath(fullfile(benchRoot, 'expose_60s'), '-begin');
    addpath(fullfile(benchRoot, 'diagnostics'), '-begin');
    addpath(fullfile(benchRoot, 'imaging_control'), '-begin');
else
    addpath(fullfile(benchRoot, 'bench_presets', 'short_check'), '-begin');
    addpath(fullfile(benchRoot, 'bench_presets', 'expose_60s'), '-begin');
    addpath(fullfile(benchRoot, 'diagnostics'), '-begin');
    addpath(fullfile(benchRoot, '..', 'imaging_mode'), '-begin');
end

logDir = fullfile(getenv('USERPROFILE'), 'Desktop');
if ~exist(logDir, 'dir')
    logDir = pwd;
end
logPath = fullfile(logDir, ['loaded_bench_formal_', datestr(now, 'yyyymmdd_HHMMSS'), '.txt']);
diary('off');
diary(logPath);
diary on;
fprintf('[READY] benchRoot=%s\n[LOG] diary -> %s\n', benchRoot, logPath);
fprintf('[HELPER] ice_dump_post_run -> %s\n', which('ice_dump_post_run'));
fprintf('[HELPER] ice_read_tpc_telemetry -> %s\n', which('ice_read_tpc_telemetry'));


%% 1. 探头连接状态与编号自检（实验前执行一次）
ice_check_probe;


%% 2. 实验前原版 B 超成像阳性对照（确认 64 通道 + 水耦合正常，并拍照留底）
% 确认探头声窗完整浸入水中、无表面气泡、正前方 ~20 mm 有水杯壁/金属丝反射目标，然后 Ctrl+Enter
SetUpP9_4TSICE_FlashAngles;
VSX;


%% [通用工具] 若任意一步提前退回命令行，或想手动再查一次故障与状态，可单独运行本节
ice_dump_post_run;
if exist('TPC', 'var') && ~isempty(TPC), disp(TPC(1)); end
if exist('ice_read_tpc_telemetry', 'file') == 2, disp(ice_read_tpc_telemetry('full')); end


%% [可选恢复与HAL日志检索] 若 MATLAB 崩溃或怀疑系统未留存故障报告，可按需运行本节
% 1) 若重开 MATLAB 后 VSX 报错硬件被锁定，按 D00115 Rev. D Table 1 可先取消下面一行注释执行解锁（无效时整机断电重启）：
% unlockHardware;
% 2) 只读扫描 Vantage 日志目录与系统临时目录中的今日 .log / HAL_log / matlab_crash_dump 文件：
scanDirs = {fullfile('D:\VantageNXT-2.3.2-p2', 'HardwareTest', 'TestResultLogs'), 'D:\VantageNXT-2.3.2-p2', tempdir};
if exist('vantageRoot', 'var') && exist(vantageRoot, 'dir')
    scanDirs{1} = fullfile(vantageRoot, 'HardwareTest', 'TestResultLogs');
    scanDirs{2} = vantageRoot;
end
todayPrefix = datestr(now, 'yyyy-mm-dd');
for sd = 1:numel(scanDirs)
    dPath = scanDirs{sd};
    if ~exist(dPath, 'dir'), continue; end
    try
        pats = {'*.log', '*HAL_log*.txt', 'matlab_crash_dump*'};
        for ip = 1:numel(pats)
            items = dir(fullfile(dPath, pats{ip}));
            for ii = 1:numel(items)
                if ~items(ii).isdir && strcmp(datestr(items(ii).datenum, 'yyyy-mm-dd'), todayPrefix)
                    fprintf('[LOG_SCAN] %s (%d bytes, %s)\n', ...
                        fullfile(dPath, items(ii).name), items(ii).bytes, items(ii).date);
                end
            end
        end
    catch ME_scan
        fprintf('[LOG_SCAN] skipped %s (%s)\n', dPath, ME_scan.message);
    end
end


%% 3. 第 1 站：A22_5s (6.5 MHz / 8 cyc / PRI 1000 us / 0.13% / 5 s) — 6.5 MHz 基线与功率标定
% 小步升压（单步<=10 V）：1.6 -> 15 -> 25 -> 35 V，记录 6.5 MHz 下的 tpcPwr/oemPwr/busV 基线
SetUpP9_4TSICE_A22_6p5MHz_8cyc_1000us_5s;
Resource.Parameters.simulateMode = 0;
save(filename);
VSX;
ice_dump_post_run;


%% 4. 第 2 站：A1_5s (6.0 MHz / 24 cyc / PRI 590 us / 0.70% / 5 s) — 6.0 MHz 低占空比小步升压
% 小步升压避开浪涌：1.6 -> 10 -> 15 -> 20 -> 22 -> 25 V（观察 tpcPwr % 是否接近 85~90% 或 busV 掉压）
SetUpP9_4TSICE_A1_6MHz_24cyc_590us_5s;
Resource.Parameters.simulateMode = 0;
save(filename);
VSX;
ice_dump_post_run;


%% 5. 第 3 站：A24_5s (4.5 MHz / 24 cyc / PRI 1000 us / 0.54% / 5 s) — 4.5 MHz 负载对照
% 仅作 4.5 MHz 电负载对比（建议不硬触跳闸）：1.6 -> 4 -> 5 V，读 tpcPwr 换算低频等效阻抗
SetUpP9_4TSICE_A24_4p5MHz_24cyc_1000us_5s;
Resource.Parameters.simulateMode = 0;
save(filename);
VSX;
ice_dump_post_run;


%% 6. 第 4 站：B1_1s (6.0 MHz / 24 cyc / PRI 200 us / 2.06% / 1 s) — 6.0 MHz 冷/热态参考点
% 小步升压：1.6 -> 10 -> 18 -> 25 -> 35 V（记录 1 s 满压下 tpcPwr 占比及 busV 是否掉压；也可热机后再跑复核）
SetUpP9_4TSICE_B1_6MHz_24cyc_Duty2pct_1s;
Resource.Parameters.simulateMode = 0;
save(filename);
VSX;
ice_dump_post_run;


%% 7. 第 5 站：B15_1s (6.0 MHz / 24 cyc / PRI 137 us / 3.00% / 1 s) — 3% 占空比功率台阶
% 小步升压：1.6 -> 6 -> 10 -> 12 V（观察 tpcPwr 达 ~85~90% 停手，记录最高安全电压与功率曲线）
SetUpP9_4TSICE_B15_6MHz_24cyc_Duty3pct_1s;
Resource.Parameters.simulateMode = 0;
save(filename);
VSX;
ice_dump_post_run;


%% 8. 第 6 站：B2_1s (6.0 MHz / 24 cyc / PRI 82 us / 5.01% / 1 s) — 5% 占空比功率台阶
% 小步升压：1.6 -> 5 -> 7 V（观察 tpcPwr 达 ~85~90% 停手，验证功率上限随占空比的标定一致性）
SetUpP9_4TSICE_B2_6MHz_24cyc_Duty5pct_1s;
Resource.Parameters.simulateMode = 0;
save(filename);
VSX;
ice_dump_post_run;


%% 9. 第 7 站：B25_1s (6.0 MHz / 24 cyc / PRI 55 us / 7.48% / 1 s) — 最快 1 s 抓错档
% 直达电压：稳过复核直拉 6 V；抓 1 s 高占空比故障原文直拉 8 V（昨日连续两次在 7 V 第 2 批触发退出）
SetUpP9_4TSICE_B25_6MHz_24cyc_Duty7p5pct_1s;
Resource.Parameters.simulateMode = 0;
save(filename);
VSX;
ice_dump_post_run;


%% 10. 第 8 站：B3_1s (6.0 MHz / 24 cyc / PRI 41 us / 10.02% / 1 s) — 10% 占空比直达点
% 直达电压：稳过复核直拉 6 V；抓该档故障原文直拉 8 V（昨日 7 V 触发 hwFault=1）
SetUpP9_4TSICE_B3_6MHz_24cyc_Duty10pct_1s;
Resource.Parameters.simulateMode = 0;
save(filename);
VSX;
ice_dump_post_run;


%% 11. 第 9 站（核心 5s 甜点测试）：B1_5s (6.0 MHz / 24 cyc / PRI 200 us / 2.06% / 5 s)
% 小步升压：1.6 -> 10 -> 15 -> 20 -> 25 -> 30 -> 35 V；紧盯 tpcPwr (%) 与 busV 是否稳态掉压，决定 60 s 选 B1 还是 A1
SetUpP9_4TSICE_B1_6MHz_24cyc_Duty2pct_5s;
Resource.Parameters.simulateMode = 0;
save(filename);
VSX;
ice_dump_post_run;


%% 11A. 60 s 耐受验证首选：B1_60s (6.0 MHz / 24 cyc / PRI 200 us / 2.06% / 60 s)
% 前提：%% 11 (B1_5s) 确认稳过且探头温升可控！电压取 B1_5s 稳过天花板的 85~90%，小步升至目标点跑满 60 s
SetUpP9_4TSICE_B1_6MHz_24cyc_Duty2pct_60s;
Resource.Parameters.simulateMode = 0;
save(filename);
VSX;
ice_dump_post_run;


%% 11B. 60 s 耐受验证备选 1：A1_60s (6.0 MHz / 24 cyc / PRI 590 us / 0.70% / 60 s)
% 适用：若 B1_5s 在较高电压掉电/近上限，用 A1_60s 在 A1_5s 稳过上限的 85~90%（如 16~18 V）跑满 60 s
SetUpP9_4TSICE_A1_6MHz_24cyc_590us_60s;
Resource.Parameters.simulateMode = 0;
save(filename);
VSX;
ice_dump_post_run;


%% 11C. 60 s 耐受验证备选 2：B2_60s (6.0 MHz / 24 cyc / PRI 82 us / 5.01% / 60 s)
% 适用：如需对比高占空比低压方案（5~6 V），确认探头温升可控后跑满 60 s
SetUpP9_4TSICE_B2_6MHz_24cyc_Duty5pct_60s;
Resource.Parameters.simulateMode = 0;
save(filename);
VSX;
ice_dump_post_run;


%% 12. 实验后原版 B 超成像复查（对照第 2 节照片，确认探头 64 通道无损伤）
SetUpP9_4TSICE_FlashAngles;
VSX;


%% 13. 结束实验并保存关闭 diary 日志（最后务必执行）
diary off;
fprintf('[DONE] 本轮测试已全部记录，请将桌面最新的 loaded_bench_formal_*.txt 拷贝至 U 盘带回。\n');
