% Standby Profile 1 preset: High-duty step B3 (6.0 MHz, 24 cyc, PRI=41 us / 24.4 kHz, ~10.02% duty; exceeds 50-ohm/ch budget) | Duration: 60 s (1464000 pulses -> 60.024 s).
% Minimal-diff all-64-element high-power TX adaptation of
% VantageNXT-2.3.2-p2/XJD/SetUpP9_4TSICE_FlashAngles.m.
% Uses TPC Profile 1 (<25 cycles, sysExtendBL=0) because systemInfo.txt
% (TMWS0204) lists no Extended Transmit or HIFU license.
% Probe ratings, actual acoustic output, thermal rise, and curing remain unknown.
% Offline construction only: simulateMode=1 and VSX is disabled.

clear all

% Verify Verasonics Vantage NXT environment (must run `activate` first).
if isempty(which('computeTrans')) || isempty(which('computeTXDelays')) || ...
        isempty(which('computeRegions')) || isempty(which('computeTGCWaveform')) || ...
        isempty(which('vsv.seq.getBaseComp')) || isempty(which('VSX'))
    error('ICE_AG:VantageNotActivated', ...
        ['Verasonics Vantage NXT environment is not initialized. ' ...
         'Run cd(''<VantageNXT_root>''); activate; before executing this preset script.']);
end

P.presetId = 'SetUpP9_4TSICE_B3_6MHz_24cyc_Duty10pct_60s';
P.startDepth = 0;
P.endDepth = 400;     % Acquisition depth in wavelengths
P.focusMm = 20;       % assumed target distance [mm]; 20 mm research target
P.steerDeg = 0;       % assumed azimuth steer [deg] in x-z plane
P.txFreqMHz = 6;      % existing_code_unverified transmit frequency [MHz]
P.halfCycleDuty = 1.0;% assumed B=1.0 max fundamental output (vs 0.67 imaging)
P.txCycles = 24;      % assumed max <25 cycles on Profile 1 (sysExtendBL=0; fallback 23 if equalize trips check)
P.priUs = 41;        % assumed PRI [us] (~9.66-9.94 W avg supply into assumed 50+5 ohm at 35 V, near ~10 W Profile 1 limit)
P.totalDurationS = 60; % assumed finite exposure duration [s] before automatic stop
P.batchPulses = 1220;  % TX pulses per hardware loop pass
numBatches = max(1, round((P.totalDurationS * 1e6) / (P.batchPulses * P.priUs)));
assert(numBatches - 1 <= 65536, 'SetUpP9_4TSICE_B3_6MHz_24cyc_Duty10pct_60s:LoopCntOverflow', ...
    'loopCnt argument (%d) exceeds 65536; increase P.batchPulses or P.priUs.', numBatches - 1);
P.numBatches = numBatches;
P.numPulses = P.numBatches * P.batchPulses; % 1464000 pulses -> 60.024 s
P.nominalDurationS = (P.numPulses * P.priUs) / 1e6;
P.reportEveryBatches = 20;
P.syncTimeoutUs = 2000000; % 2.0 s SW wait timeout (> batch duration)

% Specify system parameters.
Resource.Parameters.numTransmit = 128;  % number of transmit channels.
Resource.Parameters.numRcvChannels = 128;  % number of receive channels.
Resource.Parameters.speedOfSound = 1540;
Resource.Parameters.speedCorrectionFactor = 1.0;
Resource.Parameters.verbose = 2;
Resource.Parameters.initializeOnly = 0;
Resource.Parameters.simulateMode = 1; % Offline default; set 0 only after bench checks.

% Specify Trans structure array.
Trans.name = 'P9-4ULts';
Trans.units = 'wavelengths'; % required in Gen3 to prevent default to mm units
Trans = computeTrans(Trans);
Trans.maxHighVoltage = 35;  % existing_code_unverified software cap; probe rating unknown.
Trans.id = -1;

% Explicit TPC Profile 1 limits (no Extended Transmit / HIFU license in systemInfo.txt).
TPC(1).maxHighVoltage = Trans.maxHighVoltage;
TPC(1).hv = 1.6; % Safe startup voltage; ramp manually in VSX only after bench checks.

P.theta = -pi/4;
P.rayDelta = 2*(-P.theta);
P.aperture = 64*Trans.spacing; % P.aperture in wavelengths
P.radius = (P.aperture/2)/tan(-P.theta); % dist. to virt. apex

% Minimal PData retained for VSX loader compatibility (no imaging/recon events run).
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

% Minimal 1-frame RcvBuffer retained for VSX loader compatibility (8192 = 64*128; endDepth=400 at 6.5 MHz / NS200BW needs ~6144 samples).
Resource.RcvBuffer(1).datatype = 'int16';
Resource.RcvBuffer(1).rowsPerFrame = 8192;
Resource.RcvBuffer(1).colsPerFrame = Resource.Parameters.numRcvChannels;
Resource.RcvBuffer(1).numFrames = 1;

% Specify TW structure array (<25 cycles keeps sysExtendBL=0 on TPC Profile 1).
TW.type = 'parametric';
TW.Parameters = [P.txFreqMHz, P.halfCycleDuty, 2*P.txCycles, 1];

% Specify TX structure array (all 64 elements focused at P.focusMm, steered by P.steerDeg).
TX = struct('waveform', 1, ...
            'Origin', [0.0,0.0,0.0], ...
            'focus', P.focusMm/(Resource.Parameters.speedOfSound/1000/Trans.frequency), ...
            'Steer', [P.steerDeg*pi/180,0.0], ...
            'Apod', ones(1,64), ...
            'Delay', zeros(1,64));
TX.Delay = computeTXDelays(TX);

% Minimal unused Receive and TGC retained for VSX loader compatibility (never scheduled).
maxAcqLength = ceil(sqrt(P.aperture^2 + P.endDepth^2 - 2*P.aperture*P.endDepth*cos(P.theta-pi/2)) - P.startDepth);
wlsPer128 = 128/(4*2); % wavelengths in 128 samples for 4 samplesPerWave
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

% Event-driven External Process functions for real-time pulse count & Freeze observability.
Process(1).classname = 'External';
Process(1).method = 'presetOnStart';
Process(1).Parameters = {'srcbuffer','none'};

Process(2).classname = 'External';
Process(2).method = 'presetOnBatch';
Process(2).Parameters = {'srcbuffer','none'};

Process(3).classname = 'External';
Process(3).method = 'presetOnEnd';
Process(3).Parameters = {'srcbuffer','none'};

% Specify SeqControl and finite hardware-looped TX-only Event sequence (D7-verified sync + returnToMatlab + stop).
SeqControl(1).command = 'timeToNextAcq';
SeqControl(1).argument = P.priUs;
SeqControl(2).command = 'loopCnt';
SeqControl(2).argument = numBatches - 1; % loopTst runs (argument + 1) = numBatches total passes
SeqControl(3).command = 'loopTst';
SeqControl(3).argument = 3;              % jump back to Event(3), the first TX event in the batch
SeqControl(4).command = 'returnToMatlab';
SeqControl(4).argument = [];
SeqControl(5).command = 'sync';
SeqControl(5).argument = P.syncTimeoutUs;
SeqControl(6).command = 'stop';
SeqControl(6).argument = [];

% Event sequence:
%   Event(1): Start log
%   Event(2): loopCnt(numBatches - 1)
%   Event(3 .. batchPulses+1): intra-batch TX events with timeToNextAcq
%   Event(batchPulses+2): last TX in batch (seqControl=0 to avoid false missed-TTNA across sync+RTM)
%   Event(batchPulses+3): sync (separate from timeToNextAcq)
%   Event(batchPulses+4): Progress log + returnToMatlab (enables mid-run Freeze stop)
%   Event(batchPulses+5): loopTst(3)
%   Event(batchPulses+6): End log + final sync
%   Event(batchPulses+7): stop
Event = repmat(struct('info', 'All-64 high-power TX', ...
                      'tx', 1, ...
                      'rcv', 0, ...
                      'recon', 0, ...
                      'process', 0, ...
                      'seqControl', 1), 1, P.batchPulses + 7);
Event(1) = struct('info', 'Preset start log', 'tx', 0, 'rcv', 0, 'recon', 0, 'process', 1, 'seqControl', 0);
Event(2) = struct('info', 'Set loop count', 'tx', 0, 'rcv', 0, 'recon', 0, 'process', 0, 'seqControl', 2);
Event(P.batchPulses + 2).seqControl = 0;
Event(P.batchPulses + 3) = struct('info', 'Sync HW and SW sequencers', 'tx', 0, 'rcv', 0, 'recon', 0, 'process', 0, 'seqControl', 5);
Event(P.batchPulses + 4) = struct('info', 'Preset progress log + returnToMatlab', 'tx', 0, 'rcv', 0, 'recon', 0, 'process', 2, 'seqControl', 4);
Event(P.batchPulses + 5) = struct('info', 'Test loop count', 'tx', 0, 'rcv', 0, 'recon', 0, 'process', 0, 'seqControl', 3);
Event(P.batchPulses + 6) = struct('info', 'Preset end log + final sync', 'tx', 0, 'rcv', 0, 'recon', 0, 'process', 3, 'seqControl', 5);
Event(P.batchPulses + 7) = struct('info', 'stop', 'tx', 0, 'rcv', 0, 'recon', 0, 'process', 0, 'seqControl', 6);

% External function bindings.
EF(1).Function = vsv.seq.function.ExFunctionDef('presetOnStart', @presetOnStart);
EF(2).Function = vsv.seq.function.ExFunctionDef('presetOnBatch', @presetOnBatch);
EF(3).Function = vsv.seq.function.ExFunctionDef('presetOnEnd', @presetOnEnd);

% Save all the structures to a .mat file under <VantageNXT_root>/MatFiles
% (resolved from active VSX location so saving does not depend on current pwd).
vantageRoot = fileparts(which('VSX'));
matDir = fullfile(vantageRoot, 'MatFiles');
if ~exist(matDir, 'dir')
    mkdir(matDir);
end
filename = fullfile(matDir, 'SetUpP9_4TSICE_B3_6MHz_24cyc_Duty10pct_60s');
save(filename);

fprintf('[INIT] Verasonics environment ready (%s)\n', vantageRoot);
fprintf('[MODE] %s saved: simulateMode=%d, TPC(1).hv=%.1f V (max %.1f V), pulses=%d (%d x %d, loopCnt=%d), nominal=%.3f s\n', ...
    P.presetId, Resource.Parameters.simulateMode, TPC(1).hv, TPC(1).maxHighVoltage, ...
    P.numPulses, P.numBatches, P.batchPulses, SeqControl(2).argument, P.nominalDurationS);
fprintf('[SAVE] %s.mat\n', filename);
fprintf('[NEXT] Run VSX to load this preset in Simulator (do NOT toggle Simulate off unless authorized for hardware).\n');
% VSX; % Intentionally disabled; run VSX manually after parameter review.

%% **** External preset progress callback functions ****

function presetOnStart(varargin)
    P = evalin('base', 'P');
    simMode = evalin('base', 'Resource.Parameters.simulateMode');
    hv = evalin('base', 'TPC(1).hv');
    if evalin('base', 'exist(''VDAS'',''var'')')
        vdasFlag = evalin('base', 'VDAS');
    else
        vdasFlag = -1;
    end
    state = struct('presetId', P.presetId, ...
                   'startTic', tic, ...
                   'batchCount', 0, ...
                   'lastReportWallS', 0, ...
                   'freezeObserved', false, ...
                   'simModeInitial', simMode, ...
                   'simModeChanged', false, ...
                   'maxHvObserved', hv, ...
                   'endReached', false);
    assignin('base', 'icePresetState', state);
    fprintf('[MODE] %s | simulateMode=%d, VDAS=%d, TPC(1).hv=%.2f V (max %.1f V)\n', ...
        P.presetId, simMode, vdasFlag, hv, evalin('base', 'TPC(1).maxHighVoltage'));
    fprintf('[START] %s started | target=%d pulses (%d batches x %d) | PRI=%d us | nominal=%.3f s\n', ...
        P.presetId, P.numPulses, P.numBatches, P.batchPulses, P.priUs, P.nominalDurationS);
end

function presetOnBatch(varargin)
    P = evalin('base', 'P');
    state = evalin('base', 'icePresetState');
    state.batchCount = state.batchCount + 1;
    wallS = toc(state.startTic);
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
        fprintf(2, '[WARN] %s simulateMode changed from %d to %d during run!\n', ...
            P.presetId, state.simModeInitial, simMode);
    end
    shouldPrint = (mod(state.batchCount, P.reportEveryBatches) == 0) || (state.batchCount == P.numBatches) || (frz == 1);
    if shouldPrint
        state.lastReportWallS = wallS;
    end
    assignin('base', 'icePresetState', state);
    if shouldPrint
        cumPulses = state.batchCount * P.batchPulses;
        pct = 100.0 * cumPulses / P.numPulses;
        nomS = (cumPulses * P.priUs) / 1e6;
        fprintf('[PROGRESS] %s | pulses=%d/%d (%.1f%%) | wall=%.3f s | nominal=%.3f s | hv=%.2f V | simMode=%d | freeze=%d\n', ...
            P.presetId, cumPulses, P.numPulses, pct, wallS, nomS, hv, simMode, frz);
    end
end

function presetOnEnd(varargin)
    P = evalin('base', 'P');
    state = evalin('base', 'icePresetState');
    wallS = toc(state.startTic);
    state.endReached = true;
    state.endWallS = wallS;
    assignin('base', 'icePresetState', state);
    cumPulses = state.batchCount * P.batchPulses;
    fprintf('[END] %s completed | pulses=%d/%d | wall=%.3f s | nominal=%.3f s | maxHv=%.2f V\n', ...
        P.presetId, cumPulses, P.numPulses, wallS, P.nominalDurationS, state.maxHvObserved);
    fprintf('[STOP] Executing SeqControl ''stop'' next (VSX Freeze should latch).\n');
end
