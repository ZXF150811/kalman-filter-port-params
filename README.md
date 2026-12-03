# SATK MCP — Kalman Filter input-port parameter reproduction

This workspace reproduces and root-causes the SATK MCP issue where a Kalman Filter
parameter that is supplied through an input port is reported as the value stored in
the block dialog.

**Verdict: confirmed.** `model_query_params` returns the stored dialog value
(`Q: "0.05"`) while the effective value is the value on the Q input port (`2500`).
Compiling the model does not change the result. The same class of problem affects
Kalman Filter A/B/C/D (Model source = Input port) and PID Controller external
parameters.

## Quick start

```matlab
cd('<path-to-this-repo>')
addpath('scripts')

build_repro_models   % create the three models under models/
verify_effective_q   % 3-run simulation proof; writes evidence/sim_comparison.*
collect_evidence     % Simulink-side evidence; writes evidence/simulink_evidence.txt
```

Then query the model through the SATK MCP tools (from an agent session):

```text
model_read(model=<abs>/models/kf_q_port_repro.slx, scope=root, depth=0)
model_query_params(model=<abs>/models/kf_q_port_repro.slx,
                   targets=["blk_1"],
                   params=["Q","TimeInvariantQ","R","ModelSource"],
                   compile=false)
```

`model_query_params` returns `Q: "0.05"`, while `model_read` shows the Q input port
wired from `Q_port` (Constant = 2500).

## What is in this workspace

| Path | Purpose |
|---|---|
| `models/kf_q_port_repro.slx` | Kalman Filter with Q supplied by an input port (dialog Q = 0.05, port = 2500) |
| `models/kf_model_port_repro.slx` | Kalman Filter with A/B/C/D supplied by input ports |
| `models/pid_external_param_repro.slx` | PID Controller with external (port) P/I/D/N |
| `scripts/build_repro_models.m` | Rebuilds every model from scratch |
| `scripts/verify_effective_q.m` | Three simulations proving the dialog Q is inert and the port Q is effective |
| `scripts/collect_evidence.m` | Captures `get_param`, mask state, promoted ports, upstream sources |
| `evidence/sim_comparison.txt` | Simulation comparison table |
| `evidence/mcp_evidence.txt` | Verbatim SATK MCP outputs and environment |
| `evidence/simulink_evidence.txt` | Simulink-side evidence |
| `evidence/profile_*.txt` | MATLAB profiler call trees for `model_query_params` / `model_read` |
| `docs/root-cause-analysis.md` | Full analysis, root cause, impact, workarounds, fix recommendations |
| `docs/skill-usage.md` | Verified walkthrough of the agent skill: prompt, MCP call, output |
| `issues/BUG-001-*.md` | Standalone bug report for handoff |
| `.dsh/skills/kalman-filter-port-params/` | Agent skill that runs the port-parameter check through MATLAB MCP |

## Decisive simulation result

| Run | Dialog Q | Port Q | max \|R1−R2\| | max \|R1−R3\| |
|---|---|---|---|---|
| R1 | 0.05 | 2500 | — | — |
| R2 | 2500 | 2500 | 0 | — |
| R3 | 0.05 | 0.05 | — | 1.59562 (xhat/yhat), 0.83216 (Z) |

- R1 == R2: changing the disabled dialog value has **no** effect.
- R1 != R3: changing the input-port value does have an effect.
- Therefore the effective Q is the port value (2500), not the dialog value (0.05).

## Agent skill

`.dsh/skills/kalman-filter-port-params/` is a DeepSeek Harness project skill. It
tells an agent to check whether a Kalman Filter or PID Controller parameter is
supplied by an input port before trusting `model_query_params`, and it ships the
MATLAB function that does the check:

```matlab
addpath('.dsh/skills/kalman-filter-port-params/scripts')
check_port_sourced_params('models/kf_q_port_repro.slx')
% Q  dialog "0.05" is inert [TimeInvariantQ=off]
%    input port 3 <- kf_q_port_repro/Q_port (Constant, Value="2500")
```

The agent runs it through the MATLAB MCP server (`evaluate_matlab_code` with
`project_path` set to the skill's `scripts/` folder, instead of `addpath`), so the
workaround needs no change to SATK or to the MCP tools. DSH discovers the skill automatically when
working in this repository; symlink the directory into `~/.dsh/skills` to make it
available in other workspaces. See [docs/skill-usage.md](docs/skill-usage.md) for a
verified end-to-end walkthrough: the prompt, the skill load, the MCP call and its
output.

## Environment

- MATLAB R2026b (26.2.0.3386108), macOS 27.2.1 arm64 (maca64)
- SATK toolkit 2026.09.d, tools 1.0.28
- Simulink 26.2, Control System Toolbox 26.2, System Identification Toolbox 26.2

The customer report refers to R2026a. The R2026a documentation describes the same
`Time-invariant Q` / `Model source = Input port` parameterization, and the block mask
implementation is shared, so the R2026b reproduction applies; no R2026a binary was
available for a direct rerun.

## Related links

- [R2026a Kalman Filter block documentation](https://uk.mathworks.com/help/releases/R2026a/ident/ref/kalmanfilter.html)
- [R2026b Kalman Filter block documentation](https://uk.mathworks.com/help/releases/R2026b/ident/ref/kalmanfilter.html)
