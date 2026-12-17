function ice_check_probe()
% ice_check_probe  Query Vantage NXT probe connector presence and EEPROM ID.
% Calls vsv.vsx.getConnectorInfo() without modifying hardware state.

    if isempty(which('vsv.vsx.getConnectorInfo')) || isempty(which('computeTrans'))
        error('ICE_AG:VantageNotActivated', ...
            'Please run cd(''<VantageNXT_root>''); activate; first.');
    end

    try
        [connected, selected, probeId] = vsv.vsx.getConnectorInfo();
        for k = 1:numel(probeId)
            if probeId(k) ~= -1
                try
                    pname = computeTrans(probeId(k));
                catch
                    pname = 'computeTrans_error';
                end
                fprintf('[PROBE] Connector %d | connected=%d | selected=%d | probeId=%d (0x%X) | name=%s\n', ...
                    k, connected(k), selected(k), probeId(k), probeId(k), char(pname));
            else
                fprintf('[PROBE] Connector %d | connected=%d | selected=%d | probeId=-1 (no EEPROM / unreadable)\n', ...
                    k, connected(k), selected(k));
            end
        end
        fprintf('[PROBE_HINT] connected: 1=probe attached, 0=open, -1=no disconnect sensing on UTA/adapter.\n');
    catch ME
        fprintf(2, '[PROBE_ERR] getConnectorInfo failed: %s\n', ME.message);
    end
end
