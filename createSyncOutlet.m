function outlet = createSyncOutlet(lib_lsl, fs)
    info = lsl_streaminfo( ...
        lib_lsl, ...
        'Sync', ...   % stream name
        'LockLab', ...                  % type
        1, ...                      % channel count
        fs, ...                    % nominal rate
        'cf_double64', ...           % float32 samples
        'Trident_VICON_Sync' ...
    );

    % Describe channels
    ch = info.desc().append_child('channels');
    c = ch.append_child('channel');
    c.append_child_value('label', 'In1');
    c.append_child_value('unit', 'SI');


    outlet = lsl_outlet(info);
end
