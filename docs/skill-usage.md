# 触发 kalman-filter-port-params skill 的实测示例

本文记录一次真实会话：用户用一个自然问题触发项目 skill，agent 通过 MATLAB MCP
调用 skill 自带的检查脚本，最后给出正确结论。可以按本文验证环境，也可以直接
拿这个例子向用户演示怎么提问。

实测环境：2026-12-03，MATLAB R2026b，仓库 `ZXF150811/kalman-filter-port-params`。

## 前提

- 在仓库根目录打开 DeepSeek Harness（项目根同时有 `.git` 和 `.dsh/skills`）；
- MATLAB MCP server 已连接，`mcp__matlab__evaluate_matlab_code` 可用；
- 三个复现模型已存在（如未生成，先执行 `build_repro_models`）。

## 用户输入

```text
In models/kf_q_port_repro.slx, what Q does the Kalman Filter block actually use?
model_query_params reports 0.05, but I suspect that is just the stored dialog
value and not the value in effect.
```

问题同时命中 skill 描述里的 Kalman Filter、Q、`model_query_params`、port/dialog
value 等关键词，因此 agent 会加载技能。

## 会话中实际发生了什么（实测顺序）

| # | 工具 | 关键参数 |
|---|---|---|
| 1 | `skill` | `name: kalman-filter-port-params` |
| 2 | `bash` | 确认 skill 的 `scripts/` 和 `models/kf_q_port_repro.slx` 存在 |
| 3 | `mcp__matlab__evaluate_matlab_code` | `project_path: <repo>/.dsh/skills/kalman-filter-port-params/scripts`；`code: check_port_sourced_params('<abs>/models/kf_q_port_repro.slx')` |
| 4 | `mcp__matlab__model_read` | `scope: root`，`depth: 1`，查看端口连接 |
| 5 | `mcp__matlab__model_query_params` | `targets: ["blk_1","blk_4"]`，`compile: false`（对照旧值） |
| 6 | `bash` | `git status --porcelain`，确认没有改模型 |

注意第 3 步：agent 没有用 `addpath`，而是把 `project_path` 指向 skill 的
`scripts/` 目录——这正是 SKILL.md 规定的调用方式。

## 实际输出

### 1）检查脚本（skill 规定以它为准）

```text
1 port-sourced mask parameter(s) found.
The dialog value is inert; read the value from the upstream source.

kf_q_port_repro/KF
  Q        dialog "0.05" is inert  [TimeInvariantQ=off]
           input port 3 <- kf_q_port_repro/Q_port (Constant, Value="2500")
```

### 2）model_query_params（对照，仍然返回旧值）

```text
status: ok
model: kf_q_port_repro
results:
  blk_1:
    Q: "0.05"
    R: "1"
    TimeInvariantQ: "off"
```

### 3）model_read（拓扑佐证）

```text
- id: blk_1
  Name: KF
  derived_info:
    expression: "[y1, y2, y3] = KalmanFilter(u1, u2, u3) where ... u3=blk_4.y1"
- id: blk_4
  Name: Q_port
  BlockType: Constant
  derived_info:
    expression: y1 = Value where Value=2500
```

## 结论

- Kalman Filter 的 Q 实际用的是输入端口 3 的值 **2500**；对话框里的 `0.05`
  只是存储值（`TimeInvariantQ = off` 后不再生效）；
- 要改 Q，应改上游 `Q_port`，不是改 KF 的对话框 Q；
- 同一模型里 R、N 的 `TimeInvariant*` 仍为 `on`，它们的对话框值依然有效。

## 第二个模型：PID Controller

同一个 skill 覆盖 PID 的 external 参数：

```text
4 port-sourced mask parameter(s) found.
The dialog value is inert; read the value from the upstream source.

pid_external_param_repro/PID
  P        dialog "1" is inert  [ControllerParametersSource=external]
           input port 2 <- pid_external_param_repro/P_port (Constant, Value="7")
  I        dialog "1" is inert  [ControllerParametersSource=external]
           input port 3 <- pid_external_param_repro/I_port (Constant, Value="3")
  D        dialog "0" is inert  [ControllerParametersSource=external]
           input port 4 <- pid_external_param_repro/D_port (Constant, Value="0")
  N        dialog "100" is inert  [ControllerParametersSource=external]
           input port 5 <- pid_external_param_repro/N_port (Constant, Value="100")
```

## 如果 skill 没有被触发

- 确认会话的技能目录里出现 `kalman-filter-port-params`；它来自
  `<repo>/.dsh/skills`，所以必须在仓库根目录打开会话。
- 在其他工作区使用时，把 skill 目录软链到用户级技能根：

  ```bash
  ln -s <repo>/.dsh/skills/kalman-filter-port-params \
        ~/.dsh/skills/kalman-filter-port-params
  ```

- 提问里保留关键实体（Kalman Filter / PID Controller、Q/R/N/G/H/A/B/C/D/P/I/D/N、
  `model_query_params`），触发更稳定。
- 脚本报找不到模型时传绝对路径；若提示同名模型已从别的路径加载，先
  `close_system('<name>', 0)`。
- 如果脚本返回空结果，说明该模型没有被端口接管的同名参数，此时
  `model_query_params` 的值可用。
