<!-- Copyright 2026 The MathWorks, Inc. -->

# BUG-001: [model_query_params] — Query a port-driven Kalman Filter parameter — Returns the stored dialog value instead of the input-port value

**Reporter:** DeepSeek Harness agent (lead)
**Date:** 2026-12-03
**Severity:** High
**Reproducibility:** Always

---

## Summary

When a Kalman Filter block obtains a parameter from an input port (for example Q with
*Time-invariant Q* cleared, or A/B/C/D with *Model source = Input port*),
`model_query_params` returns the value that is stored in the block dialog instead of
the value supplied through the input port. The same behavior occurs for PID Controller
parameters when *Controller parameters* is `external`. Compiling the model does not
change the result.

## Expected Behavior

For a parameter that is supplied by an input port, the tool should not present the
stale dialog value as the effective value. It should either:

- report that the parameter is supplied by an input port (for example
  `Q: "<from input port>"`), optionally with the upstream source value, or
- return the effective value from the input-port source (2500 in the reproduction).

`model_read` should not emit parameter values that are not in effect (the PID
expression currently reports `P=1, I=1` while the P/I ports carry 7 and 3).

## Actual Behavior

`model_query_params` returns the stored dialog values without any indication that
they are port-driven:

- Kalman Filter Q: returns `"0.05"`; the Q input port is a Constant `2500`.
- Kalman Filter A/B/C/D (`Model source = Input port`): returns `"0.5"/"2"/"0.7"/"0.1"`;
  the A/B/C/D ports carry `0.95/1/1/0`.
- PID Controller (`Controller parameters = external`): returns `P:"1", I:"1"`;
  the P/I ports carry `7/3`. `model_read` even renders `P=1, I=1` in the expression.

## Reproduction Steps

**Prerequisites:** MATLAB R2026b with Simulink, Control System Toolbox, and the
Simulink Agentic Toolkit installed (MCP tools connected to the running MATLAB
session). The reproduction workspace is
`<path-to-this-repo>`.

1. Build the reproduction models from a clean MATLAB session:
   ```matlab
   cd('<path-to-this-repo>')
   addpath('scripts')
   build_repro_models
   ```
   This creates `models/kf_q_port_repro.slx`, `models/kf_model_port_repro.slx`, and
   `models/pid_external_param_repro.slx`.

2. Confirm the Kalman Filter configuration:
   ```matlab
   load_system('models/kf_q_port_repro.slx');
   get_param('kf_q_port_repro/KF','TimeInvariantQ')  % "off"  -> Q comes from an input port
   get_param('kf_q_port_repro/KF','Q')               % "0.05" -> stored dialog value
   get_param('kf_q_port_repro/Q_port','Value')       % "2500" -> effective Q on the port
   ```

3. Optionally confirm through simulation that the port value is the effective one:
   ```matlab
   verify_effective_q
   ```
   Result: changing the dialog Q from 0.05 to 2500 changes nothing (max |Δ| = 0);
   changing the port Q from 2500 to 0.05 changes xhat/yhat by 1.59562 and Z by
   0.83216. See `evidence/sim_comparison.txt`.

4. Call the SATK MCP tool:
   ```text
   model_read(model=<abs>/models/kf_q_port_repro.slx, scope=root, depth=0)
   ```
   Observe that `KF` is `blk_1` and that its third input `u3` is driven by `blk_4`
   (`Q_port`, Constant `Value=2500`).

5. Call:
   ```text
   model_query_params(model=<abs>/models/kf_q_port_repro.slx,
                      targets=["blk_1"],
                      params=["Q","TimeInvariantQ","R","ModelSource"],
                      compile=false)
   ```
   Observe the returned value `Q: "0.05"` (see Error Output).

6. Repeat with `compile=true`; the returned Q is still `"0.05"`.

7. Repeat for the other configuration:
   ```text
   model_query_params(model=<abs>/models/kf_model_port_repro.slx,
                      targets=["blk_1"],
                      params=["ModelSource","A","B","C","D"],
                      compile=false)
   ```
   Observe `ModelSource: "Input port"` together with `A:"0.5", B:"2", C:"0.7", D:"0.1"`,
   while `model_read` shows the A/B/C/D ports driven by Constants `0.95/1/1/0`.

8. Repeat for the PID model:
   ```text
   model_read(model=<abs>/models/pid_external_param_repro.slx, scope=root, depth=0)
   ```
   Observe the expression containing `D=0, I=1, P=1`, while the P/I ports are
   `Constant 7` and `Constant 3`.

### Minimal Reproduction

The smallest reproduction is the Kalman Filter Q case:

```matlab
% 1) Build/open models/kf_q_port_repro.slx (see scripts/build_repro_models.m).
%    KF: Q dialog = 0.05, Time-invariant Q = off, Q port = Constant 2500.
% 2) Query through the SATK MCP tool:
%    model_query_params(model=kf_q_port_repro.slx, targets=["blk_1"],
%                       params=["Q"], compile=false)
% 3) Observed: Q: "0.05"
%    Effective Q: 2500 (Constant connected to the Q input port)
```

The complete models and scripts are in the reproduction workspace:
`models/`, `scripts/`, and `evidence/`.

## Environment

### Toolkit & Agent

| Detail | Value |
|--------|-------|
| **SATK Version** | 2026.09.d (tools 1.0.28) |
| **Agent / Client** | DeepSeek Harness Web GUI (model: deepseek-flash), `http://127.0.0.1:54283` |
| **Agent Workspace Root** | `<path-to-this-repo>` |
| **MCP Server Mode** | Attach to the existing MATLAB session (`--matlab-session-mode=existing`); no `.vscode/mcp.json` in the workspace |
| **Available MCP Tools** | SATK: `model_overview`, `model_read`, `model_edit`, `model_check`, `model_read_diagnostics`, `model_query_params`, `model_resolve_params`, `model_scan`, `model_test`; plus the MATLAB MCP server tools (`evaluate_matlab_code`, `run_matlab_file`, etc.) and the Polyspace MCP server |

### Skills

Skills · 43 &nbsp; ⊘ 0 &nbsp; ▶ 2 &nbsp; ✗ 0

**SATK (unprefixed in this host)** · 36
- author-modeladvisor-checks, authoring-simulink-inputs, building-architecture-models, building-simulink-models (▶), checking-model-compliance, configuring-block-policy, create-sdi-run, filing-bug-reports (▶), finding-simulink-examples, fix-sldv-incompatibility, generate-requirement-drafts, inject-faults, manage-safety-analysis, managing-simulink-projects, resolve-design-errors, setup-custom-libraries, simscape-write-ssc, simulating-simulink-models, simulink-author-classic-autosar-swc, simulink-configure-code-interfaces, simulink-configure-model-for-code-generation, simulink-control-motors, simulink-curating-library-kg, simulink-customize-a2l, simulink-explain-missing-coverage, simulink-frequency-response, simulink-linearize, simulink-optimizing-embedded-code, simulink-run-parallel-simulations, simulink-sanitize-model, simulink-single-precision-conversion, simulink-streaming-dsp, simulink-use-c-function-block, specifying-mbd-algorithms, specifying-plant-models, testing-simulink-models

**DeepSeek Harness host** · 7
- dsh-doc, office, office-docx, office-pptx, office-xlsx, official-plugins, personalized-pages

*⊘ name-only · ▶ invoked · ✗ unregistered SATK*

The 36 SATK skills present under the toolkit's `skills-catalog/` all appear in the
registered set above; no unregistered SATK skill was found.

### Skill Conflict Analysis

N/A — the two invoked skills (`building-simulink-models`, `filing-bug-reports`)
describe unrelated workflows (model editing mechanics vs. report structure) and do
not conflict in a way relevant to this defect.

### MATLAB (include when Simulink MCP tools are involved)

| Detail | Value |
|--------|-------|
| **MATLAB Version** | 26.2.0.3386108 (R2026b), maca64 |
| **MATLAB Working Directory** | `<path-to-this-repo>` |
| **Simulink Version** | 26.2 (R2026b) |
| **Relevant Toolboxes** | Control System Toolbox 26.2, System Identification Toolbox 26.2 |
| **`setup.m` Status** | Not run this session; MCP tools were already available (SATK toolbox on the MATLAB path) |
| **Connector Port** | 31516 |

### Platform

| Detail | Value |
|--------|-------|
| **OS** | macOS 27.2.1 (Build 26B131) |
| **Architecture** | arm64 (MATLAB: maca64) |

## Error Output

`model_query_params` result (values verbatim; indentation normalized; compile=false; compile=true returns the same Q):

```text
status: ok
model: kf_q_port_repro
results:
  blk_1:
    InitialEstimateSource: "Dialog"
    ModelSource: "Individual A, B, C, D matrices"
    Q: "0.05"
    R: "1"
    TimeInvariantQ: "off"
```

`model_read` excerpt showing the Q port source (values verbatim; indentation normalized):

```text
- id: blk_1
  Name: KF
  BlockType: KalmanFilter
  derived_info:
    expression: "[y1, y2, y3] = KalmanFilter(u1, u2, u3) where u1=blk_2.y1, u2=blk_3.y1, u3=blk_4.y1"
  ReferenceBlock: ctrlSharedLib/Kalman Filter
- id: blk_4
  Name: Q_port
  BlockType: Constant
  derived_info:
    expression: y1 = Value where Value=2500
```

`model_read` excerpt for the PID comparison (values verbatim; indentation normalized):

```text
expression: "y1 = P * u1 + I * ∫u1 dt + D * du1/dt where u1=blk_2.y1, u2=blk_3.y1, u3=blk_4.y1, u4=blk_5.y1, u5=blk_6.y1, D=0, I=1, P=1"
```

(The P port is `Constant 7`, the I port is `Constant 3`.)

## Visual Evidence (if applicable)

N/A.

## Impact

- **Scope:** Any agent workflow that reads masked blocks whose parameters can be
  supplied by input ports. Confirmed for Kalman Filter (Q/R/N/G/H, A/B/C/D, X0/P0)
  and PID Controller (external P/I/D/N); the mechanism is generic.
- **Effect:** The agent receives a wrong parameter value and may use it for analysis,
  tuning, verification, or edit decisions (for example, believing Q=0.05 when the
  effective Q is 2500).
- **Workaround:** Inspect the block's port list and the upstream source block
  (for example via `model_read` or `get_param(blk,'PortConnectivity')`), and treat
  the returned value as unreliable when the block has a same-named input port or a
  port-source flag (`Time-invariant Q`, `Model source = Input port`, `Controller
  parameters = external`).
- **Blocking:** Blocks accurate automated parameter inspection of such models; the
  simulation itself is unaffected.

## Related Files

| File | Relevance |
|------|-----------|
| `models/kf_q_port_repro.slx` | Kalman Filter with Q on an input port (dialog 0.05, port 2500) |
| `models/kf_model_port_repro.slx` | Kalman Filter with A/B/C/D on input ports |
| `models/pid_external_param_repro.slx` | PID Controller with external P/I/D/N |
| `scripts/build_repro_models.m` | Builds the reproduction models |
| `scripts/verify_effective_q.m` | Simulation proof that the dialog Q is inert |
| `scripts/collect_evidence.m` | Captures get_param / mask / port / source evidence |
| `evidence/sim_comparison.txt` | Simulation comparison table |
| `evidence/mcp_evidence.txt` | Verbatim MCP outputs |
| `evidence/simulink_evidence.txt` | Simulink-side evidence |
| `evidence/profile_calltree.txt` | Profiler call tree for model_query_params |
| `evidence/profile_model_read.txt` | Profiler function list for model_read |

## Notes (optional)

- `model_read` does not report Kalman Filter mask parameters at all (the expression
  only lists ports); the Kalman Filter symptom is observed through
  `model_query_params`. For blocks whose expression includes parameters (PID), both
  tools show the stale value.
- The mask `Enabled` state is not a reliable indicator on a freshly loaded model:
  after a plain `load_system`, Q still reports `Enabled="on"` until the mask is
  initialized by compilation, and Kalman Filter A/B/C/D stay `Enabled="on"` even
  after compilation.
- *Speculation (unconfirmed):* the parameter value appears to be cached from the
  block dialog/mask parameter and the tool does not track that the same quantity is
  also a promoted input port. The MATLAB profiler shows the query going through
  `graph_get_params`, `SubgraphRecord.getNodeParam`, and `QueryParamsSerializer`;
  this is a hypothesis for the investigator to confirm, not a finding.
