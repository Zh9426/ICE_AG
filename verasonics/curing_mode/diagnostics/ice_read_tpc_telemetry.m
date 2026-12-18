function tel = ice_read_tpc_telemetry(mode)
% ice_read_tpc_telemetry  Read-only snapshot of Vantage NXT TPC power, bus voltage, current, temp, and fault registers.
%   tel = ice_read_tpc_telemetry()       -> 'fast' mode (busV + power monitors + txBus + replenish current)
%   tel = ice_read_tpc_telemetry('full') -> 'full' mode (also limits, setpoints, temps, 12V rail, status/error regs)
%
% Uses only read-only Java HAL calls (PowerController & Memory.peekReg with BrdId.tpc).
% Never pokes hardware or triggers Faults.getFirstFault() (safe to call mid-run and post-run).

    if nargin < 1 || isempty(mode)
        mode = 'fast';
    end

    tel = struct( ...
        'ok', false, ...
        'mode', char(mode), ...
        'errMsg', '', ...
        'vOff', NaN, ...
        'busV', NaN, ...
        'tpcPwrRaw', NaN, ...
        'tpcPwrLimRaw', NaN, ...
        'tpcPwrPct', NaN, ...
        'oemPwrRaw', NaN, ...
        'oemPwrLimRaw', NaN, ...
        'oemPwrPct', NaN, ...
        'txBusAdcRaw', NaN, ...
        'setWrapRaw', NaN, ...
        'p1SetVRaw', NaN, ...
        'p1LimVRaw', NaN, ...
        'replCurrRaw', NaN, ...
        'replDeltaRaw', NaN, ...
        'sepicTempRaw', NaN, ...
        'subTempRaw', NaN, ...
        'sys12ICurrRaw', NaN, ...
        'sys12VInRaw', NaN, ...
        'tpcStatusRaw', NaN, ...
        'profCtrlRaw', NaN, ...
        'errCauseRaw', NaN, ...
        'errExpRaw', NaN, ...
        'hvMuxErrRaw', NaN);

    try
        vObj = com.verasonics.hal.hardware.Hardware.getVantageObject();
        if isempty(vObj)
            tel.errMsg = 'getVantageObject empty';
            return;
        end
        jv = vObj.getJVantage();
        if isempty(jv)
            tel.errMsg = 'getJVantage empty';
            return;
        end

        tpcBrd = jv.boards().tpcBoard();
        pc = tpcBrd.powerController();
        brdId = tpcBrd.brdId();
        mem = jv.memory();

        try
            tel.vOff = double(pc.isVoltageOff());
        catch
        end
        try
            tel.busV = double(pc.filteredBusVoltageValue(false));
        catch
        end

        tel.oemPwrRaw = localPeek(mem, brdId, 48);   % 0x30 oemPowerMonitor
        tel.tpcPwrRaw = localPeek(mem, brdId, 50);   % 0x32 tpcPowerMonitor
        tel.txBusAdcRaw = localPeek(mem, brdId, 118);% 0x76 txBusVoltage
        tel.replCurrRaw = localPeek(mem, brdId, 120);% 0x78 txBusReplenishStageCurrent

        if strcmpi(tel.mode, 'full')
            tel.oemPwrLimRaw = localPeek(mem, brdId, 49);  % 0x31 oemPowerLimit
            tel.tpcPwrLimRaw = localPeek(mem, brdId, 51);  % 0x33 tpcPowerLimit
            tel.tpcStatusRaw = localPeek(mem, brdId, 2);   % 0x02 tpcStatus
            tel.profCtrlRaw = localPeek(mem, brdId, 32);   % 0x20 profileControl
            tel.p1SetVRaw = localPeek(mem, brdId, 33);     % 0x21 setProfile1TxBusVoltage
            tel.p1LimVRaw = localPeek(mem, brdId, 38);     % 0x26 setProfile1LimitVoltage
            tel.setWrapRaw = localPeek(mem, brdId, 122);   % 0x7A txBusSetpointWrapback
            tel.replDeltaRaw = localPeek(mem, brdId, 119); % 0x77 txBusReplenishStageDelta
            tel.sepicTempRaw = localPeek(mem, brdId, 16);  % 0x10 txBusSepicTemp
            tel.subTempRaw = localPeek(mem, brdId, 18);    % 0x12 txSubstrateTempGen4
            tel.sys12ICurrRaw = localPeek(mem, brdId, 112);% 0x70 system12VoltCurrent
            tel.sys12VInRaw = localPeek(mem, brdId, 113);  % 0x71 system12VoltsIn
            tel.errCauseRaw = localPeek(mem, brdId, 14);   % 0x0E errorCause
            tel.errExpRaw = localPeek(mem, brdId, 62);     % 0x3E errorExpansion
            tel.hvMuxErrRaw = localPeek(mem, brdId, 78);   % 0x4E hvMuxErrors

            if ~isnan(tel.tpcPwrLimRaw) && tel.tpcPwrLimRaw > 0 && ~isnan(tel.tpcPwrRaw)
                tel.tpcPwrPct = 100.0 * tel.tpcPwrRaw / tel.tpcPwrLimRaw;
            end
            if ~isnan(tel.oemPwrLimRaw) && tel.oemPwrLimRaw > 0 && ~isnan(tel.oemPwrRaw)
                tel.oemPwrPct = 100.0 * tel.oemPwrRaw / tel.oemPwrLimRaw;
            end
        end

        tel.ok = ~isnan(tel.busV) || ~isnan(tel.tpcPwrRaw);
    catch ME
        tel.errMsg = char(ME.message);
    end
end

function val = localPeek(mem, brdId, regOff)
% localPeek  Safely read a single TPC FPGA register via Memory.peekReg.
    val = NaN;
    try
        val = double(mem.peekReg(brdId, int32(regOff)));
    catch
    end
end
