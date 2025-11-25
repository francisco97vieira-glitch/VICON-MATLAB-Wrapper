function outlet = createLSLOutletForTrident(lib_lsl, devName)
    % 6 channels: AccX/Y/Z, GyroX/Y/Z
    info = lsl_streaminfo( ...
        lib_lsl, ...
        ['Trident_' devName], ...   % stream name
        'IMU', ...                  % type
        6, ...                      % channel count
        150, ...                    % nominal rate
        'cf_float32', ...           % float32 samples
        ['Trident_' devName '_uid'] ...
    );

    % Describe channels
    ch = info.desc().append_child('channels');
    labels = ["AccelX","AccelY","AccelZ","GyroX","GyroY","GyroZ"];

    for i = 1:6
        c = ch.append_child('channel');
        c.append_child_value('label', labels(i));
        c.append_child_value('unit', 'SI');
    end

    outlet = lsl_outlet(info);
end
