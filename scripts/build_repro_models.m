function build_repro_models()
%BUILD_REPRO_MODELS Build the SATK Kalman Filter input-port parameter repro models.
%
%   The models are intentionally built from a script so the reproduction is
%   self-contained and can be re-created from a clean MATLAB session.
%
%   Models created in <repo>/models:
%     kf_q_port_repro.slx          Kalman Filter with Q supplied by an input port
%     kf_model_port_repro.slx      Kalman Filter with A/B/C/D supplied by input ports
%     pid_external_param_repro.slx PID Controller with P/I/D/N supplied by input ports
%
%   Run from MATLAB:
%     cd <repo>
%     addpath('scripts'); build_repro_models

repoRoot = fileparts(fileparts(mfilename('fullpath')));
modelDir = fullfile(repoRoot, 'models');
if ~isfolder(modelDir)
    mkdir(modelDir);
end

fprintf('SATK Kalman Filter repro - building models in:\n  %s\n', modelDir);
fprintf('MATLAB %s\n', version);

ensureLibraryLoaded('ctrlSharedLib');
ensureLibraryLoaded('slpidlib');

buildKfQPort(fullfile(modelDir, 'kf_q_port_repro.slx'));
buildKfModelPort(fullfile(modelDir, 'kf_model_port_repro.slx'));
buildPidExternal(fullfile(modelDir, 'pid_external_param_repro.slx'));

fprintf('\nAll reproduction models built successfully.\n');
end

% -------------------------------------------------------------------------
function ensureLibraryLoaded(lib)
if ~bdIsLoaded(lib)
    load_system(lib);
end
end

% -------------------------------------------------------------------------
function m = newModel(name)
if bdIsLoaded(name)
    close_system(name, 0);
end
new_system(name);
m = name;
end

% -------------------------------------------------------------------------
function configureDiscreteModel(m, stopTime, fixedStep)
set_param(m, 'SolverType', 'Fixed-step');
set_param(m, 'Solver', 'FixedStepDiscrete');
set_param(m, 'FixedStep', fixedStep);
set_param(m, 'StopTime', stopTime);
set_param(m, 'SaveOutput', 'on');
set_param(m, 'SaveFormat', 'StructureWithTime');
set_param(m, 'SaveTime', 'on');
end

% -------------------------------------------------------------------------
function addSource(m, name, libPath, varargin)
blk = [m '/' name];
add_block(libPath, blk, 'Position', varargin{1});
params = varargin(2:end);
for k = 1:2:numel(params)
    set_param(blk, params{k}, params{k+1});
end
end

% -------------------------------------------------------------------------
function buildKfQPort(outFile)
name = 'kf_q_port_repro';
m = newModel(name);

add_block('ctrlSharedLib/Kalman Filter', [m '/KF'], ...
    'Position', [360 95 500 215]);
kf = [m '/KF'];

% --- Kalman Filter configuration: Q comes from an input port ---------------
set_param(kf, 'TimeDomain', 'Discrete-Time');
set_param(kf, 'UseCurrentEstimator', 'on');
set_param(kf, 'ModelSource', 'Individual A, B, C, D matrices');
set_param(kf, 'A', '0.95');
set_param(kf, 'B', '1');
set_param(kf, 'C', '1');
set_param(kf, 'D', '0');
set_param(kf, 'Ts', '0.1');
set_param(kf, 'InitialEstimateSource', 'Dialog');
set_param(kf, 'X0', '0');
set_param(kf, 'P0', '10');
set_param(kf, 'Q', '0.05');      % stored dialog value (NOT the effective Q)
set_param(kf, 'R', '1');
set_param(kf, 'TimeInvariantQ', 'off');   % -> Q input port
set_param(kf, 'TimeInvariantR', 'on');
set_param(kf, 'TimeInvariantN', 'on');
set_param(kf, 'UseGH', 'off');
set_param(kf, 'AddInputPort', 'on');
set_param(kf, 'OutputEstimatedY', 'on');
set_param(kf, 'OutputP', 'on');

% --- Stimulus: Q port carries a value very different from the dialog value --
addSource(m, 'u', 'simulink/Sources/Constant', [80 95 140 125], ...
    'Value', '0.3', 'SampleTime', '0.1');
addSource(m, 'y', 'simulink/Sources/Sine Wave', [80 160 140 200], ...
    'Amplitude', '1', 'Frequency', '1', 'Phase', '0', 'Bias', '0', ...
    'SampleTime', '0.1');
addSource(m, 'Q_port', 'simulink/Sources/Constant', [80 235 140 265], ...
    'Value', '2500', 'SampleTime', '0.1');

add_block('simulink/Sinks/Out1', [m '/xhat'], 'Position', [580 95 610 109]);
add_block('simulink/Sinks/Out1', [m '/yhat'], 'Position', [580 140 610 154]);
add_block('simulink/Sinks/Out1', [m '/Z'],    'Position', [580 185 610 199]);

add_line(m, 'u/1',      'KF/1', 'autorouting', 'on');
add_line(m, 'y/1',      'KF/2', 'autorouting', 'on');
add_line(m, 'Q_port/1', 'KF/3', 'autorouting', 'on');
add_line(m, 'KF/1', 'xhat/1', 'autorouting', 'on');
add_line(m, 'KF/2', 'yhat/1', 'autorouting', 'on');
add_line(m, 'KF/3', 'Z/1',    'autorouting', 'on');

configureDiscreteModel(m, '5', '0.1');
save_system(m, outFile);
fprintf('  built %s\n', outFile);
close_system(m, 0);
end

% -------------------------------------------------------------------------
function buildKfModelPort(outFile)
name = 'kf_model_port_repro';
m = newModel(name);

add_block('ctrlSharedLib/Kalman Filter', [m '/KF'], ...
    'Position', [420 80 560 240]);
kf = [m '/KF'];

set_param(kf, 'TimeDomain', 'Discrete-Time');
set_param(kf, 'UseCurrentEstimator', 'on');
set_param(kf, 'ModelSource', 'Individual A, B, C, D matrices');
% Deliberately stale dialog values; the effective matrices come from ports.
set_param(kf, 'A', '0.5');
set_param(kf, 'B', '2');
set_param(kf, 'C', '0.7');
set_param(kf, 'D', '0.1');
set_param(kf, 'Ts', '0.1');
set_param(kf, 'InitialEstimateSource', 'Dialog');
set_param(kf, 'X0', '0');
set_param(kf, 'P0', '10');
set_param(kf, 'Q', '0.05');
set_param(kf, 'R', '1');
set_param(kf, 'TimeInvariantQ', 'on');
set_param(kf, 'TimeInvariantR', 'on');
set_param(kf, 'TimeInvariantN', 'on');
set_param(kf, 'UseGH', 'off');
set_param(kf, 'AddInputPort', 'on');
set_param(kf, 'OutputEstimatedY', 'off');
set_param(kf, 'OutputP', 'off');
% Switch A/B/C/D to input ports (dialog A/B/C/D remain stored but hidden).
set_param(kf, 'ModelSource', 'Input port');
set_param(kf, 'NumberOfStates', '1');
set_param(kf, 'NumberOfInputs', '1');
set_param(kf, 'NumberOfOutputs', '1');
set_param(kf, 'Ts', '0.1');

addSource(m, 'u', 'simulink/Sources/Constant', [80 80 140 110], ...
    'Value', '0.3', 'SampleTime', '0.1');
addSource(m, 'y', 'simulink/Sources/Sine Wave', [80 140 140 180], ...
    'Amplitude', '1', 'Frequency', '1', 'Phase', '0', 'Bias', '0', ...
    'SampleTime', '0.1');
addSource(m, 'A_port', 'simulink/Sources/Constant', [80 210 140 240], ...
    'Value', '0.95', 'SampleTime', '0.1');
addSource(m, 'B_port', 'simulink/Sources/Constant', [80 265 140 295], ...
    'Value', '1', 'SampleTime', '0.1');
addSource(m, 'C_port', 'simulink/Sources/Constant', [80 320 140 350], ...
    'Value', '1', 'SampleTime', '0.1');
addSource(m, 'D_port', 'simulink/Sources/Constant', [80 375 140 405], ...
    'Value', '0', 'SampleTime', '0.1');

add_block('simulink/Sinks/Out1', [m '/xhat'], 'Position', [640 95 670 109]);

add_line(m, 'u/1',      'KF/1', 'autorouting', 'on');
add_line(m, 'y/1',      'KF/2', 'autorouting', 'on');
add_line(m, 'A_port/1', 'KF/3', 'autorouting', 'on');
add_line(m, 'B_port/1', 'KF/4', 'autorouting', 'on');
add_line(m, 'C_port/1', 'KF/5', 'autorouting', 'on');
add_line(m, 'D_port/1', 'KF/6', 'autorouting', 'on');
add_line(m, 'KF/1', 'xhat/1', 'autorouting', 'on');

configureDiscreteModel(m, '5', '0.1');
save_system(m, outFile);
fprintf('  built %s\n', outFile);
close_system(m, 0);
end

% -------------------------------------------------------------------------
function buildPidExternal(outFile)
name = 'pid_external_param_repro';
m = newModel(name);

add_block('slpidlib/PID Controller', [m '/PID'], ...
    'Position', [360 95 440 245]);
pid = [m '/PID'];
set_param(pid, 'ControllerParametersSource', 'external');
% Stale dialog values; effective P/I/D/N come from the input ports.
set_param(pid, 'P', '1');
set_param(pid, 'I', '1');
set_param(pid, 'D', '0');
set_param(pid, 'N', '100');
set_param(pid, 'TimeDomain', 'Discrete-time');
set_param(pid, 'SampleTime', '0.1');

addSource(m, 'u', 'simulink/Sources/Sine Wave', [80 95 140 135], ...
    'Amplitude', '1', 'Frequency', '1', 'Phase', '0', 'Bias', '0', ...
    'SampleTime', '0.1');
addSource(m, 'P_port', 'simulink/Sources/Constant', [80 160 140 190], ...
    'Value', '7', 'SampleTime', '0.1');
addSource(m, 'I_port', 'simulink/Sources/Constant', [80 210 140 240], ...
    'Value', '3', 'SampleTime', '0.1');
addSource(m, 'D_port', 'simulink/Sources/Constant', [80 260 140 290], ...
    'Value', '0', 'SampleTime', '0.1');
addSource(m, 'N_port', 'simulink/Sources/Constant', [80 310 140 340], ...
    'Value', '100', 'SampleTime', '0.1');

add_block('simulink/Sinks/Out1', [m '/y'], 'Position', [540 150 570 164]);

add_line(m, 'u/1',      'PID/1', 'autorouting', 'on');
add_line(m, 'P_port/1', 'PID/2', 'autorouting', 'on');
add_line(m, 'I_port/1', 'PID/3', 'autorouting', 'on');
add_line(m, 'D_port/1', 'PID/4', 'autorouting', 'on');
add_line(m, 'N_port/1', 'PID/5', 'autorouting', 'on');
add_line(m, 'PID/1', 'y/1', 'autorouting', 'on');

configureDiscreteModel(m, '2', '0.1');
save_system(m, outFile);
fprintf('  built %s\n', outFile);
close_system(m, 0);
end
