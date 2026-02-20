% STREAM_TRIDENT_TO_LSL + VICON MARKERS

clear; clc;
SUBJ = 'FV'; 

%% Load LSL
cfg = loadConfig('config.yaml');
addpath(genpath(cfg.LSL_Folder));
lib_lsl = lsl_loadlib();

%% Create Vicon client
client = ViconClient(cfg.Vicon_Host);
client.setVerbose(false);

%% ----------------------------------------
%  1) Discover subject + markers
% ----------------------------------------
client.getFrame();
SUBJ = char(SUBJ);
[subjName, markerNames] = client.enumerateSubjectAndMarkerSet(SUBJ);
fprintf("Using subject: %s\n", subjName);

nMarkers = numel(markerNames);
fprintf("Found %d markers for subject.\n", nMarkers);
for i = 1:nMarkers
    fprintf("  %s\n", markerNames{i});
end

%% ----------------------------------------
%  2) Create LSL outlet for marker XYZ
% ----------------------------------------
% channel count = 3 per marker → [x1 y1 z1 x2 y2 z2 ...]
fprintf("Creating LSL outlet for %s (%d markers)...\n", subjName, numel(markerNames));
markerOutlet = createLSLOutletForViconMarkers(lib_lsl, subjName, markerNames, cfg.PollingRateHz);

%% ----------------------------------------
%  3) Create IMU outlets (your existing code)
% ----------------------------------------
tridents = client.findTridentDevices();
fprintf("Found %d Trident devices.\n", numel(tridents));

for i = 1:numel(tridents)
    dev = tridents(i);
    fprintf("Creating IMU LSL outlet for %s...\n", dev.Name);
    tridents(i).Outlet = createLSLOutletForTrident(lib_lsl, dev.Name,cfg.Trident.Channels,cfg.PollingRateHz);
end

%% ----------------------------------------
%  4) Main streaming loop (~150 Hz)
% ----------------------------------------
fprintf("Starting IMU + Marker streaming loop...\n");
fig = figure('Name','Streaming App','Color','k','WindowStyle','docked');
annotation("textbox",[0.1 0.4 0.8 0.2],'Units','normalized', ...
    'String',"IMU + Marker Streaming",'Color','w','FontName','Consolas');

while isvalid(fig)
    tic;
    client.update();

    % ------------------------------------------------------------
    %   A) STREAM TRIDENT IMUs (your original code)
    % ------------------------------------------------------------
    for i = 1:numel(tridents)
        dev = tridents(i);
        dname = dev.Name;

        nComp = client.Client.GetDeviceOutputCount(dname).DeviceOutputCount;

        Ax=0; Ay=0; Az=0;
        Gx=0; Gy=0; Gz=0;

        for c = 0:nComp-1
            comp = client.Client.GetDeviceOutputComponentName(dname,uint32(c));
            val  = client.Client.GetDeviceOutputValue(dname, comp.DeviceOutputName, comp.DeviceOutputComponentName, uint32(0));
            cname = char(comp.DeviceOutputComponentName);
            v = val.Value;

            switch cname
                case 'AccelX', Ax = v;
                case 'AccelY', Ay = v;
                case 'AccelZ', Az = v;
                case 'GyroX',  Gx = v;
                case 'GyroY',  Gy = v;
                case 'GyroZ',  Gz = v;
            end
        end

        imu_sample = [Ax Ay Az Gx Gy Gz];
        tridents(i).Outlet.push_sample(imu_sample);
    end

    % ------------------------------------------------------------
    %   B) STREAM MARKERS (NEW)
    % ------------------------------------------------------------
    markerVec = zeros(1, 3);
    idx = 1;

    for m = 1:nMarkers
        mName = markerNames{m};
        pos = client.Client.GetMarkerGlobalTranslation(subjName, mName).Translation;

        markerVec(idx:(idx+2)) = pos;
        idx = idx + 3;
    end
    markerOutlet.push_sample(markerVec);

    % ------------------------------------------------------------
    %   C) Maintain ~150 Hz
    % ------------------------------------------------------------
    elapsed = toc;
    % pause(max(0, (1/cfg.PollingRateHz) - elapsed));
end
