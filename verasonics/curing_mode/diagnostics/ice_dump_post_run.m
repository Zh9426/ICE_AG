function ice_dump_post_run()
% ice_dump_post_run  Dump post-VSX preset state, TPC limit, and Java HAL fault report into diary.
% Safe to run whether VSX exited normally via Freeze/stop or exited early on hardware fault.

    hasState = evalin('base', 'exist(''icePresetState'',''var'')');
    if hasState
        st = evalin('base', 'icePresetState');
        pid = char(st.presetId);
        endR = st.endReached;
        bCnt = st.batchCount;
        frzObs = st.freezeObserved;
        maxHv = st.maxHvObserved;
        simChg = st.simModeChanged;
    else
        pid = 'N/A';
        endR = -1;
        bCnt = -1;
        frzObs = -1;
        maxHv = NaN;
        simChg = -1;
    end

    if evalin('base', 'exist(''isHwInFaultState'',''var'')')
        hwFault = double(evalin('base', 'isHwInFaultState'));
    else
        hwFault = -1;
    end

    if evalin('base', 'exist(''vsExit'',''var'')')
        vExit = double(evalin('base', 'vsExit'));
    else
        vExit = -1;
    end

    if evalin('base', 'exist(''TPC'',''var'')') && evalin('base', '~isempty(TPC)')
        hvNow = evalin('base', 'TPC(1).hv');
        hvLim = evalin('base', 'TPC(1).highVoltageLimit');
        hvMax = evalin('base', 'TPC(1).maxHighVoltage');
    else
        hvNow = NaN;
        hvLim = NaN;
        hvMax = NaN;
    end

    fprintf('[POST] id=%s | hwFault=%d | vsExit=%d | endReached=%d | batches=%d | freezeObs=%d | simChg=%d | hv=%.2f/%.2f (max %.1f V) | maxHvObs=%.2f V\n', ...
        pid, hwFault, vExit, endR, bCnt, frzObs, simChg, hvNow, hvLim, hvMax, maxHv);

    try
        fc = com.verasonics.hal.hardware.Hardware.getFaultCondition();
        fcStr = localToChar(fc);
        isNone = double(fc == com.verasonics.hal.hardware.FaultConditionResult.none);
        fprintf('[FAULT_COND] faultCondition=%s | isNone=%d\n', fcStr, isNone);
    catch ME
        fprintf('[FAULT_COND] unavailable (%s)\n', localToChar(ME.message));
    end

    try
        nf = double(com.verasonics.hal.faults.Faults.getNumberOfFaults());
        fprintf('[FAULT] numFaults=%d\n', nf);
        if nf > 0
            f0 = com.verasonics.hal.faults.Faults.getFirstFault();
            fprintf('[FAULT_REPORT] %s\n', localToChar(f0.faultReport));
            try
                detailStr = strtrim(evalc('disp(f0)'));
                fprintf('[FAULT_DETAIL] %s\n', localToChar(detailStr));
            catch ME_det
                fprintf('[FAULT_DETAIL] unavailable (%s)\n', localToChar(ME_det.message));
            end
            if nf > 1
                try
                    if ismethod('com.verasonics.hal.faults.Faults', 'getLastFault')
                        fLast = com.verasonics.hal.faults.Faults.getLastFault();
                        fprintf('[FAULT_LAST_REPORT] %s\n', localToChar(fLast.faultReport));
                    end
                catch ME_last
                    fprintf('[FAULT_LAST_REPORT] unavailable (%s)\n', localToChar(ME_last.message));
                end
            end
        end
    catch ME
        fprintf('[FAULT] query failed (%s)\n', localToChar(ME.message));
    end

    try
        if evalin('base', 'exist(''hwEventHandler'',''var'')')
            h = evalin('base', 'hwEventHandler');
            errOcc = double(h.didErrorEventOccur());
            nErr = double(h.getNumErrorEvents());
            warnOcc = double(h.didWarnEventOccur());
            nWarn = double(h.getNumWarnEvents());
            fprintf('[HW_EVT] errOccurred=%d | numErr=%d | warnOccurred=%d | numWarn=%d\n', ...
                errOcc, nErr, warnOcc, nWarn);
            if nErr > 0
                for k = 1:nErr
                    try
                        ev = h.getErrorEventAtIndex(k - 1);
                        fprintf('[HW_EVT_ERR] #%d: %s\n', k, localToChar(ev));
                    catch ME_ev
                        fprintf('[HW_EVT_ERR] #%d unavailable (%s)\n', k, localToChar(ME_ev.message));
                    end
                end
            end
        else
            fprintf('[HW_EVT] hwEventHandler not present in base workspace\n');
        end
    catch ME
        fprintf('[HW_EVT] query failed (%s)\n', localToChar(ME.message));
    end

    try
        [c, s, pid] = vsv.vsx.getConnectorInfo();
        for k = 1:numel(pid)
            fprintf('[POST_PROBE] conn%d connected=%d | selected=%d | probeId=%d (0x%X)\n', ...
                k, c(k), s(k), pid(k), pid(k));
        end
    catch ME
        fprintf('[POST_PROBE] unavailable (%s)\n', localToChar(ME.message));
    end
end

function str = localToChar(val)
% localToChar  Safely convert MATLAB enums, strings, Java objects, or multi-line text to a single-line char vector.
    if isempty(val)
        str = '<empty>';
        return;
    end
    str = '';
    try
        str = char(val);
    catch
        try
            str = char(string(val));
        catch
            try
                str = char(val.toString());
            catch
                try
                    str = strtrim(evalc('disp(val)'));
                catch
                    str = class(val);
                end
            end
        end
    end
    if size(str, 1) > 1
        rows = cellstr(str);
        str = char(strjoin(rows, ' | '));
    end
    str = strtrim(regexprep(str, '[\r\n]+', ' | '));
end
