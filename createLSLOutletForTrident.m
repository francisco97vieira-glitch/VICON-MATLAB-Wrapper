function outlet = createLSLOutletForTrident(lib_lsl, devName, labels, fs, chunksize)
    % 6 channels: AccX/Y/Z, GyroX/Y/Z
    devName = char(devName); 
    info = lsl_streaminfo( ...
        lib_lsl, ...
        ['Trident_' devName], ...   % stream name
        'IMU', ...                  % type
        numel(labels), ...                      % channel count
        fs, ...                    % nominal rate
        'cf_double64', ...           % float32 samples
        ['Trident_' devName '_uid'] ...
    );

    % Describe channels
    ch = info.desc().append_child('channels');

    for i = 1:numel(labels)
        c = ch.append_child('channel');
        c.append_child_value('label', char(labels{i}));
        c.append_child_value('unit', 'SI');
    end

    outlet = lsl_outlet(info, chunksize);
end
