function cfg = loadConfig(yamlFile)
% loadConfig  Load a YAML configuration file into a MATLAB struct
%
% Example:
%   cfg = loadConfig('config.yaml');
%   disp(cfg.LSL_Folder)

arguments
    yamlFile (1,:) char = 'config.yaml'; 
end

cfg = loadYAML(yamlFile); 

end
