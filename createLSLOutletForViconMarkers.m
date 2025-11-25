function outlet = createLSLOutletForViconMarkers(lib_lsl, subjName, markerNames, nominalRate)
% Creates an LSL outlet for a subject's Vicon marker set.
%
% Channels are named:
%   <subj>_<marker>_X
%   <subj>_<marker>_Y
%   <subj>_<marker>_Z
%
% Example:
%   outlet = createLSLOutletForViconMarkers(lib_lsl, 'Max', {'WristMain','SU','SR'}, 150);

if nargin < 4
    nominalRate = 150;
end

nMarkers = numel(markerNames);
nChannels = 3 * nMarkers;

% StreamInfo
info = lsl_streaminfo( ...
    lib_lsl, ...
    ['ViconMarkers_' subjName], ...   % stream name
    'Markers', ...                    % stream type
    nChannels, ...                    % number of channels
    nominalRate, ...                  % nominal rate
    'cf_float32', ...                 % sample type
    ['ViconMarkers_' subjName '_uid'] ... % unique ID
    );

% Append channel descriptions
ch = info.desc().append_child('channels');

for i = 1:nMarkers
    mName = markerNames{i};

    % X channel
    c1 = ch.append_child('channel');
    c1.append_child_value('label', sprintf('%s_X', mName));
    c1.append_child_value('unit', 'm');
    c1.append_child_value('subject', subjName);

    % Y channel
    c2 = ch.append_child('channel');
    c2.append_child_value('label', sprintf('%s_Y', mName));
    c2.append_child_value('unit', 'm');
    c2.append_child_value('subject', subjName); 

    % Z channel
    c3 = ch.append_child('channel');
    c3.append_child_value('label', sprintf('%s_Z', mName));
    c3.append_child_value('unit', 'm');
    c3.append_child_value('subject', subjName);
end

outlet = lsl_outlet(info);
end
