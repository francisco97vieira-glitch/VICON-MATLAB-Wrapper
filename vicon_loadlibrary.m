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
