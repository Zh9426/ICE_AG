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
        nf = com.verasonics.hal.faults.Faults.getNumberOfFaults();
        fprintf('[FAULT] faultCondition=%s | numFaults=%d\n', char(fc.toString()), nf);
        if nf > 0
            f0 = com.verasonics.hal.faults.Faults.getFirstFault();
            fprintf('[FAULT_REPORT] %s\n', char(f0.faultReport));
        end
    catch ME
        fprintf('[FAULT] HAL query skipped or unavailable (%s)\n', ME.message);
    end
end
