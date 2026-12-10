% Hardware Dry-Run Diagnostic Driver D7: Hardware loop + returnToMatlab + dedicated sync (A1 PRI 590 us, empty-load, 1.6 V locked).
% Purpose: Verify real hardware timing (wall vs 5.015 s nominal), zero missed timeToNextAcq warnings at A1 PRI=590 us,
% mid-run manual Freeze stop, restart from freeze, and 24-cycle waveform compliance with NO probe connected.
% Safety locks:
%   (1) Resource.Parameters.simulateMode = 0 (real hardware sequencer timing)
%   (2) Resource.Parameters.fakeScanhead = 1 (requires NO transducer connected; VSX.m L2029-2040 clamps HV to min)
%   (3) TPC(1).maxHighVoltage = 1.6 and TPC(1).hv = 1.6 (explicitly locked to minimum 1.6 V in script)
% Shared A1 pulse timing: P9-4ULts, all 64 elements, focus 20 mm, 6.0 MHz, 24 cyc, PRI 590 us,
% 20 batches x 425 pulses = 8500 pulses (5.015 s nominal, 0.25075 s/batch).
% Offline construction only; VSX is intentionally commented out.

clear all

% Verify Verasonics Vantage NXT environment (must run `activate` first).
if isempty(which('computeTrans')) || isempty(which('computeTXDelays')) || ...
        isempty(which('computeRegions')) || isempty(which('computeTGCWaveform')) || ...
        isempty(which('vsv.seq.getBaseComp')) || isempty(which('VSX'))
    error('ICE_AG:VantageNotActivated', ...
        ['Verasonics Vantage NXT environment is not initialized. ' ...
         'Run cd(''<VantageNXT_root>''); activate; before executing this diagnostic script.']);
end

P.diagId = 'D7_HwDryRun_5s_A1_PRI590us';
P.startDepth = 0;
P.endDepth = 400;      % Acquisition depth in wavelengths
P.focusMm = 20;        % assumed target distance [mm]
P.steerDeg = 0;        % assumed azimuth steer [deg]
P.txFreqMHz = 6;       % existing_code_unverified transmit frequency [MHz]
P.halfCycleDuty = 1.0; % assumed B=1.0
P.txCycles = 24;       % assumed <25 cycles on Profile 1 (sysExtendBL=0; fallback 23 if equalize trips check)
P.priUs = 590;         % matches A1 high-power preset PRI [us]
P.batchPulses = 425;   % pulses per loop pass (0.25075 s nominal/batch for <0.3 s Freeze responsiveness)
P.numBatches = 20;     % total passes (loopCnt = 19 -> 20 passes = 8500 pulses -> 5.015 s nominal)
assert(P.numBatches - 1 <= 65536, 'ICE_AG:LoopCntOverflow', 'loopCnt exceeds 65536');
P.numPulses = P.numBatches * P.batchPulses;
P.nominalDurationS = (P.numPulses * P.priUs) / 1e6;
P.syncTimeoutUs = 2000000; % 2.0 s SW wait timeout (> 0.25075 s nominal batch duration)

% Specify system parameters (empty-load hardware dry-run).
Resource.Parameters.numTransmit = 128;
Resource.Parameters.numRcvChannels = 128;
Resource.Parameters.speedOfSound = 1540;
Resource.Parameters.speedCorrectionFactor = 1.0;
Resource.Parameters.verbose = 2;
Resource.Parameters.initializeOnly = 0;
Resource.Parameters.simulateMode = 0; % Real hardware timing mode (with fakeScanhead=1 & 1.6 V locked)
Resource.Parameters.fakeScanhead = 1; % Empty-load dry-run ONLY: confirm NO probe is connected before running!

% Specify Trans structure array.
Trans.name = 'P9-4ULts';
Trans.units = 'wavelengths';
Trans = computeTrans(Trans);
Trans.maxHighVoltage = 35;  % existing_code_unverified probe software cap (overridden to 1.6 V below for dry-run).
Trans.id = -1;

% Explicit TPC Profile 1 minimum-voltage safety lock for empty-load dry-run.
TPC(1).maxHighVoltage = 1.6;
TPC(1).hv = 1.6;

P.theta = -pi/4;
P.rayDelta = 2*(-P.theta);
P.aperture = 64*Trans.spacing;
P.radius = (P.aperture/2)/tan(-P.theta);

% Minimal PData retained for VSX loader compatibility.
PData(1).PDelta = [Trans.spacing, 0, 0.5];
PData(1).Size(1) = 10 + ceil((P.endDepth-P.startDepth)/PData(1).PDelta(3));
PData(1).Size(2) = 10 + ceil(2*(P.endDepth + P.radius)*sin(-P.theta)/PData(1).PDelta(1));
PData(1).Size(3) = 1;
PData(1).Origin = [-(PData(1).Size(2)/2)*PData(1).PDelta(1),0,P.startDepth];
PData(1).Region = struct(...
            'Shape',struct('Name','SectorFT', ...
            'Position',[0,0,0], ...
            'z',P.startDepth, ...
            'r',P.radius+P.endDepth, ...
            'angle',P.rayDelta, ...
            'steer',0));
PData(1).Region = computeRegions(PData(1));

% Minimal 1-frame RcvBuffer retained for VSX loader compatibility (8192 = 64*128).
Resource.RcvBuffer(1).datatype = 'int16';
Resource.RcvBuffer(1).rowsPerFrame = 8192;
Resource.RcvBuffer(1).colsPerFrame = Resource.Parameters.numRcvChannels;
Resource.RcvBuffer(1).numFrames = 1;

% Specify TW structure array.
TW.type = 'parametric';
TW.Parameters = [P.txFreqMHz, P.halfCycleDuty, 2*P.txCycles, 1];

% Specify TX structure array.
TX = struct('waveform', 1, ...
            'Origin', [0.0,0.0,0.0], ...
            'focus', P.focusMm/(Resource.Parameters.speedOfSound/1000/Trans.frequency), ...
            'Steer', [P.steerDeg*pi/180,0.0], ...
            'Apod', ones(1,64), ...
            'Delay', zeros(1,64));
TX.Delay = computeTXDelays(TX);

% Minimal unused Receive and TGC retained for VSX loader compatibility.
maxAcqLength = ceil(sqrt(P.aperture^2 + P.endDepth^2 - 2*P.aperture*P.endDepth*cos(P.theta-pi/2)) - P.startDepth);
wlsPer128 = 128/(4*2);
Receive = struct('Apod', ones(1,64), ...
                 'startDepth', P.startDepth, ...
                 'endDepth', P.startDepth + wlsPer128*ceil(maxAcqLength/wlsPer128), ...
                 'TGC', 1, ...
                 'bufnum', 1, ...
                 'framenum', 1, ...
                 'acqNum', 1, ...
                 'sampleMode', 'NS200BW', ...
                 'demodFrequency', 12, ...
                 'mode', 0, ...
                 'callMediaFunc', 0);

TGC.CntrlPts = [0,431,450,603,637,749,921,944];
TGC.rangeMax = P.endDepth;
TGC.Waveform = computeTGCWaveform(TGC);

% Event-driven External Process functions for real hardware timing & Freeze observability.
Process(1).classname = 'External';
Process(1).method = 'diagOnStart';
Process(1).Parameters = {'srcbuffer','none'};

Process(2).classname = 'External';
Process(2).method = 'diagOnBatch';
Process(2).Parameters = {'srcbuffer','none'};

Process(3).classname = 'External';
Process(3).method = 'diagOnEnd';
Process(3).Parameters = {'srcbuffer','none'};

% D7 SeqControl: timeToNextAcq + loopCnt + loopTst + returnToMatlab + sync + stop.
% Note: timeToNextAcq omits 'ignore' intentionally so any hardware timing slip at 590 us PRI is reported visibly.
SeqControl(1).command = 'timeToNextAcq';
SeqControl(1).argument = P.priUs;
SeqControl(2).command = 'loopCnt';
SeqControl(2).argument = P.numBatches - 1; % loopTst runs (argument + 1) = P.numBatches passes
SeqControl(3).command = 'loopTst';
SeqControl(3).argument = 3;                % jump back to Event(3), first TX in batch
SeqControl(4).command = 'returnToMatlab';
SeqControl(4).argument = [];
SeqControl(5).command = 'sync';
SeqControl(5).argument = P.syncTimeoutUs;
SeqControl(6).command = 'stop';
SeqControl(6).argument = [];

% Event sequence:
%   Event(1): Diag start log
%   Event(2): loopCnt(numBatches - 1)
%   Event(3 .. batchPulses+1): intra-batch TX events with timeToNextAcq (590 us)
%   Event(batchPulses+2): last TX in batch (seqControl=0 to avoid false missed-TTNA across sync+RTM)
%   Event(batchPulses+3): sync (separate from timeToNextAcq)
%   Event(batchPulses+4): Diag batch log + returnToMatlab
%   Event(batchPulses+5): loopTst(3)
%   Event(batchPulses+6): Diag end log + final sync
%   Event(batchPulses+7): stop
Event = repmat(struct('info', 'Diag TX', ...
                      'tx', 1, ...
                      'rcv', 0, ...
                      'recon', 0, ...
                      'process', 0, ...
                      'seqControl', 1), 1, P.batchPulses + 7);
Event(1) = struct('info', 'Diag start log', 'tx', 0, 'rcv', 0, 'recon', 0, 'process', 1, 'seqControl', 0);
Event(2) = struct('info', 'Set loop count', 'tx', 0, 'rcv', 0, 'recon', 0, 'process', 0, 'seqControl', 2);
Event(P.batchPulses + 2).seqControl = 0;
Event(P.batchPulses + 3) = struct('info', 'Sync HW and SW sequencers', 'tx', 0, 'rcv', 0, 'recon', 0, 'process', 0, 'seqControl', 5);
Event(P.batchPulses + 4) = struct('info', 'Diag batch log + returnToMatlab', 'tx', 0, 'rcv', 0, 'recon', 0, 'process', 2, 'seqControl', 4);
Event(P.batchPulses + 5) = struct('info', 'Test loop count', 'tx', 0, 'rcv', 0, 'recon', 0, 'process', 0, 'seqControl', 3);
Event(P.batchPulses + 6) = struct('info', 'Diag end log + final sync', 'tx', 0, 'rcv', 0, 'recon', 0, 'process', 3, 'seqControl', 5);
Event(P.batchPulses + 7) = struct('info', 'stop', 'tx', 0, 'rcv', 0, 'recon', 0, 'process', 0, 'seqControl', 6);

% External function bindings.
EF(1).Function = vsv.seq.function.ExFunctionDef('diagOnStart', @diagOnStart);
EF(2).Function = vsv.seq.function.ExFunctionDef('diagOnBatch', @diagOnBatch);
EF(3).Function = vsv.seq.function.ExFunctionDef('diagOnEnd', @diagOnEnd);

% Save .mat under active <VantageNXT_root>/MatFiles.
vantageRoot = fileparts(which('VSX'));
matDir = fullfile(vantageRoot, 'MatFiles');
if ~exist(matDir, 'dir')
    mkdir(matDir);
end
filename = fullfile(matDir, 'SetUpP9_4TSICE_Diag_D7_HwDryRun_5s_A1_PRI590us');
save(filename);

fprintf('[INIT] Verasonics environment ready (%s)\n', vantageRoot);
fprintf('[MODE] %s saved: simulateMode=%d, fakeScanhead=%d, TPC(1).hv=%.1f V (max %.1f V), Events=%d, loopCnt=%d, nominal=%.3f s\n', ...
    P.diagId, Resource.Parameters.simulateMode, Resource.Parameters.fakeScanhead, ...
    TPC(1).hv, TPC(1).maxHighVoltage, numel(Event), SeqControl(2).argument, P.nominalDurationS);
fprintf('[SAVE] %s.mat\n', filename);
fprintf('[SAFETY] Verify NO probe is connected (or probe is water-coupled if attached) BEFORE running VSX!\n');
fprintf('[NEXT] Run VSX to execute D7 empty-load A1-PRI hardware timing test (check wall ~5.015 s, mid-run Freeze, and 0 missed TTNA).\n');
% VSX; % Intentionally disabled; run VSX manually after physical no-probe check.

%% **** External diagnostic callback functions ****

function diagOnStart(varargin)
    P = evalin('base', 'P');
    simMode = evalin('base', 'Resource.Parameters.simulateMode');
    hv = evalin('base', 'TPC(1).hv');
    if evalin('base', 'exist(''VDAS'',''var'')')
        vdasFlag = evalin('base', 'VDAS');
    else
        vdasFlag = -1;
    end
    state = struct('diagId', P.diagId, ...
                   'startTic', tic, ...
                   'batchCount', 0, ...
                   'batchWallS', [], ...
                   'batchDeltaS', [], ...
                   'freezeObserved', false, ...
                   'simModeInitial', simMode, ...
                   'simModeChanged', false, ...
                   'maxHvObserved', hv, ...
                   'endReached', false);
    assignin('base', 'iceDiagState', state);
    fprintf('[MODE] simulateMode=%d, VDAS=%d, TPC(1).hv=%.2f V\n', simMode, vdasFlag, hv);
    if simMode ~= 0
        fprintf(2, '[WARN] simulateMode is %d (expected 0 for hardware dry-run)!\n', simMode);
    end
    if vdasFlag ~= 1
        fprintf(2, '[WARN] VDAS is %d (hardware host may not be active; timing may fall back to Simulator)!\n', vdasFlag);
    end
    if hv > 2.0
        fprintf(2, '[WARN] TPC(1).hv=%.2f V exceeds 2.0 V dry-run safety lock!\n', hv);
    end
    fprintf('[START] %s started | targetBatches=%d x %d pulses | PRI=%d us | nominal=%.3f s\n', ...
        P.diagId, P.numBatches, P.batchPulses, P.priUs, P.nominalDurationS);
end

function diagOnBatch(varargin)
    P = evalin('base', 'P');
    state = evalin('base', 'iceDiagState');
    prevWall = 0;
    if ~isempty(state.batchWallS)
        prevWall = state.batchWallS(end);
    end
    state.batchCount = state.batchCount + 1;
    wallS = toc(state.startTic);
    dtS = wallS - prevWall;
    state.batchWallS(end+1) = wallS;
    state.batchDeltaS(end+1) = dtS;
    simMode = evalin('base', 'Resource.Parameters.simulateMode');
    hv = evalin('base', 'TPC(1).hv');
    if hv > state.maxHvObserved
        state.maxHvObserved = hv;
    end
    if evalin('base', 'exist(''freeze'',''var'')')
        frz = evalin('base', 'freeze');
    else
        frz = -1;
    end
    if frz == 1
        state.freezeObserved = true;
    end
    if simMode ~= state.simModeInitial
        state.simModeChanged = true;
    end
    assignin('base', 'iceDiagState', state);
    cumPulses = state.batchCount * P.batchPulses;
    nomS = (cumPulses * P.priUs) / 1e6;
    fprintf('[PROGRESS] %s Batch %d/%d | cumPulses=%d | wall=%.3f s (dt=%.3f s) | nominal=%.3f s | freeze=%d | simMode=%d | hv=%.2f V\n', ...
        P.diagId, state.batchCount, P.numBatches, cumPulses, wallS, dtS, nomS, frz, simMode, hv);
    if frz == 1
        fprintf('[CONTROL] Freeze flag observed in base workspace (freeze=1)\n');
    end
    if simMode ~= 0
        fprintf(2, '[WARN] simulateMode changed to %d during run (expected 0)!\n', simMode);
    end
    if hv > 2.0
        fprintf(2, '[WARN] TPC(1).hv=%.2f V exceeds 2.0 V dry-run safety lock!\n', hv);
    end
end

function diagOnEnd(varargin)
    P = evalin('base', 'P');
    state = evalin('base', 'iceDiagState');
    wallS = toc(state.startTic);
    state.endReached = true;
    state.endWallS = wallS;
    assignin('base', 'iceDiagState', state);
    cumPulses = state.batchCount * P.batchPulses;
    fprintf('[END] %s reached end event | batches=%d/%d | cumPulses=%d | wall=%.3f s | nominal=%.3f s | maxHv=%.2f V\n', ...
        P.diagId, state.batchCount, P.numBatches, cumPulses, wallS, P.nominalDurationS, state.maxHvObserved);
    fprintf('[STOP] Executing SeqControl ''stop'' next (expected to freeze VSX).\n');
end
