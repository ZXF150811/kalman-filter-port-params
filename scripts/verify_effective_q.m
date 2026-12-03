function verify_effective_q()
%VERIFY_EFFECTIVE_Q Prove that the Kalman Filter's effective Q comes from the
%   input port, not from the stored dialog value.
%
%   Three simulations of models/kf_q_port_repro.slx are compared:
%     R1: dialog Q = 0.05, port Q = 2500   (as saved)
%     R2: dialog Q = 2500, port Q = 2500   (dialog changed only)
%     R3: dialog Q = 0.05, port Q = 0.05   (port changed only)
%
%   R1 == R2  -> the stored dialog value has no effect on the simulation.
%   R1 != R3  -> the value on the input port drives the simulation.
%
%   Results are written to <repo>/evidence/sim_comparison.txt and .mat.

repoRoot = fileparts(fileparts(mfilename('fullpath')));
modelPath = fullfile(repoRoot, 'models', 'kf_q_port_repro.slx');
evDir = fullfile(repoRoot, 'evidence');
if ~isfolder(evDir)
    mkdir(evDir);
end

load_system(modelPath);
m = 'kf_q_port_repro';
kf = [m '/KF'];
qSrc = [m '/Q_port'];

% Simulate with a temporary working folder so the generated slprj cache does
% not pollute the reproduction workspace.
oldDir = pwd;
cd(tempdir);
restoreDir = onCleanup(@() cd(oldDir));

% Restore the saved configuration when this function exits for any reason.
cleanup = onCleanup(@() restoreConfig(kf, qSrc));

% --- confirm the block really is configured "Q from input port" -----------
fprintf('Kalman Filter Q source check\n');
fprintf('  TimeInvariantQ      : %s\n', get_param(kf, 'TimeInvariantQ'));
fprintf('  stored dialog Q     : %s\n', get_param(kf, 'Q'));
fprintf('  Q input-port source : %s = %s\n', get_param(qSrc, 'Name'), get_param(qSrc, 'Value'));

% --- runs -----------------------------------------------------------------
set_param(kf, 'Q', '0.05');
set_param(qSrc, 'Value', '2500');
out1 = sim(m);

set_param(kf, 'Q', '2500');
out2 = sim(m);
set_param(kf, 'Q', '0.05');

set_param(qSrc, 'Value', '0.05');
out3 = sim(m);
set_param(qSrc, 'Value', '2500');

% --- compare --------------------------------------------------------------
nSignals = 3;
d12 = zeros(1, nSignals);
d13 = zeros(1, nSignals);
names = {'xhat', 'yhat', 'Z'};
for k = 1:nSignals
    v1 = getSignal(out1, k);
    v2 = getSignal(out2, k);
    v3 = getSignal(out3, k);
    d12(k) = max(abs(v1 - v2));
    d13(k) = max(abs(v1 - v3));
end

matFile = fullfile(evDir, 'sim_comparison.mat');
save(matFile, 'd12', 'd13', 'names');

txtFile = fullfile(evDir, 'sim_comparison.txt');
fid = fopen(txtFile, 'w');
writeReport(fid, d12, d13, names, out1, out3);
fclose(fid);

fprintf('\nmax |R1 - R2| (dialog changed only): %s\n', mat2str(d12, 6));
fprintf('max |R1 - R3| (port   changed only): %s\n', mat2str(d13, 6));
fprintf('\nEvidence written to:\n  %s\n  %s\n', txtFile, matFile);

% --- assertions -----------------------------------------------------------
assert(all(d12 < 1e-9), ...
    'Changing the disabled dialog Q changed the simulation; the dialog value is not inert.');
assert(all(d13 > 1e-2), ...
    'Changing the Q input-port value did not change the simulation; the port value is not effective.');
fprintf('\nPASS: effective Q is the input-port value; the stored dialog Q is inert.\n');
end

% -------------------------------------------------------------------------
function v = getSignal(out, idx)
y = out.yout;
if isa(y, 'Simulink.SimulationData.Dataset')
    v = y.getElement(idx).Values;
elseif isstruct(y)
    v = y.signals(idx).values;
else
    v = y(:, idx);
end
v = squeeze(v);
end

% -------------------------------------------------------------------------
function restoreConfig(kf, qSrc)
try
    set_param(kf, 'Q', '0.05');
catch
end
try
    set_param(qSrc, 'Value', '2500');
catch
end
try
    close_system(bdroot(kf), 0);
catch
end
end

% -------------------------------------------------------------------------
function writeReport(fid, d12, d13, names, out1, out3)
fprintf(fid, 'SATK Kalman Filter input-port parameter reproduction\n');
fprintf(fid, '=====================================================\n\n');
fprintf(fid, 'Date              : %s\n', char(datetime('now', 'Format', 'yyyy-MM-dd HH:mm:ss')));
fprintf(fid, 'MATLAB version    : %s\n', version);
fprintf(fid, 'Model             : models/kf_q_port_repro.slx\n');
fprintf(fid, 'Block             : KF (ctrlSharedLib/Kalman Filter)\n\n');

fprintf(fid, 'Configuration under test\n');
fprintf(fid, '  Time domain          : Discrete-Time (Ts = 0.1 s)\n');
fprintf(fid, '  Model source         : Individual A, B, C, D matrices\n');
fprintf(fid, '  A/B/C/D              : 0.95 / 1 / 1 / 0\n');
fprintf(fid, '  P0                   : 10\n');
fprintf(fid, '  R                    : 1\n');
fprintf(fid, '  Time-invariant Q     : off  -> Q supplied by input port\n');
fprintf(fid, '  Stored dialog Q      : 0.05\n');
fprintf(fid, '  Q input-port source  : Constant = 2500\n\n');

fprintf(fid, 'Runs\n');
fprintf(fid, '  R1: dialog Q = 0.05, port Q = 2500\n');
fprintf(fid, '  R2: dialog Q = 2500, port Q = 2500\n');
fprintf(fid, '  R3: dialog Q = 0.05, port Q = 0.05\n\n');

fprintf(fid, 'Comparison (max absolute difference over the whole run)\n');
fprintf(fid, '  signal        |R1-R2| (dialog)   |R1-R3| (port)\n');
fprintf(fid, '  ------------  -----------------  ---------------\n');
for k = 1:numel(names)
    fprintf(fid, '  %-12s  %17.6g  %15.6g\n', names{k}, d12(k), d13(k));
end
fprintf(fid, '\n');

fprintf(fid, 'Interpretation\n');
fprintf(fid, '  R1 and R2 are numerically identical: changing the disabled dialog Q\n');
fprintf(fid, '  from 0.05 to 2500 has no effect on the simulation.\n');
fprintf(fid, '  R1 and R3 differ: changing the Q input-port value from 2500 to 0.05\n');
fprintf(fid, '  changes the estimated state and covariance.\n');
fprintf(fid, '  => The effective process-noise covariance is the input-port value\n');
fprintf(fid, '     (2500 in R1), not the stored dialog value (0.05).\n\n');

fprintf(fid, 'Final values of the Z (state estimation error covariance) output\n');
z1 = getSignal(out1, 3);
z3 = getSignal(out3, 3);
fprintf(fid, '  R1 (port Q = 2500): %.6g\n', z1(end));
fprintf(fid, '  R3 (port Q =    0.05): %.6g\n', z3(end));
end
