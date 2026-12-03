# SATK MCP 对 Kalman Filter 输入端口参数返回对话框旧值 —— 复现与根因分析

- 日期：2026-12-03
- 环境：MATLAB R2026b（26.2.0.3386108，maca64）、SATK 2026.09.d、tools 1.0.28
- 结论：**问题真实存在**。根因在 SATK 的参数读取/序列化路径，不在 Kalman Filter 块或 Simulink 参数系统。

---

## 一、结论摘要

1. 当 Kalman Filter 的 **Time-invariant Q** 未勾选（R2026a/b 的既有参数化方式）时，Q 由输入端口提供，但块对话框中仍保留旧的 Q 值（该值只用于推导端口维度 `nw = height(Q)`）。
2. 仿真实验证明有效 Q 是**端口信号值**：只改对话框 Q 时输出逐位不变（max |Δ| = 0）；只改端口 Q 时输出明显变化（max |Δ| 达 1.59562）。
3. SATK MCP 的 `model_query_params` 对该块返回 `Q: "0.05"`（对话框存储值），而同一模型中 Q 端口的源是 `Constant = 2500`；`compile=true` 结果不变。
4. 同一问题也出现在：
   - Kalman Filter **Model source = Input port** 时的 A/B/C/D（返回 0.5/2/0.7/0.1，端口实际为 0.95/1/1/0）；
   - PID Controller **Controller parameters = external** 时的 P/I/D/N（`model_read` 直接输出 `P=1, I=1`，端口实际为 7/3）。
5. 因此这是 **SATK 掩码参数"存储值 vs 有效来源"语义缺失**的通用缺陷；R2026a 引入的 Kalman Filter 输入端口参数化只是让它变得显眼。

---

## 二、复现模型

三个模型位于 `models/`，由 `scripts/build_repro_models.m` 生成：

| 模型 | 用途 | 关键配置 |
|---|---|---|
| `kf_q_port_repro.slx` | 主复现 | KF：Q 端口；对话框 Q=0.05，端口 Q=2500 |
| `kf_model_port_repro.slx` | 参数来源扩展 | KF：Model source=Input port；对话框 A/B/C/D=0.5/2/0.7/0.1，端口 A/B/C/D=0.95/1/1/0 |
| `pid_external_param_repro.slx` | 通用性对照 | PID：external 参数源；对话框 P/I=1/1，端口 P/I=7/3 |

主模型 `kf_q_port_repro.slx` 的结构：

- `KF`（`ctrlSharedLib/Kalman Filter`）
  - Time domain = Discrete-Time，Ts = 0.1
  - Model source = Individual A, B, C, D matrices；A/B/C/D = 0.95 / 1 / 1 / 0
  - P0 = 10，R = 1
  - 对话框 Q = 0.05，**Time-invariant Q = off**（Q 变为输入端口）
  - Output estimated y / P 打开 → 输出 xhat、yhat、Z
- 输入：`u = Constant 0.3`，`y = Sine Wave 1 rad/s`，`Q_port = Constant 2500`
- 求解器：FixedStepDiscrete，0.1 s，StopTime = 5 s

一键重建：`cd <repo>; addpath('scripts'); build_repro_models`

---

## 三、验证过程与结果

### 3.1 仿真：有效 Q 来自端口，对话框值无效

`scripts/verify_effective_q.m` 在同一个模型上做三组仿真：

| 运行 | 对话框 Q | 端口 Q |
|---|---|---|
| R1 | 0.05 | 2500 |
| R2 | 2500 | 2500 |
| R3 | 0.05 | 0.05 |

结果（`evidence/sim_comparison.txt`）：

| 信号 | max \|R1−R2\|（只改对话框） | max \|R1−R3\|（只改端口） |
|---|---|---|
| xhat | 0 | 1.59562 |
| yhat | 0 | 1.59562 |
| Z | 0 | 0.83216 |

Z 输出终值：R1（端口 Q=2500）= 0.9996；R3（端口 Q=0.05）= 0.16744。

结论：**有效过程噪声协方差 = 输入端口值；对话框 Q 对仿真完全无效**。这与 Simulink 文档一致：Q 端口的使能条件就是取消勾选 Time-invariant Q。

### 3.2 SATK MCP：返回对话框存储值

`evidence/mcp_evidence.txt` 保存了逐字输出，摘录：

`model_read`（主模型）：
```text
expression: "[y1, y2, y3] = KalmanFilter(u1, u2, u3) where u1=blk_2.y1, u2=blk_3.y1, u3=blk_4.y1"
...
- id: blk_4
  Name: Q_port
  BlockType: Constant
  derived_info:
    expression: y1 = Value where Value=2500
```

`model_query_params`（`compile=false`，target=blk_1）：
```text
blk_1:
  InitialEstimateSource: "Dialog"
  ModelSource: "Individual A, B, C, D matrices"
  Q: "0.05"
  R: "1"
  TimeInvariantQ: "off"
```

`compile=true` 时仍是 `Q: "0.05"`。

扩展模型 `kf_model_port_repro.slx`：
```text
ModelSource: "Input port"
A: "0.5"
B: "2"
C: "0.7"
D: "0.1"
```

PID 对照模型：
```text
expression: "y1 = P * u1 + I * ∫u1 dt + D * du1/dt where ... D=0, I=1, P=1"
```
而端口 u2（P_port）= 7、u3（I_port）= 3。

### 3.3 Simulink 侧数据源证据

`scripts/collect_evidence.m` → `evidence/simulink_evidence.txt`：

```text
get_param(KF, ...):
  TimeInvariantQ = "off"
  Q              = "0.05"
Mask state of Q:
  fresh load : Q Enabled="on"  Visible="on"  Value="0.05"
  compiled   : Q Enabled="off" Visible="on"  Value="0.05"
Promoted input ports:
  kf_q_port_repro/KF/u   port 1
  kf_q_port_repro/KF/y   port 2
  kf_q_port_repro/KF/Q   port 3
Q port (3) upstream source: kf_q_port_repro/Q_port
  source Value = "2500"
```

这一段揭示了两个关键事实：

1. `get_param` 返回的就是对话框旧值 0.05；有效值根本不是一个标量参数，而是 Q 端口上的信号。
2. 掩码参数的 `Enabled` 状态**不可靠**：
   - 刚 `load_system` 时 Q 仍显示 `Enabled="on"`，编译（mask 初始化）后才变为 `"off"`；
   - `Model source = Input port` 时 A/B/C/D 即使编译后也保持 `Enabled="on"`（对话框通过 ModelSource 控件隐藏，而不是禁用参数）；
   - PID external 时 P/I/D/N 也只有在编译后才变为 `"off"`。
   因此修复不能只依赖 `Enabled` 状态，必须检查块上是否存在**同名提升输入端口**。

---

## 四、根因分析

### 4.1 Kalman Filter 的参数来源机制

R2026a/b 的 Kalman Filter 块（`ctrlSharedLib/Kalman Filter`）通过一组"来源开关"决定参数来自对话框还是端口：

- `TimeInvariantQ/R/N/G/H`：未勾选时对应量改为输入端口；
- `ModelSource = Input port`：A/B/C/D 改为输入端口；
- `InitialEstimateSource = Input port`：X0/P0 改为输入端口。

掩码实现（[KalmanFilterMask.m](/Applications/MATLAB_R2026b.app/toolbox/shared/controllib/tracking/blocks/+controllib/+internal/+blocks/+kalmanfilter/KalmanFilterMask.m:893)）：

- 第 893–894 行：`if ~TimeInvariantQ, portManager.changeToInport('Q', ...)`；
- 第 117 行：`nw = height(Q)`——即使 Q 来自端口，对话框 Q 仍被读取并用于推导噪声维度；
- 第 399 行：`Q.Enabled = TimeInvariantQ`——仅在参数回调中设置，属于运行时对话框状态。

因此当 Q 端口化时：

- 块对话框中仍然保存 Q=0.05；
- `get_param(KF,'Q')` 返回 0.05；
- Q 端口上的信号（2500）才是有效值，但 Simulink 不提供"Q 的有效标量值"这一 API。

### 4.2 SATK 的参数读取路径

对 SATK MCP 调用做 MATLAB profiler（`evidence/profile_calltree.txt`、`profile_functions.txt`、`profile_model_read.txt`）可见：

`model_query_params` 的调用链：
```text
model_query_params
  → graph_get_params
    → GraphCacheManager.getOrCreateCache / ModelGraphCache.getSubgraph
    → SubgraphRecord.getNodeParam
    → QueryParamsSerializer.serialize → formatParamValue
```

`model_read` 的调用链：
```text
model_read
  → graph_read
    → PopulationHelper.populateForOptions / populateExpressions
    → ModelReadSerializer.emitAlgorithm
```

即：SATK 先把模型解析成块-信号图（graph cache），每个块节点上缓存一组参数值；`model_query_params` 从节点缓存读取，`model_read` 把表达式（含参数值）从节点缓存序列化出来。

关键缺陷：**这个节点参数模型只记录"值"，不记录"来源（provenance）"**。依据是输出结果与该参数被禁用前的对话框值逐字一致，且没有任何来源标注；结合 profiler 路径，可判断参数缓存只保存了值，无法区分：

- 该参数是否同时存在同名的提升输入端口；
- 该参数是否由 `TimeInvariantQ`/`ModelSource`/`ControllerParametersSource` 等来源开关切换到端口。

因此 `Q: "0.05"`、`A: "0.5"`、`P: "1"` 被当作有效值输出。`compile=true` 也无法修正，因为编译只影响 `CompiledPort*` 之类的属性，不改变 `get_param` 返回的对话框值。

### 4.3 为什么不是 Simulink / Kalman Filter 块的缺陷

- 文档明确说明这些参数在相应勾选项取消后由输入端口提供（R2026a：<https://uk.mathworks.com/help/releases/R2026a/ident/ref/kalmanfilter.html>；R2026b：<https://uk.mathworks.com/help/releases/R2026b/ident/ref/kalmanfilter.html>）。
- 对话框保留旧值是块内部实现需要（维度推导），`get_param` 返回存储值本身是 Simulink 的正确语义。
- 仿真行为与文档一致：端口值生效，对话框值不生效（见 3.1）。

问题在于 SATK 把"存储值"当作"有效值"输出，属于工具语义/契约缺陷。

### 4.4 版本相关性

本机只有 R2026b。R2026a 与 R2026b 的官方文档都包含同一套参数化（`Model source = Input port`、`Time-invariant Q` 等），且该掩码实现的版权为 2025–2026，说明 R2026a 已具备同样机制。因此 R2026b 上的复现结论适用于报告的 R2026a 场景；唯一未做的是在 R2026a 二进制上重跑。

### 4.5 通用性

同类"参数由端口提供但对话框保留旧值"的块都会命中：

- Kalman Filter：Q/R/N/G/H、A/B/C/D、X0/P0；
- PID Controller：P/I/D/N（`ControllerParametersSource=external`）；
- 其他带"Specify ... from input port"选项的掩码块。

PID 的 `model_read` 输出直接证明了 `model_read` 本身也会输出旧值，因此不只是 `model_query_params` 的问题。

---

## 五、影响

- **严重性**：对 agentic MBD 工作流为高。agent 读取模型时会得到错误的参数值，可能据此做错误的分析、整定或变更决策。
- 例如：认为 KF 的 Q=0.05（实际 2500）、认为 A=0.5（实际 0.95），或认为 PID 的 P=1（实际 7）。
- 不影响仿真结果、代码生成或模型本身；纯属读取/报告层面的错误。

---

## 六、规避方法

1. 看到 Kalman Filter 时，先检查 `TimeInvariantQ/R/N/G/H`、`ModelSource`、`InitialEstimateSource`；对应参数若为端口来源，不要相信 `model_query_params` 返回的值。
2. 用 `model_read` 查看块的端口列表和上游连接（如 `u3=blk_4.y1`），再对上游源块（如 `Q_port`）调用 `model_query_params`。
3. 用 `find_system(blk,'LookUnderMasks','all','BlockType','Inport')` 检查是否存在与参数同名的提升端口；存在时以端口上游值为准。
4. 对 PID 等块，检查 `ControllerParametersSource` 是否为 `external`。

---

## 七、修复建议（SATK 侧）

1. **增加参数来源语义**：在 graph 节点参数中记录 `source`（`dialog` / `input port` / `external`），序列化时输出该来源，而不是无条件输出存储值。例如：
   ```text
   Q: "<from input port>"   (stored dialog value: 0.05)
   ```
   或在输出中增加 `QSource: "input port"`。
2. **检测同名提升输入端口**：对每个掩码参数，检查块内是否存在同名 Inport（`LookUnderMasks='all'`、直接子块、`BlockType='Inport'`）。这对 KF Q/R/N/G/H/A/B/C/D 和 PID P/I/D/N 都有效。
3. **不要仅依赖 `Enabled`/`Visible`**：它们是运行时对话框状态，未编译时不反映来源；KF 的 A/B/C/D 编译后仍为 `Enabled="on"`。
4. **可选：解析上游静态源**：若端口上游是 Constant 等静态源，可同时返回其值（如 2500），但必须明确标注来源。
5. **回归测试**：
   - KF `Time-invariant Q=off`（Q 端口）；
   - KF `Model source=Input port`（A/B/C/D 端口）；
   - PID `ControllerParametersSource=external`（P/I/D/N 端口）；
   - 断言 `model_query_params` 不再把存储值当作有效值。
6. **文档**：在 `model_query_params` / `model_read` 的工具说明中明确"输入端口来源的参数返回来源标注，而非对话框值"。

---

## 八、证据文件索引

| 文件 | 内容 |
|---|---|
| `models/kf_q_port_repro.slx` | 主复现模型（Q 端口） |
| `models/kf_model_port_repro.slx` | A/B/C/D 端口扩展模型 |
| `models/pid_external_param_repro.slx` | PID external 对照模型 |
| `scripts/build_repro_models.m` | 模型构建脚本 |
| `scripts/verify_effective_q.m` | 三组仿真因果验证 |
| `scripts/collect_evidence.m` | Simulink 侧证据采集 |
| `evidence/sim_comparison.txt` / `.mat` | 仿真对比结果 |
| `evidence/mcp_evidence.txt` | SATK MCP 逐字输出 |
| `evidence/simulink_evidence.txt` | get_param/掩码状态/端口/上游源 |
| `evidence/profile_calltree.txt` | model_query_params 调用树 |
| `evidence/profile_functions.txt` | 参数相关函数表 |
| `evidence/profile_model_read.txt` | model_read 调用函数表 |

复现命令：
```matlab
cd('<path-to-this-repo>')
addpath('scripts')
build_repro_models
verify_effective_q
collect_evidence
```

MCP 探测（在 agent 侧执行）：
```text
model_read(model=<abs>/models/kf_q_port_repro.slx, scope=root, depth=0)
model_query_params(model=<abs>/models/kf_q_port_repro.slx,
                   targets=["blk_1"],
                   params=["Q","TimeInvariantQ","R","ModelSource"],
                   compile=false)
```
