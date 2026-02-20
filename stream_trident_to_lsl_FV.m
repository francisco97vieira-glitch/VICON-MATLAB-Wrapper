%% STREAM_TRIDENT_TO_LSL
% Streams Vicon Trident IMU + Sync data to Lab Streaming Layer (LSL).
%
% SDK overloads used (Vicon DataStream SDK 1.12):
% ─────────────────────────────────────────────────────────────────────────
%  No subsample  → overload 2/4:
%    GetDeviceOutputValue(DeviceName, OutputName, ComponentName)
%
%  With subsample → overload 4/4:
%    GetDeviceOutputValue(DeviceName, OutputName, ComponentName, uint32(s))
%
%  Both OutputName AND ComponentName must be provided.
%  Using ComponentName alone (overload 1) causes InvalidIndex when multiple
%  device outputs share the same component name (e.g. Accel/Gyro/Mag all
%  have "x","y","z" components).
%
% Performance optimisations:
%  - Component names + output names cached before loop (no string SDK calls inside)
%  - Result checked by direct .NET enum comparison, not strcmpi(char(...))
%  - LSL push_chunk called once per batch, not per sample

clear; clc;

%% ── Configuration ────────────────────────────────────────────────────────
cfg = loadConfig('config.yaml');
addpath(genpath(cfg.LSL_Folder));

HEARTBEAT_EVERY   = 1000;
DIAGNOSTIC_FRAMES = 10;
N_CH              = 3;    % AccelXYZ + GyroXYZ + MagXYZ

%% ── Load LSL ─────────────────────────────────────────────────────────────
lib_lsl = lsl_loadlib();

%% ── Connect to Vicon ─────────────────────────────────────────────────────
client = ViconClient(cfg.Vicon_Host);
client.Client.EnableDeviceData();
client.enableAll();
client.update();

%% ── Discover devices ─────────────────────────────────────────────────────
tridents = client.findTridentDevices();
fprintf('Found %d Trident device(s).\n', numel(tridents));

sync = client.findSync();
if isempty(sync)
    warning('No Sync device found — sync stream disabled.');
    hasSyncDevice = false;
else
    fprintf('Found Sync device: %s\n', sync.Name);
    hasSyncDevice = true;
end

%% ── Real Vicon frame rate ────────────────────────────────────────────────
fr = client.Client.GetFrameRate();
if strcmpi(char(fr.Result), 'Success') && fr.FrameRateHz > 0
    viconHz = double(fr.FrameRateHz);
else
    viconHz = double(cfg.PollingRateHz);
    warning('GetFrameRate() failed — using cfg value %.0f Hz', viconHz);
end
fprintf('Vicon frame rate: %.1f Hz\n', viconHz);

%% ── Subsample counts ─────────────────────────────────────────────────────
if ~isempty(tridents)
    r0 = client.Client.GetDeviceOutputComponentName(tridents(1).Name, uint32(0));
    q0 = client.Client.GetDeviceOutputSubsamples( ...
             tridents(1).Name, r0.DeviceOutputName, r0.DeviceOutputComponentName);
    nSub = max(1, double(q0.DeviceOutputSubsamples));
else
    nSub = 1;
end

if hasSyncDevice
    rS = client.Client.GetDeviceOutputComponentName(sync.Name, uint32(0));
    qS = client.Client.GetDeviceOutputSubsamples( ...
             sync.Name, rS.DeviceOutputName, rS.DeviceOutputComponentName);
    nSubSync = max(1, double(qS.DeviceOutputSubsamples));
else
    nSubSync = 1;
end

imuHz  = double(nSub)     * viconHz;
syncHz = double(nSubSync) * viconHz;

fprintf('Trident : %d sub/frame  ->  %.1f Hz\n', nSub,     imuHz);
fprintf('Sync    : %d sub/frame  ->  %.1f Hz\n', nSubSync, syncHz);

%% ── Cache OutputName AND ComponentName for every channel ─────────────────
% Must use BOTH for unambiguous reads (overload 2/4).
% Trident has 3 device outputs (Accel, Gyro, Mag) each with 3 components.
% Channels 0-2: Accel x/y/z  |  3-5: Gyro x/y/z  |  6-8: Mag x/y/z
fprintf('\nCaching output + component names...\n');

compON = cell(numel(tridents), N_CH);   % OutputName  (e.g. "Accelerometer")
compCN = cell(numel(tridents), N_CH);   % ComponentName (e.g. "x")

for i = 1:numel(tridents)
    for c = 0:(N_CH-1)
        rc = client.Client.GetDeviceOutputComponentName(tridents(i).Name, uint32(c));
        compON{i, c+1} = rc.DeviceOutputName;
        compCN{i, c+1} = rc.DeviceOutputComponentName;
    end
    % Print unique output names so we can see the structure
    uniqueOutputs = unique(cellfun(@char, compON(i,:), 'UniformOutput', false));
    fprintf('  %s\n    Outputs : %s\n    Components: %s\n', ...
        tridents(i).Name, ...
        strjoin(uniqueOutputs, ', '), ...
        strjoin(cellfun(@char, compCN(i,:), 'UniformOutput', false), ', '));
end

if hasSyncDevice
    syncON = rS.DeviceOutputName;
    syncCN = rS.DeviceOutputComponentName;
    fprintf('  Sync: output="%s"  component="%s"\n', char(syncON), char(syncCN));
end

%% ── Cache the Success enum value for fast comparison ─────────────────────
% Avoids strcmpi(char(val.Result),'Success') — a string alloc — on every call.
% Instead: val.Result == SDK_SUCCESS  (direct .NET enum comparison, much faster)
SDK_SUCCESS = ViconDataStreamSDK.DotNET.Result.Success;

%% ── Diagnostic pre-run with CORRECT overload ─────────────────────────────
fprintf('\nRunning %d-frame diagnostic (overload 2: OutputName+ComponentName)...\n', ...
    DIAGNOSTIC_FRAMES);

diagCounts = containers.Map('KeyType','char','ValueType','double');

for df = 1:DIAGNOSTIC_FRAMES
    client.update();
    for i = 1:numel(tridents)
        for c = 1:N_CH
            val = client.Client.GetDeviceOutputValue( ...
                tridents(i).Name, compON{i,c}, compCN{i,c});   % overload 2
            res = char(val.Result);
            if isKey(diagCounts, res)
                diagCounts(res) = diagCounts(res) + 1;
            else
                diagCounts(res) = 1;
            end
        end
    end
end

total = DIAGNOSTIC_FRAMES * N_CH * numel(tridents);
fprintf('Diagnostic results (%d total reads):\n', total);
dk = keys(diagCounts);
for ki = 1:numel(dk)
    fprintf('  %-30s %4d  (%.1f%%)\n', dk{ki}, diagCounts(dk{ki}), ...
        100*diagCounts(dk{ki})/total);
end

if ~isKey(diagCounts,'Success') || diagCounts('Success')/total < 0.5
    error(['Less than 50%% success in diagnostic. ' ...
           'Check device names and Nexus configuration before streaming.']);
end
fprintf('%.1f%% success. Proceeding to stream.\n\n', ...
    100*diagCounts('Success')/total);

%% ── Create LSL outlets ───────────────────────────────────────────────────
for i = 1:numel(tridents)
    tridents(i).Outlet = createLSLOutletForTrident( ...
        lib_lsl, tridents(i).Name, cfg.Trident.Channels, imuHz, cfg.BatchSize);
    fprintf('IMU outlet: %s  (%.1f Hz)\n', tridents(i).Name, imuHz);
end

if hasSyncDevice
    syncOutlet = createSyncOutlet(lib_lsl, syncHz);
    fprintf('Sync outlet  (%.1f Hz)\n', syncHz);
end

%% ── Batch buffers ────────────────────────────────────────────────────────
imuBatchRows = cfg.BatchSize;
imuBuf = cell(numel(tridents), 1);
for i = 1:numel(tridents)
    imuBuf{i} = zeros(N_CH, imuBatchRows);
end
imuIdx = 0;

syncBatchRows = max(1, round(cfg.BatchSize * nSubSync / max(nSub,1)));
syncBuf       = zeros(1, syncBatchRows);
syncIdx       = 0;

%% ── Drop counters ────────────────────────────────────────────────────────
imuDrops  = zeros(numel(tridents), N_CH);
syncDrops = 0;
dropLog   = containers.Map('KeyType','char','ValueType','double');

%% ── Status figure ────────────────────────────────────────────────────────
fig = figure('Name','IMU Streaming - close to stop','Color','k','WindowStyle','docked');
annotation('textbox',[0.05 0.20 0.9 0.55], ...
    'String', {
        'IMU Streaming Active', '', ...
        sprintf('Vicon : %.1f Hz', viconHz), ...
        sprintf('IMU   : %.1f Hz  (%d sub/frame)', imuHz,  nSub), ...
        sprintf('Sync  : %.1f Hz  (%d sub/frame)', syncHz, nSubSync), ...
        '', 'Close this window to stop.'}, ...
    'Color','w','FontName','Consolas','FontSize',11,'EdgeColor','none');
drawnow();

%% ── Streaming loop ───────────────────────────────────────────────────────
fprintf('Streaming - close the figure to stop.\n\n');
client.setVerbose(false);

frameCount = 0;
tStart     = tic;
imuClock   = lsl_local_clock(lib_lsl);
syncClock  = lsl_local_clock(lib_lsl);

while isvalid(fig)

    client.update();
    frameCount = frameCount + 1;

    %── SYNC ──────────────────────────────────────────────────────────────
    % Overload 2: (DevName, OutputName, ComponentName)
    % Overload 4: (DevName, OutputName, ComponentName, uint32(s))
    if hasSyncDevice
        for ss = 0:(nSubSync-1)
            writePos = mod(syncIdx, syncBatchRows) + 1;

            if nSubSync > 1
                val = client.Client.GetDeviceOutputValue( ...
                    sync.Name, syncON, syncCN, uint32(ss));   % overload 4
            else
                val = client.Client.GetDeviceOutputValue( ...
                    sync.Name, syncON, syncCN);               % overload 2
            end

            if val.Result == SDK_SUCCESS
                syncBuf(writePos) = val.Value;
            else
                prevPos = mod(syncIdx-1, syncBatchRows) + 1;
                syncBuf(writePos) = syncBuf(prevPos);   % ZOH
                syncDrops = syncDrops + 1;
            end

            syncIdx = syncIdx + 1;
            if mod(syncIdx, syncBatchRows) == 0
                curClock  = lsl_local_clock(lib_lsl);
                ts        = linspace(syncClock, curClock, syncBatchRows+1);
                syncClock = curClock;
                syncOutlet.push_chunk(syncBuf, ts(2:end));
                syncIdx = 0;
            end
        end
    end

    %── TRIDENT ───────────────────────────────────────────────────────────
    for s = 0:(nSub-1)
        writePos = mod(imuIdx, imuBatchRows) + 1;

        for i = 1:numel(tridents)
            dname = tridents(i).Name;
            for c = 1:N_CH
                if nSub > 1
                    val = client.Client.GetDeviceOutputValue( ...
                        dname, compON{i,c}, compCN{i,c}, uint32(s));   % overload 4
                else
                    val = client.Client.GetDeviceOutputValue( ...
                        dname, compON{i,c}, compCN{i,c});               % overload 2
                end

                if val.Result == SDK_SUCCESS
                    imuBuf{i}(c, writePos) = val.Value;
                else
                    prevPos = mod(imuIdx-1, imuBatchRows) + 1;
                    imuBuf{i}(c, writePos) = imuBuf{i}(c, prevPos);   % ZOH
                    imuDrops(i,c) = imuDrops(i,c) + 1;
                    res = char(val.Result);
                    if isKey(dropLog, res)
                        dropLog(res) = dropLog(res) + 1;
                    else
                        dropLog(res) = 1;
                    end
                end
            end
        end

        imuIdx = imuIdx + 1;
        if mod(imuIdx, imuBatchRows) == 0
            curClock = lsl_local_clock(lib_lsl);
            ts       = linspace(imuClock, curClock, imuBatchRows+1);
            imuClock = curClock;
            for i = 1:numel(tridents)
                tridents(i).Outlet.push_chunk(imuBuf{i}, ts(2:end));
            end
            imuIdx = 0;
        end
    end

    %── Heartbeat ─────────────────────────────────────────────────────────
    if mod(frameCount, HEARTBEAT_EVERY) == 0
        elapsed    = toc(tStart);
        actualImu  = frameCount * nSub     / elapsed;
        actualSync = frameCount * nSubSync / elapsed;
        totalDrops = sum(imuDrops(:)) + syncDrops;
        fprintf('[%5.1fs]  %5d frames | IMU %6.1f Hz | Sync %6.1f Hz | drops %d\n', ...
            elapsed, frameCount, actualImu, actualSync, totalDrops);
        if ~isempty(keys(dropLog))
            dk = keys(dropLog);
            fprintf('         Reasons: %s\n', ...
                strjoin(cellfun(@(k) sprintf('%s:%d',k,dropLog(k)), dk, ...
                        'UniformOutput',false), '  '));
        end
        drawnow('limitrate');
    end

end

%% ── Cleanup ──────────────────────────────────────────────────────────────
elapsed = toc(tStart);
fprintf('\nStopped. %d frames in %.1fs  (%.1f Hz actual)\n', ...
    frameCount, elapsed, frameCount/elapsed);
fprintf('IMU  drops : %d  (%.2f%%)\n', sum(imuDrops(:)), ...
    100*sum(imuDrops(:))/max(1, frameCount*nSub*N_CH*numel(tridents)));
fprintf('Sync drops : %d\n', syncDrops);

if ~isempty(keys(dropLog))
    fprintf('Drop breakdown:\n');
    for k = keys(dropLog)
        fprintf('  %-30s %d\n', k{1}, dropLog(k{1}));
    end
end
for i = 1:numel(tridents)
    if any(imuDrops(i,:))
        fprintf('%s: drops [%s]\n', tridents(i).Name, num2str(imuDrops(i,:)));
    end
    delete(tridents(i).Outlet);
end
if hasSyncDevice, delete(syncOutlet); end
fprintf('Done.\n');