%STREAM_TRIDENT_TO_LSL

clear;
clc;

%% Load LSL

cfg = loadConfig('config.yaml');
addpath(genpath(cfg.LSL_Folder));
lib_lsl = lsl_loadlib();

%% Create Vicon client
client = ViconClient(cfg.Vicon_Host);

%% Find Trident IMU devices
tridents = client.findTridentDevices();
fprintf("Found %d Trident devices.\n", numel(tridents));

%% Create LSL outlets
for i = 1:numel(tridents)
    dev = tridents(i);
    fprintf("Creating LSL outlet for %s...\n", dev.Name);
    tridents(i).Outlet = createLSLOutletForTrident(lib_lsl,dev.Name,cfg.Trident.Channels);
end

%% Polling loop at ~150 Hz
fprintf("Starting IMU streaming loop...\n");
fig = figure('Name', 'IMU Streaming App', 'Color', 'k','WindowStyle','docked'); 
annotation("textbox",[0.1 0.4 0.8 0.2],'Units','normalized','String',"IMU Streaming Loop App", 'Color', 'w', 'FontName', 'Consolas'); 
client.setVerbose(false);

while isvalid(fig)
    tic;
    client.update();   % wait for new frame

    for i = 1:numel(tridents)
        dev = tridents(i);
        dname = dev.Name;

        % Get all output channels for device
        nComp = client.Client.GetDeviceOutputCount(dname).DeviceOutputCount;

        Ax=0; Ay=0; Az=0;
        Gx=0; Gy=0; Gz=0;

        for c = 0:nComp-1
            comp = client.Client.GetDeviceOutputComponentName(dname, uint32(c));
            val  = client.Client.GetDeviceOutputValue(dname, comp.DeviceOutputName, comp.DeviceOutputComponentName, uint32(0));

            cname = char(comp.DeviceOutputComponentName);
            v = val.Value;

            switch cname
                case 'AccelX'; Ax = v;
                case 'AccelY'; Ay = v;
                case 'AccelZ'; Az = v;
                case 'GyroX';  Gx = v;
                case 'GyroY';  Gy = v;
                case 'GyroZ';  Gz = v;
            end
        end

        sample = [Ax Ay Az Gx Gy Gz];
        tridents(i).Outlet.push_sample(sample);
    end

    elapsed = toc;
    pause(max(0, (1/150) - elapsed)); % target 150Hz
end
