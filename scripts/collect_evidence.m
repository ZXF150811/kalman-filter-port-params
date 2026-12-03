function collect_evidence()
%COLLECT_EVIDENCE Capture the Simulink-side facts behind the SATK parameter
%   reporting issue, and write them to <repo>/evidence/simulink_evidence.txt.
%
%   For each reproduced model the evidence shows:
%     * the value Simulink stores in the block dialog,
%     * whether the mask parameter is enabled before/after compilation,
%     * the promoted input port that actually supplies the value,
%     * the upstream source value connected to that port.

repoRoot = fileparts(fileparts(mfilename('fullpath')));
modelDir = fullfile(repoRoot, 'models');
evDir = fullfile(repoRoot, 'evidence');
if ~isfolder(evDir)
    mkdir(evDir);
end

txtFile = fullfile(evDir, 'simulink_evidence.txt');
fid = fopen(txtFile, 'w');
cleanup = onCleanup(@() fclose(fid));

% Compile the models with a temporary working folder so the generated slprj
% cache does not pollute the reproduction workspace.
oldDir = pwd;
cd(tempdir);
restoreDir = onCleanup(@() cd(oldDir));

fprintf(fid, 'SATK Kalman Filter input-port parameter - Simulink-side evidence\n');
fprintf(fid, '=============================================================\n\n');
fprintf(fid, 'Date           : %s\n', char(datetime('now', 'Format', 'yyyy-MM-dd HH:mm:ss')));
fprintf(fid, 'MATLAB version : %s\n', version);
fprintf(fid, 'Computer       : %s\n\n', computer);
fprintf(fid, ['Note: the Enabled/Visible state of a mask parameter is dialog state\n' ...
    'that Simulink materializes when the mask is initialized. Right after a\n' ...
    'plain load it can still show the mask-definition default, so both the\n' ...
    'fresh-load and post-compile states are recorded below.\n\n']);

evidenceKfQ(fid, fullfile(modelDir, 'kf_q_port_repro.slx'));
evidenceKfModelPort(fid, fullfile(modelDir, 'kf_model_port_repro.slx'));
evidencePid(fid, fullfile(modelDir, 'pid_external_param_repro.slx'));

fprintf('\nEvidence written to:\n  %s\n', txtFile);
end

% -------------------------------------------------------------------------
function evidenceKfQ(fid, modelPath)
load_system(modelPath);
[~, m] = fileparts(modelPath);
kf = [m '/KF'];

fprintf(fid, '----------------------------------------------------------------\n');
fprintf(fid, '1) %s  (Kalman Filter, Q from input port)\n', m);
fprintf(fid, '----------------------------------------------------------------\n');

fprintf(fid, 'get_param(KF, ...):\n');
for nm = {'TimeInvariantQ', 'Q', 'R', 'ModelSource', 'Ts'}
    fprintf(fid, '  %-20s = "%s"\n', nm{1}, get_param(kf, nm{1}));
end

fprintf(fid, '\nMask state of Q:\n');
printMaskState(fid, '  fresh load : ', kf, {'Q'});
set_param(m, 'SimulationCommand', 'update');
printMaskState(fid, '  compiled   : ', kf, {'Q'});
fprintf(fid, '  (Time-invariant Q is "%s", so Q is supplied by the Q input port.)\n', ...
    get_param(kf, 'TimeInvariantQ'));

fprintf(fid, '\nPromoted input ports (direct children of the masked block):\n');
portNames = printDirectInports(fid, kf);

fprintf(fid, '\nBlock port counts : %s\n', mat2str(get_param(kf, 'Ports')));
pc = get_param(kf, 'PortConnectivity');
qPort = 3;
if numel(pc) >= qPort && pc(qPort).SrcBlock > 0
    srcBlk = getfullname(pc(qPort).SrcBlock);
    fprintf(fid, 'Q port (%d, "%s") upstream source: %s\n', qPort, portNames(qPort), srcBlk);
    fprintf(fid, '  source Value          : "%s"\n', get_param(srcBlk, 'Value'));
    fprintf(fid, '  source SampleTime     : "%s"\n', get_param(srcBlk, 'SampleTime'));
end

fprintf(fid, '\nMask workspace values derived from the stored dialog Q:\n');
ws = Simulink.Mask.get(kf).getWorkspaceVariables;
for k = 1:numel(ws)
    if any(strcmp(ws(k).Name, {'Q', 'Q_I', 'nw'}))
        v = ws(k).Value;
        if isnumeric(v) && isscalar(v)
            fprintf(fid, '  %-6s = %g\n', ws(k).Name, v);
        elseif isnumeric(v) && numel(v) <= 4
            fprintf(fid, '  %-6s = %s\n', ws(k).Name, mat2str(v));
        end
    end
end
fprintf(fid, '\n');

close_system(m, 0);
end

% -------------------------------------------------------------------------
function evidenceKfModelPort(fid, modelPath)
load_system(modelPath);
[~, m] = fileparts(modelPath);
kf = [m '/KF'];

fprintf(fid, '----------------------------------------------------------------\n');
fprintf(fid, '2) %s  (Kalman Filter, A/B/C/D from input ports)\n', m);
fprintf(fid, '----------------------------------------------------------------\n');

fprintf(fid, 'get_param(KF, ...):\n');
for nm = {'ModelSource', 'A', 'B', 'C', 'D', 'NumberOfStates', 'Ts'}
    fprintf(fid, '  %-20s = "%s"\n', nm{1}, get_param(kf, nm{1}));
end

fprintf(fid, '\nMask state of A/B/C/D:\n');
printMaskState(fid, '  fresh load : ', kf, {'A', 'B', 'C', 'D'});
set_param(m, 'SimulationCommand', 'update');
printMaskState(fid, '  compiled   : ', kf, {'A', 'B', 'C', 'D'});
fprintf(fid, '  (Model source is "%s"; the values above are not used. Note that\n', ...
    get_param(kf, 'ModelSource'));
fprintf(fid, '   A/B/C/D stay Enabled even after compilation, because the dialog\n');
fprintf(fid, '   hides them through the ModelSource dialog control rather than by\n');
fprintf(fid, '   disabling each mask parameter.)\n');

fprintf(fid, '\nPromoted input ports (direct children of the masked block):\n');
portNames = printDirectInports(fid, kf);

pc = get_param(kf, 'PortConnectivity');
fprintf(fid, '\nEffective values supplied through the A/B/C/D ports:\n');
for k = 3:6
    if numel(pc) >= k && pc(k).SrcBlock > 0
        srcBlk = getfullname(pc(k).SrcBlock);
        fprintf(fid, '  port %d (%s): %s = "%s"\n', k, portNames(k), ...
            get_param(srcBlk, 'Name'), get_param(srcBlk, 'Value'));
    end
end
fprintf(fid, '\n');

close_system(m, 0);
end

% -------------------------------------------------------------------------
function evidencePid(fid, modelPath)
load_system(modelPath);
[~, m] = fileparts(modelPath);
pid = [m '/PID'];

fprintf(fid, '----------------------------------------------------------------\n');
fprintf(fid, '3) %s  (PID Controller, P/I/D/N from input ports)\n', m);
fprintf(fid, '----------------------------------------------------------------\n');

fprintf(fid, 'get_param(PID, ...):\n');
for nm = {'ControllerParametersSource', 'P', 'I', 'D', 'N'}
    fprintf(fid, '  %-28s = "%s"\n', nm{1}, get_param(pid, nm{1}));
end

fprintf(fid, '\nMask state of P/I/D/N:\n');
printMaskState(fid, '  fresh load : ', pid, {'P', 'I', 'D', 'N'});
set_param(m, 'SimulationCommand', 'update');
printMaskState(fid, '  compiled   : ', pid, {'P', 'I', 'D', 'N'});

fprintf(fid, '\nPromoted input ports (direct children of the masked block):\n');
printDirectInports(fid, pid);
fprintf(fid, '  (Effective P/I/D/N come from these ports; the dialog values are stale.)\n');
fprintf(fid, '\n');

close_system(m, 0);
end

% -------------------------------------------------------------------------
function printMaskState(fid, prefix, blk, names)
mo = Simulink.Mask.get(blk);
for k = 1:numel(names)
    p = mo.getParameter(names{k});
    fprintf(fid, '%s%-4s Enabled="%s" Visible="%s" Value="%s"\n', ...
        prefix, names{k}, p.Enabled, p.Visible, string(p.Value));
end
end

% -------------------------------------------------------------------------
function portNames = printDirectInports(fid, blk)
% The default find_system variant behavior is fine for finding promoted
% inports; silence the informational warning to keep the evidence readable.
warnState = warning('off', 'Simulink:Commands:FindSystemDefaultVariantsOptionWithVariantModel');
cleanupWarn = onCleanup(@() warning(warnState));
inners = find_system(blk, 'LookUnderMasks', 'all', 'FollowLinks', 'on', ...
    'BlockType', 'Inport');
nIn = numel(get_param(blk, 'PortHandles').Inport);
portNames = strings(1, nIn);
for k = 1:numel(inners)
    if strcmp(get_param(inners{k}, 'Parent'), blk)
        port = str2double(get_param(inners{k}, 'Port'));
        portNames(port) = string(get_param(inners{k}, 'Name'));
        fprintf(fid, '  %-45s port %d\n', inners{k}, port);
    end
end
end
