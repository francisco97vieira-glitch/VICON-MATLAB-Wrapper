# MATLAB Wrapper for VICON DataStreamSDK #
Wrapper for VICON DataStreamSDK v1.12 for network online streams via VICON.

## Installation ##
Use contents of `ViconDataStreamSDK_1.12.0.145507h__x64.exe` to install the SDK on target computer. 

## TODOs ##
Follow the logic of `main.m` to create the `ViconCClient` object instance once connected via Ethernet to the unmanaged network switch attached to the Vicon host PC.  

- [ ] Determine the local device network IP for the host PC.  
- [ ] Insert that in place of `localhost:801` connection string (default argument to `ViconCClient.connect`).  
- [ ] Once connected to the DataStreamSDK, iterate to enumerate all devices using their devices API. Find the Trident device name and ID.  
- [ ] Once you know the Trident device name and ID, use that with `ViconCClient.read_trident`. This should be sufficient to poll the Trident, from MATLAB, at whatever rate Nexus2 and/or the MATLAB instance can keep up with.  
- [ ] Use the [existing wrappers](ViconDataStreamSDK_C.md) to package and forward the streams to LSL. Profit.

## Connecting to VICON ##
1. Connect via orange ethernet cable, using static IP address `192.168.10.50` with gateway `192.168.10.1`. The `192.168.10.1` will go in place of `localhost` when you are running this library not on the VICON Nexus computer.
2. Use `main.m` to make sure you can connect and count/enumerate the available devices. 