classdef ViconClient < handle
    properties
        Host char {mustBeTextScalar} = '192.168.10.1:801';
        Client
        Connected (1,1) logical = false;
        Enabled (1,1) logical = false;
        Verbose (1,1) logical = true;
    end

    methods
        function obj = ViconClient(host, options)
            arguments
                host (1,:) char {mustBeTextScalar} = '192.168.10.1:801';
                options.ConnectByDefault (1,1) logical = true;
                options.EnableByDefault (1,1) logical = true;
                options.Verbose (1,1) logical = true;
            end
            obj.Host = host;
            obj.Verbose = options.Verbose;
            % Load the .NET assembly
            dll = which('ViconDataStreamSDK_DotNET.dll');
            if dll == ""
                error('ViconDataStreamSDK_DotNET.dll not on MATLAB path.');
            end
            NET.addAssembly(dll);

            % Create client
            obj.Client = ViconDataStreamSDK.DotNET.Client();
            methods(obj.Client,"-full"); 
            if options.ConnectByDefault
                obj.connect();
            end
            if options.EnableByDefault && options.ConnectByDefault
                obj.enableAll();
            end
        end

        function connect(obj)
            obj.dprint('Connecting to %s ... ', obj.Host);
            while ~obj.Client.IsConnected().Connected
                obj.Client.Connect(char(obj.Host));
                pause(0.05);
                fprintf('.');
            end
            obj.dprint(' connected.\n');
            obj.Connected = true;
        end

        function delete(obj)
            % Proper cleanup of Vicon DataStream .NET client

            try
                if ~isempty(obj.Client)
                    % 1. Disconnect safely
                    try
                        obj.Client.Disconnect();
                    catch
                        % ignore, connection may already be closed
                    end

                    % 2. Release .NET client reference
                    obj.Client = [];

                    % 3. Attempt to unload the assembly
                    % Only remove if it is loaded AND no other objects reference it
                    asm = 'ViconDataStreamSDK_DotNET';
                    if NET.isNETSupported && ~any(contains(javaclasspath('-all'), asm))
                        try
                            NET.removeAssembly(asm);
                        catch
                            % removing might fail if other variables reference it;
                            % this is harmless and expected
                        end
                    end
                end
            catch ME
                warning(ME.identifier, "ViconClient delete() encountered an issue:\n%s", ME.message);
            end
        end

        function enableAll(obj)
            C = obj.Client;
            C.EnableSegmentData();
            C.EnableMarkerData();
            C.EnableUnlabeledMarkerData();
            C.EnableDeviceData();
            C.EnableCentroidData();
            C.EnableMarkerRayData();
            C.SetBufferSize(1);
            C.SetStreamMode( ViconDataStreamSDK.DotNET.StreamMode.ClientPull  );
            obj.Enabled = true;
            obj.update();
        end

        function frame = getFrame(obj)
            C = obj.Client;
            while C.GetFrame().Result ~= ViconDataStreamSDK.DotNET.Result.Success
                pause(0.01);
            end

            % Extract a few values as an example
            fnum = C.GetFrameNumber().FrameNumber;
            frate = C.GetFrameRate().FrameRateHz;

            frame.FrameNumber = fnum;
            frame.FrameRateHz = frate;
        end

        function version = getVersion(obj)
            v = obj.Client.GetVersion();
            version = [v.Major v.Minor v.Point];
        end

        function setVerbose(obj,tf)
            arguments
                obj (1,1) ViconClient
                tf (1,1) logical
            end
            obj.Verbose = tf;
        end

        function disconnect(obj)
            if obj.Connected
                obj.Client.Disconnect();
            end
            obj.Connected = false;
        end

        function frame = update(obj)
            if obj.Enabled
                obj.dprint( 'Waiting for new frame...' );
                frame = obj.Client.GetFrame();
                while frame.Result ~= ViconDataStreamSDK.DotNET.Result.Success
                    obj.dprint( '.' );
                    frame = obj.Client.GetFrame();
                end% while
                obj.dprint( '\n' );
            else
                frame = struct('Result', "Invalid");
                warning('ViconClient:update',"Tried to update while not enabled!");
            end
        end

        function dprint(obj, varargin)
            if obj.Verbose
                fprintf(1,varargin{:});
            end
        end

        function n = countDevices(obj)
            obj.update();
            out = obj.Client.GetDeviceCount();
            n = out.DeviceCount;
        end

        function [names, types] = enumerateDevices(obj)
            % Returns cell arrays of names and type strings
            n = obj.countDevices(); % Calls obj.update()
            names = cell(1, n);
            types = cell(1, n);

            for i = 0 : n-1
                out = obj.Client.GetDeviceName(uint32(i));
                names{i+1} = char(out.DeviceName);
                types{i+1} = char(out.DeviceType);
            end
        end

        function sync = findSync(obj)
            % Ensure fresh frame
            obj.update();

            n = obj.Client.GetDeviceCount().DeviceCount;
            sync = [];
            for i = 0:n-1
                d = obj.Client.GetDeviceName(uint32(i));
                name = char(d.DeviceName);

                if startsWith(name, "sync")
                    sync = struct;
                    sync.Index = i;
                    sync.Name  = name;
                    sync.Type  = char(d.DeviceType);
                    return;
                end
            end
        end

        function tridents = findTridentDevices(obj)
            % Ensure fresh frame
            obj.update();

            n = obj.Client.GetDeviceCount().DeviceCount;
            tridents = struct([]);

            k = 1;
            for i = 0:n-1
                d = obj.Client.GetDeviceName(uint32(i));
                name = char(d.DeviceName);

                if startsWith(name, "TS-")
                    tridents(k).Index = i;
                    tridents(k).Name  = name;
                    tridents(k).Type  = char(d.DeviceType);
                    k = k + 1;
                end
            end
        end

        function channels = getTridentIMUChannels(obj, devIndex)
            obj.update();

            dname = obj.Client.GetDeviceName(uint32(devIndex)).DeviceName;

            nOut = obj.Client.GetDeviceOutputCount(dname).DeviceOutputCount;

            channels = struct([]);

            k = 1;
            for i = 0:nOut-1
                comp = obj.Client.GetDeviceOutputComponentName(dname, uint32(i));

                outName = char(comp.DeviceOutputName);
                compName = char(comp.DeviceOutputComponentName);

                % We are only interested in Accel and Gyro
                if contains(outName, "Accelerometer") || contains(outName, "Gyroscope")
                    channels(k).Output = outName;
                    channels(k).Component = compName;
                    channels(k).Unit = char(comp.DeviceOutputUnit.ToString());
                    k = k + 1;
                end
            end
        end

        function markers = getViconSubjectMarkers(obj)
            % Returns struct array:
            % markers(i).subject
            % markers(i).name
            % markers(i).xyz
            obj.update();
            client = obj.Client; 
            client.GetFrame();

            nSubjects = client.GetSubjectCount().SubjectCount;
            index = 1;

            for si = 1:nSubjects
                subj = client.GetSubjectName(si-1).SubjectName;

                nMarkers = client.GetMarkerCount(subj).MarkerCount;

                for mi = 1:nMarkers
                    mName = client.GetMarkerName(subj, mi-1).MarkerName;
                    pos = client.GetMarkerGlobalTranslation(subj, mName);

                    markers(index).subject = subj;
                    markers(index).name    = mName;
                    markers(index).xyz     = double(pos.Translation(:));  % [x y z]

                    index = index + 1;
                end
            end
        end

        function [clientSubj, clientMarkers] = enumerateSubjectAndMarkerSet(obj, subjName)
            obj.update();
            client = obj.Client; 
            
            for i = 1:client.GetSubjectCount().SubjectCount
                clientSubj = char(client.GetSubjectName(i-1).SubjectName);
                if contains(clientSubj, subjName) || contains(subjName, clientSubj)
                    disp(clientSubj);
                    break;
                end
            end
            nMarker = client.GetMarkerCount(char(clientSubj)).MarkerCount;
            clientMarkers = cell(nMarker,1);
            for m = 1:nMarker
                clientMarkers{m} = char(client.GetMarkerName(char(clientSubj), m-1).MarkerName);
                disp(clientMarkers{m}); 
            end
        end
    end
end