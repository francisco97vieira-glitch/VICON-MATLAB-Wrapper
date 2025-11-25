function s = loadYAML(filename)
% loadYAML  Minimal YAML reader with nested structs + inline lists.
%
%   cfg = loadYAML('config.yaml');

    txt   = fileread(filename);
    lines = regexp(txt, '\r?\n', 'split');

    s = struct();
    % Each element is a cell-array path, e.g. {}, {'Trident'}, {'Trident','Sub'}
    pathStack   = {{}};
    indentStack = 0;

    for i = 1:numel(lines)
        raw  = lines{i};
        line = strtrim(raw);

        % skip blank or comment
        if isempty(line) || startsWith(line, '#')
            continue;
        end

        % indentation = leading spaces
        indent = numel(raw) - numel(strtrim(raw));

        % pop until indentation matches
        while indent < indentStack(end)
            pathStack(end)   = [];
            indentStack(end) = [];
        end

        % split "key: value"
        tokens = regexp(line, '([^:]+):\s*(.*)', 'tokens', 'once');
        if isempty(tokens)
            continue;
        end
        key = strtrim(tokens{1});
        val = strtrim(tokens{2});

        % full path for this key
        parentPath = pathStack{end};
        keyPath    = [parentPath {key}];

        if isempty(val)
            % Nested block: ensure this is a struct and push to stack
            s = ensureStructPath(s, keyPath);
            pathStack{end+1}   = keyPath;
            indentStack(end+1) = indent;
        else
            % Leaf value: parse scalar / list
            parsed = parseYamlValue(val);
            s = setNestedField(s, keyPath, parsed);
        end
    end
end

% -------------------------------------------------------------------------
function s = ensureStructPath(s, path)
% Ensure that s.(path{:}) exists and is a struct
    if isempty(path)
        return;
    end
    exists = true;
    try
        cur = getfield(s, path{:}); %#ok<GFLD>
    catch
        exists = false;
    end
    if ~exists || ~isstruct(cur)
        s = setNestedField(s, path, struct());
    end
end

% -------------------------------------------------------------------------
function s = setNestedField(s, path, value)
% Recursively set s.(path{1}).(path{2})...(path{end}) = value

    if numel(path) == 1
        s.(path{1}) = value;
        return;
    end

    head = path{1};
    tail = path(2:end);

    if ~isfield(s, head) || ~isstruct(s.(head))
        s.(head) = struct();
    end

    s.(head) = setNestedField(s.(head), tail, value);
end

% -------------------------------------------------------------------------
function v = parseYamlValue(val)
% Parse YAML scalar or inline list "[a, b, c]"

    % Inline list?
    if startsWith(val, '[') && endsWith(val, ']')
        inner = strtrim(val(2:end-1));
        if isempty(inner)
            v = {};
            return;
        end
        parts = regexp(inner, '\s*,\s*', 'split');
        v = cell(1, numel(parts));
        for k = 1:numel(parts)
            v{k} = parseYamlScalar(parts{k});
        end
        return;
    end

    % Scalar
    v = parseYamlScalar(val);
end

% -------------------------------------------------------------------------
function v = parseYamlScalar(val)
% Parse a single scalar: number / bool / string (with or without quotes)

    % Strip matching single/double quotes
    if (startsWith(val, '"') && endsWith(val, '"')) || ...
       (startsWith(val, '''') && endsWith(val, ''''))
        val = val(2:end-1);
    end

    % Boolean
    if strcmpi(val, 'true')
        v = true;
        return;
    elseif strcmpi(val, 'false')
        v = false;
        return;
    end

    % Numeric
    num = str2double(val);
    if ~isnan(num)
        v = num;
        return;
    end

    % Fallback: plain string
    v = val;
end
