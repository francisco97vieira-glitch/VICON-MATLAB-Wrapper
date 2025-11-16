hClient = ViconCClient(); 
% enable device data
calllib('vicon','Client_EnableDeviceData', hClient);

% count devices
devCountOut = libstruct('COutput_GetDeviceCount');
calllib('vicon','Client_GetDeviceCount', hClient, devCountOut);
nDev = double(devCountOut.DeviceCount);   % actual field name from CTypeDefs.h

for i = 0:(nDev-1)
    bufLen = 256;
    devNameBuf = blanks(bufLen);
    devTypePtr = libpointer('int32Ptr', 0);

    [status, ~, devNameBufOut, devTypePtrOut] = calllib('vicon', ...
        'Client_GetDeviceName', hClient, uint32(i), int32(bufLen), devNameBuf, devTypePtr);
    
    devName = strip(string(devNameBufOut(devNameBufOut~=0)));
    devType = devTypePtrOut.Value;  % CEnum device type

    fprintf('Device %d: %s (type %d)\n', i, devName, devType);
end
