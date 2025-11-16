classdef ViconCClient < handle
    %VICONCCLIENT Thin MATLAB wrapper around the Vicon DataStream C SDK.
    %
    %   Example:
    %     client = ViconCClient();
    %     client.connect('localhost:801');
    %     ver = client.getVersion();
    %     disp(ver)
    %     client.disconnect();
    %
    %   The underlying library is loaded via vicon_loadlibrary().

    properties (Access = private)
        hClient  % opaque pointer to CClient
    end

    methods
        function obj = ViconCClient(opts)
            arguments
                opts.ConnectOnCreation (1,1) logical = true;
                opts.Host {mustBeTextScalar} = 'localhost:801';
            end
            % Constructor: create a new CClient instance
            ViconCClient.vicon_loadlibrary();

            % Call CClient* Client_Create(void);
            ptr = calllib('vicon', 'Client_Create');
            if isempty(ptr) || isequal(ptr, 0)
                error('ViconCClient:CreateFailed', 'Client_Create returned NULL.');
            end
            obj.hClient = ptr;
            if opts.ConnectOnCreation
                connect(obj, opts.Host)
            end
        end

        function delete(obj)
            % Destructor: ensure the client is destroyed
            if ~isempty(obj.hClient) && libisloaded('vicon')
                try
                    calllib('vicon', 'Client_Destroy', obj.hClient);
                catch
                    % swallow errors during shutdown
                end
            end
            obj.hClient = [];
        end

        function connect(obj, host)
            %CONNECT Connect to a Vicon DataStream server.
            %
            %   connect(obj, 'localhost:801');
            %
            %   Corresponds to:
            %       CBool Client_Connect(CClient* client, CString HostName);
            if obj.isConnected()
                return;
            end
            if nargin < 2 || isempty(host)
                host = 'localhost:801';
            end

            ok = calllib('vicon', 'Client_Connect', obj.hClient, host);
            if ok == 0
                error('ViconCClient:ConnectFailed', ...
                    'Client_Connect("%s") returned false.', host);
            end
        end

        function res = disconnect(obj)
            %DISCONNECT Disconnect from the server.
            %
            %   Corresponds to:
            %       CEnum Client_Disconnect(CClient* client);

            res = calllib('vicon', 'Client_Disconnect', obj.hClient);
            % res is a CEnum (int). You can compare against CSuccess if you want.
            % For now, just warn on non-zero?
            % (You can look up the CEnum values in CTypeDefs.h.)
        end

        function tf = isConnected(obj)
            %ISCONNECTED Return true if the client is connected.
            %
            %   Corresponds to:
            %       CBool Client_IsConnected(CClient* client);

            tf = logical(calllib('vicon', 'Client_IsConnected', obj.hClient));
        end

        function ver = getVersion(obj)
            %GETVERSION Get SDK version information as a simple struct.
            %
            %   ver = getVersion(obj);
            %
            %   Underlying signature:
            %   [voidPtr, COutput_GetVersionPtr] Client_GetVersion(voidPtr, COutput_GetVersionPtr)
            %
            %   COutput_GetVersion fields:
            %     Major, Minor, Point, Revision

            out = libstruct('COutput_GetVersion');
            calllib('vicon', 'Client_GetVersion', obj.hClient, out);

            ver = struct( ...
                'Major',    double(out.Major), ...
                'Minor',    double(out.Minor), ...
                'Point',    double(out.Point), ...
                'Revision', double(out.Revision) );
        end


        function res = setStreamMode(obj, modeEnum)
            %SETSTREAMMODE Set stream mode (ClientPull, ClientPullPreFetch, ServerPush, etc.).
            %
            %   setStreamMode(obj, modeEnum)
            %
            %   'modeEnum' is a CEnum value. Look up the actual constants in CTypeDefs.h
            %   (e.g., CStreamModeClientPull = 0, etc.).

            res = calllib('vicon', 'Client_SetStreamMode', obj.hClient, int32(modeEnum));
            % You can check 'res' against CSuccess here.
        end

        function res = getFrame(obj)
            %GETFRAME Request the next frame.
            %
            %   Corresponds to:
            %       CEnum Client_GetFrame(CClient* client);

            res = calllib('vicon', 'Client_GetFrame', obj.hClient);
            % Again, 'res' is a CEnum, typically CSuccess on success.
        end

        function [n, resultCode] = getSubjectCount(obj)
            %GETSUBJECTCOUNT Get subject count in the current frame.
            %
            %   n = getSubjectCount(obj)
            %   [n, resultCode] = getSubjectCount(obj)
            %
            %   Underlying signature:
            %   [voidPtr, COutput_GetSubjectCountPtr] Client_GetSubjectCount(voidPtr, ...)
            %
            %   COutput_GetSubjectCount fields:
            %     Result, SubjectCount

            out = libstruct('COutput_GetSubjectCount');
            calllib('vicon', 'Client_GetSubjectCount', obj.hClient, out);

            resultCode = double(out.Result);
            n          = double(out.SubjectCount);

            % Optional: uncomment once you know the "success" enum value
            % if resultCode ~= <CSuccessValue>
            %     warning('ViconCClient:GetSubjectCount', ...
            %         'Client_GetSubjectCount returned Result = %d', resultCode);
            % end
        end


        function name = getSubjectName(obj, idx)
            %GETSUBJECTNAME Get subject name by index (0-based on C side).
            %
            %   name = getSubjectName(obj, idx)

            if nargin < 2
                idx = 0;
            end

            bufLen = 256;
            % Preallocate a MATLAB char buffer; MATLAB will pass as C char*
            nameBuf = repmat(' ', 1, bufLen);

            % C signature:
            %   CEnum Client_GetSubjectName(CClient* client,
            %                               unsigned int SubjectIndex,
            %                               int sizeOfBuffer, char* outstr );
            [res, ~, nameBufOut] = calllib('vicon', 'Client_GetSubjectName', ...
                obj.hClient, uint32(idx), int32(bufLen), nameBuf);

            if res ~= 2  % assuming 2 == CSuccess (check CTypeDefs.h)
                error('ViconCClient:GetSubjectNameFailed', ...
                    'Client_GetSubjectName failed with code %d.', res);
            end

            % Strip at first NULL or trailing spaces
            zeroPos = find(nameBufOut == 0, 1, 'first');
            if ~isempty(zeroPos)
                nameBufOut = nameBufOut(1:zeroPos-1);
            end
            name = strtrim(string(nameBufOut));
        end

        function data = read_trident(obj, devName, doGetFrame)
            %VICON_READ_TRIDENT_FRAME Read all outputs for a Trident (or any device) for current frame.
            %
            %   data = read_trident(obj, devName)
            %   data = read_trident(obj, devName, doGetFrame)
            %
            %   hClient   : lib.pointer returned by Client_Create
            %   devName   : device name (string or char) as reported by vicon_list_devices
            %   doGetFrame: optional logical (default: true).
            %               If true, calls Client_GetFrame before reading outputs.
            %
            %   data : struct with fields:
            %       DeviceName  - string
            %       Outputs     - struct array with:
            %           Name        - output name (string)
            %           UnitEnum    - CEnum unit (int32)
            %           Values      - 1×N double (N = #subsamples, N=1 if none)
            %           Occluded    - 1×N logical
            %           ResultCodes - 1×N int32 (Result from SDK per sample)

            if nargin < 3 || isempty(doGetFrame)
                doGetFrame = true;
            end
            if nargin < 2 || isempty(devName)
                error('vicon_read_trident_frame:MissingDeviceName', ...
                    'devName (string/char) is required.');
            end
            if nargin < 1 || isempty(obj)
                error('vicon_read_trident_frame:MissingClient', ...
                    'Provide hClient (lib.pointer from Client_Create).');
            end

            devName = char(devName);  % ensure CString compatible

            % Optional: grab latest frame
            if doGetFrame
                calllib('vicon', 'Client_GetFrame', obj.hClient);
            end

            % Ensure device data is enabled
            calllib('vicon', 'Client_EnableDeviceData', obj.hClient);

            % Get number of outputs for this device
            outCount = libstruct('COutput_GetDeviceOutputCount');
            calllib('vicon', 'Client_GetDeviceOutputCount', obj.hClient, devName, outCount);

            if isfield(outCount, 'DeviceOutputCount')
                nOut = double(outCount.DeviceOutputCount);
            else
                fn = fieldnames(outCount);
                nOut = double(outCount.(fn{end}));
            end

            outputs = repmat(struct( ...
                'Name',        "", ...
                'UnitEnum',    [], ...
                'Values',      [], ...
                'Occluded',    [], ...
                'ResultCodes', []), 1, nOut);

            for j = 0:(nOut-1)
                % --- Output name + unit ---
                nameBuf  = blanks(256);
                unitPtr  = libpointer('int32Ptr', 0);

                % Signature:
                %   [int32, voidPtr, cstring, cstring, int32Ptr]
                %   Client_GetDeviceOutputName(voidPtr, cstring, uint32, int32, cstring, int32Ptr)
                [~, ~, nameBufOut, unitPtrOut] = calllib('vicon', ...
                    'Client_GetDeviceOutputName', ...
                    obj.hClient, devName, uint32(j), int32(256), nameBuf, unitPtr);

                nameBufOut = nameBufOut(nameBufOut ~= 0);
                outName    = strtrim(string(nameBufOut));
                unitEnum   = unitPtrOut.Value;

                % --- Subsample count ---
                subOut = libstruct('COutput_GetDeviceOutputSubsamples');
                calllib('vicon', 'Client_GetDeviceOutputSubsamples', ...
                    obj.hClient, devName, char(outName), subOut);

                % Expected fields: Result, DeviceOutputSubsamples
                if isfield(subOut, 'DeviceOutputSubsamples')
                    nSub = double(subOut.DeviceOutputSubsamples);
                else
                    sf  = fieldnames(subOut);
                    nSub = double(subOut.(sf{end}));
                end

                if nSub <= 1
                    % Single value for this frame
                    valOut = libstruct('COutput_GetDeviceOutputValue');
                    calllib('vicon', 'Client_GetDeviceOutputValue', ...
                        obj.hClient, devName, char(outName), valOut);

                    % Typical fields: Result, Value, Occluded
                    v = [];
                    o = [];
                    r = [];

                    if isfield(valOut, 'Value'),    v = double(valOut.Value); end
                    if isfield(valOut, 'Occluded'), o = logical(valOut.Occluded); end
                    if isfield(valOut, 'Result'),   r = int32(valOut.Result); end

                    values      = v;
                    occludedVec = o;
                    resultVec   = r;
                else
                    % Multiple subsamples – interrogate each
                    values      = nan(1, nSub);
                    occludedVec = false(1, nSub);
                    resultVec   = zeros(1, nSub, 'int32');

                    for k = 0:(nSub-1)
                        valOut = libstruct('COutput_GetDeviceOutputValue');
                        calllib('vicon', 'Client_GetDeviceOutputValueForSubsample', ...
                            obj.hClient, devName, char(outName), uint32(k), valOut);

                        if isfield(valOut, 'Value')
                            values(k+1) = double(valOut.Value);
                        end
                        if isfield(valOut, 'Occluded')
                            occludedVec(k+1) = logical(valOut.Occluded);
                        end
                        if isfield(valOut, 'Result')
                            resultVec(k+1) = int32(valOut.Result);
                        end
                    end
                end

                outputs(j+1).Name        = outName;
                outputs(j+1).UnitEnum    = unitEnum;
                outputs(j+1).Values      = values;
                outputs(j+1).Occluded    = occludedVec;
                outputs(j+1).ResultCodes = resultVec;
                % You can stash statusName if you care about that separately:
                % outputs(j+1).NameStatus = statusName;
            end

            data = struct();
            data.DeviceName = string(devName);
            data.Outputs    = outputs;
        end

        function devices = vicon_list_devices(obj)
            %VICON_LIST_DEVICES Enumerate Vicon devices (incl. Trident IMUs) via DataStream.
            %
            %   devices = vicon_list_devices(obj)
            %
            %   hClient : lib.pointer returned by Client_Create
            %
            %   devices : struct array with fields:
            %       Index     - zero-based device index (as used by Client_GetDeviceName)
            %       Name      - device name (string)
            %       TypeEnum  - CEnum device type (int32)
            %       Status    - status code from Client_GetDeviceName (int32)

            if nargin < 1 || isempty(obj.hClient)
                error('vicon_list_devices:MissingClient', 'Provide hClient (lib.pointer from Client_Create).');
            end

            % Make sure device data is enabled
            calllib('vicon', 'Client_EnableDeviceData', obj.hClient);

            % Get number of devices
            outCount = libstruct('COutput_GetDeviceCount');
            calllib('vicon', 'Client_GetDeviceCount', obj.hClient, outCount);

            if isfield(outCount, 'DeviceCount')
                nDev = double(outCount.DeviceCount);
            else
                fn = fieldnames(outCount);
                % fall back to last numeric field if names differ
                nDev = double(outCount.(fn{end}));
            end

            devices = repmat(struct( ...
                'Index',    [], ...
                'Name',     "", ...
                'TypeEnum', [], ...
                'Status',   []), 1, nDev);

            for k = 0:(nDev-1)
                bufLen   = 256;
                nameBuf  = blanks(bufLen);           % cstring buffer
                typePtr  = libpointer('int32Ptr', 0);

                % Signature:
                %   [int32, voidPtr, cstring, int32Ptr]
                %   Client_GetDeviceName(voidPtr, uint32, int32, cstring, int32Ptr)
                [status, ~, nameBufOut, typePtrOut] = calllib('vicon', ...
                    'Client_GetDeviceName', ...
                    obj.hClient, uint32(k), int32(bufLen), nameBuf, typePtr);

                % Strip NULLs and whitespace
                nameBufOut = nameBufOut(nameBufOut ~= 0);
                devName    = strtrim(string(nameBufOut));

                devices(k+1).Index    = k;
                devices(k+1).Name     = devName;
                devices(k+1).TypeEnum = typePtrOut.Value;
                devices(k+1).Status   = status;
            end
        end


    end

    methods (Static, Access=public)
        function vicon_loadlibrary()
            %VICON_LOADLIBRARY Load Vicon DataStream C SDK into MATLAB (if not already loaded).
            %
            %   vicon_loadlibrary()
            %     Loads the ViconDataStreamSDK_C.dll with an alias 'vicon'.
            %     Expects:
            %       - ViconDataStreamSDK_C.dll
            %       - CClient.h
            %       - CTypeDefs.h
            %     to be on the MATLAB path or in the current folder.

            libAlias = 'vicon';                 % MATLAB alias for the library
            libName  = 'ViconDataStreamSDK_C';  % Base name of the DLL (no .dll suffix)

            if libisloaded(libAlias)
                return;
            end

            % Resolve header paths
            thisDir = fileparts(mfilename('fullpath'));
            headerMain = fullfile(thisDir, 'CClient.h');
            headerTypes = fullfile(thisDir, 'CTypeDefs.h');

            if ~isfile(headerMain)
                error('Could not find CClient.h at %s', headerMain);
            end
            if ~isfile(headerTypes)
                error('Could not find CTypeDefs.h at %s', headerTypes);
            end

            % Optional: where the DLL lives if not on PATH
            dllPath = fullfile(thisDir, [libName '.dll']);
            if isfile(dllPath)
                % Add the folder containing the dll to the path so Windows can resolve it
                [dllFolder, ~, ~] = fileparts(dllPath);
                if ~contains(path, dllFolder)
                    addpath(dllFolder);
                end
            end

            % Generate a prototype .m file the first time, so later loads don't need a compiler
            protoFile = fullfile(thisDir, 'vicon_proto.m');

            if ~isfile(protoFile)
                % First-time load: parse headers and generate prototype file
                loadlibrary(libName, headerMain, ...
                    'addheader', headerTypes, ...
                    'alias', libAlias, ...
                    'mfilename', protoFile);
            else
                % Subsequent loads: use the prototype file (no compiler needed)
                loadlibrary(libName, @vicon_proto, 'alias', libAlias);
            end
        end

    end
end
