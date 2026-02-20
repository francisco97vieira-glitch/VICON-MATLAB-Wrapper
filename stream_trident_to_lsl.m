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

sync = client.findSync();
if isempty(sync)
    warning("Missing sync");
else
    fprintf("Found %d Sync devices.\n", numel(sync)); 
end
%% Create LSL outlets
for i = 1:numel(tridents)
    dev = tridents(i);
    fprintf("Creating LSL outlet for %s...\n", dev.Name);
    tridents(i).Outlet = createLSLOutletForTrident(lib_lsl,dev.Name,cfg.Trident.Channels,cfg.PollingRateHz,cfg.BatchSize);
end
syncOutlet = createSyncOutlet(lib_lsl, cfg.PollingRateHz); 

%% Polling loop at ~100 Hz
fprintf("Starting IMU streaming loop...\n");
fig = figure('Name', 'IMU Streaming App', 'Color', 'k','WindowStyle','docked'); 
annotation("textbox",[0.1 0.4 0.8 0.2],'Units','normalized','String',"IMU Streaming Loop App", 'Color', 'w', 'FontName', 'Consolas'); 
sample = cell(numel(tridents),1);
for ii = 1:numel(tridents)
    sample{ii} = zeros(cfg.BatchSize,9); 
end
syncBatch = zeros(cfg.BatchSize,1); 
hasAllNewSamples = false(numel(tridents),9); 
batch = 0;
client.setVerbose(false);
client.enableAll(); 
drawnow();
prev = lsl_local_clock(lib_lsl); 

while isvalid(fig)
    % tic;
    client.update();   % wait for new frame
    % disp(frame);

    if batch == (cfg.BatchSize-1)
        cur = lsl_local_clock(lib_lsl);
        ts = linspace(prev,cur,cfg.BatchSize+1);
        prev = cur; 
    end

    dname = sync.Name; 

    comp = client.Client.GetDeviceOutputComponentName(dname, uint32(0));
    val  = client.Client.GetDeviceOutputValue(dname, comp.DeviceOutputName, comp.DeviceOutputComponentName);

    v = val.Value;
    
    if strcmpi(char(val.Result),"Success")
        syncBatch(batch+1) = v;
    else % Otherwise use ZOH
        syncBatch(batch+1) = syncBatch(mod(batch-1,cfg.BatchSize)+1);
    end

    for i = 1:numel(tridents)
        dev = tridents(i);
        dname = dev.Name;

        % Get all output channels for device
        nComp = client.Client.GetDeviceOutputCount(dname).DeviceOutputCount; 
        % n  = client.Client.GetDeviceOutputSubsamples(dname, comp.DeviceOutputName, comp.DeviceOutputComponentName);
        for c = 0:8
            comp = client.Client.GetDeviceOutputComponentName(dname, uint32(c));
            % 
            % disp(comp); 
            % val = 
            % for iSample = 1:n
            val  = client.Client.GetDeviceOutputValue(dname, comp.DeviceOutputName, comp.DeviceOutputComponentName);
            % end
            % disp(val); 
            v = val.Value;
            % hasAllNewSamples(i,c+1) = hasAllNewSamples(i,c+1) || strcmpi(char(val.Result),"Success");
            
            % cname = char(comp.DeviceOutputComponentName);
            % doname = char(comp.DeviceOutputName); 
            % fprintf(1,"%d - %s = %s | %s | %s\n", c, dname, char(val.Result), doname, cname); 
            if strcmpi(char(val.Result),"Success")

                sample{i}(batch+1,c+1) = v;
            else % Otherwise use ZOH
                sample{i}(batch+1,c+1) = sample{i}(mod(batch-1,cfg.BatchSize)+1,c+1);
            end
        end
        % if all(hasAllNewSamples(i,:))
        %     tridents(i).Outlet.push_sample(sample{i}(batch+1,:));
        %     hasAllNewSamples(i,:) = false(1,9); 
        % end
        % tridents(i).Outlet.push_sample(sample{i}(batch+1,:)); 

    end
    if batch == (cfg.BatchSize-1)
        syncOutlet.push_chunk(syncBatch); 
        for i = 1:numel(tridents)
            tridents(i).Outlet.push_chunk(sample{i}');
            % tridents(i).Outlet.push_chunk(sample{i}', ts(2:end));
        end
        batch = 0;
    else
        batch = batch + 1;
    end
    % elapsed = toc;
    % pause(max(0, (1/cfg.PollingRateHz) - elapsed)); % target 100Hz
end
