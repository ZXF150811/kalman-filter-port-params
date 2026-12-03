function t = check_port_sourced_params(model)
%CHECK_PORT_SOURCED_PARAMS  Flag mask parameters whose dialog value is inert.
%
%   Implements the workaround documented in docs/root-cause-analysis.md,
%   section 6 ("规避方法"):
%
%     1. A mask parameter can be supplied by an input port. The relevant
%        source switches are TimeInvariantQ/R/N/G/H, ModelSource and
%        InitialEstimateSource on the Kalman Filter, and
%        ControllerParametersSource on the PID Controller.
%     2. Do not trust the mask Enabled/Visible state: it is dialog state that
%        only materializes after compilation, and the Kalman Filter A/B/C/D
%        parameters stay Enabled even then. The structural test is a promoted
%        input port with the same name as the parameter.
%     3. When such a port exists, the value the block uses is the port signal.
%        Trace the port upstream and report the source block; when the source
%        is a Constant, report its value.
%     4. For the PID Controller, report ControllerParametersSource so an
%        "external" configuration is visible in the result.
%
%   t = CHECK_PORT_SOURCED_PARAMS(model)   checks one model (path or name).
%   t = CHECK_PORT_SOURCED_PARAMS()        checks every models/*.slx under the
%                                          current folder.
%
%   The returned table has one row per shadowed parameter:
%     Block, Param, Port, DialogValue, Switch, Upstream, UpstreamType,
%     UpstreamValue, Status
%
%   A row means: model_query_params returns DialogValue for Param, but the
%   block actually uses the signal on Port. Read the value from Upstream
%   (UpstreamValue when it is a Constant), not from the tool output.
%
%   Models that this function loads are closed again before it returns;
%   models that were already loaded are left open.
%
%   Example
%     check_port_sourced_params('models/kf_q_port_repro.slx')
%     check_port_sourced_params
%
%   See also MODEL_QUERY_PARAMS, MODEL_READ.

if nargin == 0
    files = dir(fullfile(pwd, 'models', '*.slx'));
    if isempty(files)
        error('check_port_sourced_params:noModels', ...
            ['No models/*.slx found under %s.\n' ...
             'Pass a model path instead, for example:\n' ...
             '  check_port_sourced_params(''/path/to/model.slx'')'], pwd);
    end
    modelList = cell(1, numel(files));
    for k = 1:numel(files)
        modelList{k} = fullfile(files(k).folder, files(k).name);
    end
else
    modelList = {char(model)};
end

blockCol = {};
paramCol = {};
portCol = [];
dialogCol = {};
switchCol = {};
upstreamCol = {};
upstreamTypeCol = {};
upstreamValueCol = {};
statusCol = {};

for m = 1:numel(modelList)
    rows = localCheckModel(modelList{m});
    for k = 1:numel(rows)
        blockCol{end + 1} = rows(k).Block; %#ok<AGROW>
        paramCol{end + 1} = rows(k).Param; %#ok<AGROW>
        portCol(end + 1) = rows(k).Port; %#ok<AGROW>
        dialogCol{end + 1} = rows(k).DialogValue; %#ok<AGROW>
        switchCol{end + 1} = rows(k).Switch; %#ok<AGROW>
        upstreamCol{end + 1} = rows(k).Upstream; %#ok<AGROW>
        upstreamTypeCol{end + 1} = rows(k).UpstreamType; %#ok<AGROW>
        upstreamValueCol{end + 1} = rows(k).UpstreamValue; %#ok<AGROW>
        statusCol{end + 1} = rows(k).Status; %#ok<AGROW>
    end
end

t = table(blockCol', paramCol', portCol', dialogCol', switchCol', ...
    upstreamCol', upstreamTypeCol', upstreamValueCol', statusCol', ...
    'VariableNames', {'Block', 'Param', 'Port', 'DialogValue', 'Switch', ...
    'Upstream', 'UpstreamType', 'UpstreamValue', 'Status'});

if nargout == 0
    localPrint(t);
    clear t
end
end

% =========================================================================
function rows = localCheckModel(model)
rows = localEmptyRows();

[modelName, wasLoaded] = localLoad(model);
cleanup = onCleanup(@() localClose(modelName, wasLoaded));

warnState = warning('off', 'Simulink:Commands:FindSystemDefaultVariantsOptionWithVariantModel');
cleanupWarn = onCleanup(@() warning(warnState));

blocks = find_system(modelName, 'LookUnderMasks', 'all', ...
    'FollowLinks', 'on', 'Type', 'Block');
if isempty(blocks)
    return
end
blocks = blocks(strcmp(get_param(blocks, 'Mask'), 'on'));

rows = localEmptyRows();
for b = 1:numel(blocks)
    block = blocks{b};

    mo = Simulink.Mask.get(block);
    if isempty(mo)
        continue
    end
    maskParams = mo.Parameters;
    maskNames = cell(1, numel(maskParams));
    for k = 1:numel(maskParams)
        maskNames{k} = char(maskParams(k).Name);
    end

    portNames = localDirectInportNames(block);
    if isempty(portNames)
        continue
    end

    switchText = strjoin(localActiveSwitches(block, maskNames), ', ');

    pc = get_param(block, 'PortConnectivity');
    for port = 1:numel(portNames)
        name = portNames{port};
        if isempty(name) || ~any(strcmp(maskNames, name))
            continue
        end

        row = localRow();
        row.Block = block;
        row.Param = name;
        row.Port = port;
        row.DialogValue = char(get_param(block, name));
        row.Switch = switchText;

        if numel(pc) >= port && pc(port).SrcBlock > 0
            row.Upstream = getfullname(pc(port).SrcBlock);
            row.UpstreamType = char(get_param(row.Upstream, 'BlockType'));
            if strcmp(row.UpstreamType, 'Constant')
                row.UpstreamValue = localValueText( ...
                    char(get_param(row.Upstream, 'Value')), row.Upstream);
            end
            row.Status = 'port-sourced';
        else
            row.Status = 'unconnected';
        end

        rows(end + 1) = row; %#ok<AGROW>
    end
end
end

% =========================================================================
function rows = localEmptyRows()
rows = repmat(localRow(), 1, 0);
end

function row = localRow()
row = struct('Block', '', 'Param', '', 'Port', NaN, ...
    'DialogValue', '', 'Switch', '', 'Upstream', '', 'UpstreamType', '', ...
    'UpstreamValue', '', 'Status', '');
end

function [modelName, wasLoaded] = localLoad(model)
model = char(model);
if isfile(model)
    [~, modelName] = fileparts(model);
    wasLoaded = bdIsLoaded(modelName);
    if wasLoaded
        current = char(get_param(modelName, 'FileName'));
        if ~strcmpi(current, model)
            error('check_port_sourced_params:modelConflict', ...
                ['A different model named "%s" is already loaded from\n  %s\n' ...
                 'Close it (close_system(''%s'', 0)) and retry.'], ...
                modelName, current, modelName);
        end
    else
        load_system(model);
    end
else
    modelName = model;
    wasLoaded = bdIsLoaded(modelName);
    if ~wasLoaded
        load_system(modelName);
    end
end
end

function localClose(modelName, wasLoaded)
if ~wasLoaded
    close_system(modelName, 0);
end
end

function names = localDirectInportNames(blk)
% A promoted parameter port is a direct child Inport of the masked block.
% find_system also returns inports of nested subsystems, so filter by Parent.
ph = get_param(blk, 'PortHandles');
names = repmat({''}, 1, numel(ph.Inport));
inner = find_system(blk, 'LookUnderMasks', 'all', 'FollowLinks', 'on', ...
    'BlockType', 'Inport');
for k = 1:numel(inner)
    if ~strcmp(char(get_param(inner{k}, 'Parent')), blk)
        continue
    end
    idx = str2double(char(get_param(inner{k}, 'Port')));
    if idx >= 1 && idx <= numel(names)
        names{idx} = char(get_param(inner{k}, 'Name'));
    end
end
end

function list = localActiveSwitches(block, maskNames)
% Only the switches that are actually routing a parameter to a port: a
% "Time-invariant" checkbox that is off, ModelSource/InitialEstimateSource
% set to Input port, or ControllerParametersSource set to external.
list = {};
checks = { ...
    'TimeInvariantQ', 'off'; ...
    'TimeInvariantR', 'off'; ...
    'TimeInvariantN', 'off'; ...
    'TimeInvariantG', 'off'; ...
    'TimeInvariantH', 'off'; ...
    'ModelSource', 'Input port'; ...
    'InitialEstimateSource', 'Input port'; ...
    'ControllerParametersSource', 'external'};
for k = 1:size(checks, 1)
    name = checks{k, 1};
    if ~any(strcmp(maskNames, name))
        continue
    end
    try
        value = char(get_param(block, name));
    catch
        continue
    end
    if strcmp(value, checks{k, 2})
        list{end + 1} = sprintf('%s=%s', name, value); %#ok<AGROW>
    end
end
end

function value = localEval(expr, ctxBlk)
value = [];
try
    value = slResolve(expr, ctxBlk);
catch
    return
end
if ~(isnumeric(value) || islogical(value)) || ~isreal(value) || isempty(value)
    value = [];
end
end

function text = localValueText(raw, blk)
% A Constant holds an expression; show the literal as-is, and append the
% resolved number only when the expression is not already a number.
text = raw;
number = str2double(raw);
if ~isnan(number)
    return
end
value = localEval(raw, blk);
if isscalar(value)
    text = sprintf('%s (%g)', raw, value);
elseif ~isempty(value)
    text = sprintf('%s (%s)', raw, mat2str(size(value)));
end
end

function localPrint(t)
if isempty(t)
    fprintf('No port-sourced mask parameters found.\n');
    return
end

fprintf('%d port-sourced mask parameter(s) found.\n', height(t));
fprintf('The dialog value is inert; read the value from the upstream source.\n\n');

lastBlock = '';
for k = 1:height(t)
    if ~strcmp(t.Block{k}, lastBlock)
        fprintf('%s\n', t.Block{k});
        lastBlock = t.Block{k};
    end
    if isempty(t.Switch{k})
        fprintf('  %-8s dialog "%s" is inert\n', ...
            t.Param{k}, t.DialogValue{k});
    else
        fprintf('  %-8s dialog "%s" is inert  [%s]\n', ...
            t.Param{k}, t.DialogValue{k}, t.Switch{k});
    end
    if strcmp(t.Status{k}, 'unconnected')
        fprintf('           input port %d is not connected\n', t.Port(k));
    else
        fprintf('           input port %d <- %s (%s', ...
            t.Port(k), t.Upstream{k}, t.UpstreamType{k});
        if isempty(t.UpstreamValue{k})
            fprintf(')\n');
        else
            fprintf(', Value="%s")\n', t.UpstreamValue{k});
        end
    end
end
fprintf('\n');
end
