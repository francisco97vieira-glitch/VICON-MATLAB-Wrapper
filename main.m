clear;
clc;

% 1. Create client (and connect automatically, by default)
client = ViconClient('192.168.10.1'); 

%2. Count devices
nDev = client.countDevices();

%3. Enumerate devices
[devName, devType] = client.enumerateDevices(); 
client.disconnect();
delete(client); 