---
name: kalman-filter-port-params
description: Read, explain, or change Kalman Filter (Q, R, N, G, H, A, B, C, D, X0, P0) or PID Controller (P, I, D, N) parameters correctly when they are supplied by an input port instead of the block dialog. Detects the port-supplied parameters for which model_query_params and model_read report a stale dialog value, and reads the value the block actually uses.
whenToUse: Use when a question or edit involves Kalman Filter or PID Controller parameters, when model_query_params disagrees with the model wiring, or when a masked block has promoted input ports.
---

# Kalman Filter and PID port-supplied parameters

## What goes wrong

A masked block can take a parameter from an input port instead of its dialog:

- Kalman Filter: `TimeInvariantQ/R/N/G/H` off, `ModelSource = Input port`,
  `InitialEstimateSource = Input port`;
- PID Controller: `ControllerParametersSource = external`.

Simulink keeps the old dialog value (the Kalman Filter still reads it to infer the
port width), but the block uses the port signal. `model_query_params` - and
`model_read` where it renders parameter values - return the stored dialog value
with no indication that it is inert. `Enabled`/`Visible` do not reveal this, and
compiling does not change it.

## Mandatory check

Before answering anything about those parameter values, run the check script and
treat its output as authoritative over `model_query_params`.

Call it with the MATLAB MCP `evaluate_matlab_code` tool, setting `project_path` to
this skill's `scripts` folder (reported when the skill loads). Never use `addpath`.

```matlab
check_port_sourced_params('<absolute path to the model>')
```

Pass the absolute model path so the result does not depend on MATLAB's current
folder. Add an output argument when you need the table instead of printed text:
`t = check_port_sourced_params('<absolute path to the model>')`.

## Reading the result

| Result | Meaning |
|---|---|
| No row for a parameter | The dialog value is the one in use; `model_query_params` is correct for it. |
| Row with `UpstreamValue` | That is the value in use. `DialogValue` is inert. |
| Row without `UpstreamValue` | The port carries a computed or time-varying signal; report the upstream block and say the value varies. Do not invent a number. |

Each row also reports the switch that caused it (`TimeInvariantQ=off`,
`ModelSource=Input port`, `ControllerParametersSource=external`) and the port
number.

## When changing a parameter

For a flagged parameter the dialog value does nothing:

- to change the value in use, edit the upstream source block (for example the
  Constant feeding the port);
- to move the parameter back to the dialog, turn its switch back
  (`TimeInvariantQ = on`, `ModelSource` away from `Input port`,
  `ControllerParametersSource = internal`);
- do not "fix" the mismatch by overwriting the dialog value.

## Limits

- A dynamic port signal has no single effective value; sample it by simulation if
  the user needs numbers.
- Detection matches the promoted port by parameter name, the convention Simulink
  uses when promoting a parameter; a hand-renamed port is not recognized.
- The function closes models it had to load.
