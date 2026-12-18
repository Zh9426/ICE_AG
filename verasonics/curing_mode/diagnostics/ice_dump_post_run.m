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

    if hasState && isfield(st, 'tpcTelemetryOk') && st.tpcTelemetryOk
        tpcPct = NaN;
        if isfield(st, 'tpcPwrLimRaw') && ~isnan(st.tpcPwrLimRaw) && st.tpcPwrLimRaw > 0 && ~isnan(st.maxTpcPwrRaw)
            tpcPct = 100.0 * st.maxTpcPwrRaw / st.tpcPwrLimRaw;
        end
        oemPct = NaN;
        if isfield(st, 'oemPwrLimRaw') && ~isnan(st.oemPwrLimRaw) && st.oemPwrLimRaw > 0 && ~isnan(st.maxOemPwrRaw)
            oemPct = 100.0 * st.maxOemPwrRaw / st.oemPwrLimRaw;
        end
        fprintf('[TPC_PEAK] samples=%d | busV=[%.2f, %.2f] V (last=%.2f V) | maxTpcPwr=%.0f/%.0f (%.1f%%) | maxOemPwr=%.0f/%.0f (%.1f%%) | maxReplI=%.0f | startTempRaw=(%.0f,%.0f)\n', ...
            st.busSamples, st.minBusV, st.maxBusV, st.lastBusV, ...
            st.maxTpcPwrRaw, st.tpcPwrLimRaw, tpcPct, ...
            st.maxOemPwrRaw, st.oemPwrLimRaw, oemPct, ...
            st.maxReplCurrRaw, st.startSepicTempRaw, st.startSubTempRaw);
    end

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
            try
                f0 = com.verasonics.hal.faults.Faults.getFirstFault();
                localDumpFaultObj('FAULT_FIRST', f0);
            catch ME_f0
                fprintf('[FAULT_FIRST] unavailable (%s)\n', localToChar(ME_f0.message));
            end
        end
    catch ME
        fprintf('[FAULT] query failed (%s)\n', localToChar(ME.message));
    end

    try
        vObj = com.verasonics.hal.hardware.Hardware.getVantageObject();
        if ~isempty(vObj)
            jv = vObj.getJVantage();
            vf = jv.faults();
            hasF = double(vf.hasFaults());
            numF = double(vf.getNumFaults());
            numCached = double(vf.getNumCachedFaults());
            fprintf('[FAULT_VF] hasFaults=%d | numFaults=%d | numCached=%d\n', hasF, numF, numCached);
            totalCheck = max(numF, numCached);
            if totalCheck > 0
                try
                    fl = vf.getLastFault();
                    localDumpFaultObj('FAULT_LAST', fl);
                catch ME_fl
                    fprintf('[FAULT_LAST] unavailable (%s)\n', localToChar(ME_fl.message));
                end
                maxIdx = min(totalCheck, 10) - 1;
                for idx = 0:maxIdx
                    try
                        fi = vf.getFaultAtIndex(idx);
                        localDumpFaultObj(sprintf('FAULT_IDX_%d', idx), fi);
                    catch ME_fi
                        fprintf('[FAULT_IDX_%d] unavailable (%s)\n', idx, localToChar(ME_fi.message));
                    end
                end
            end
        else
            fprintf('[FAULT_VF] getVantageObject returned empty\n');
        end
    catch ME
        fprintf('[FAULT_VF] unavailable (%s)\n', localToChar(ME.message));
    end

    try
        vObj = com.verasonics.hal.hardware.Hardware.getVantageObject();
        if ~isempty(vObj)
            jv = vObj.getJVantage();
            pc = jv.boards().tpcBoard().powerController();
            vOff = double(pc.isVoltageOff());
            busV = double(pc.filteredBusVoltageValue(false));
            fprintf('[TPC_BUS] isVoltageOff=%d | filteredBusV=%.2f V\n', vOff, busV);
        end
    catch ME
        fprintf('[TPC_BUS] unavailable (%s)\n', localToChar(ME.message));
    end

    if exist('ice_read_tpc_telemetry', 'file') == 2
        try
            tr = ice_read_tpc_telemetry('full');
            if tr.ok
                fprintf('[TPC_REG] status=%s profCtrl=%s | tpcPwr=%.0f/%.0f oemPwr=%.0f/%.0f | txV=%.0f setWrap=%.0f p1Set=%.0f p1Lim=%.0f | repl(I=%.0f,d=%.0f) | sys12(I=%.0f,V=%.0f) | temp(sepic=%.0f,sub=%.0f) | err(cause=%s,exp=%s,mux=%s)\n', ...
                    localHex16(tr.tpcStatusRaw), localHex16(tr.profCtrlRaw), ...
                    tr.tpcPwrRaw, tr.tpcPwrLimRaw, tr.oemPwrRaw, tr.oemPwrLimRaw, ...
                    tr.txBusAdcRaw, tr.setWrapRaw, tr.p1SetVRaw, tr.p1LimVRaw, ...
                    tr.replCurrRaw, tr.replDeltaRaw, tr.sys12ICurrRaw, tr.sys12VInRaw, ...
                    tr.sepicTempRaw, tr.subTempRaw, ...
                    localHex16(tr.errCauseRaw), localHex16(tr.errExpRaw), localHex16(tr.hvMuxErrRaw));
            end
        catch ME_tr
            fprintf('[TPC_REG] unavailable (%s)\n', localToChar(ME_tr.message));
        end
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

function localDumpFaultObj(tag, fObj)
% localDumpFaultObj  Extract FaultId and report text from com.vsv.hal.Fault safely.
    if isempty(fObj)
        fprintf('[%s] <empty>\n', tag);
        return;
    end
    idStr = '<no-id>';
    try
        idStr = localToChar(fObj.id());
    catch
    end
    repStr = '';
    try
        repStr = localToChar(fObj.getReports());
    catch
        try
            if isprop(fObj, 'faultReport') || isfield(fObj, 'faultReport')
                repStr = localToChar(fObj.faultReport);
            end
        catch
        end
    end
    if isempty(repStr)
        repStr = localToChar(fObj);
    end
    fprintf('[%s] id=%s | reports=%s\n', tag, idStr, repStr);
end

function hexStr = localHex16(val)
% localHex16  Format a scalar register reading as 16-bit hex, or 'N/A' when NaN.
    if isempty(val) || isnan(val)
        hexStr = 'N/A';
    else
        hexStr = sprintf('0x%04X', bitand(round(val), 65535));
    end
end
