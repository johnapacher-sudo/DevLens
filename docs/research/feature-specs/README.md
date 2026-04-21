# DevLens 调研任务依赖分析与执行顺序

> 日期：2026-04-21
> 基于 `feature-research-matrix-research/` 中的 16 项调研需求

---

## 一、依赖关系分析

### 1.1 核心依赖链

```
Phase 0 (P0 阻塞项 — 决定项目能否成立)
├── RA  Debugger.setScriptSource 可靠性      [独立]
├── RB  Side Panel + chrome.debugger 可用性   [独立]
└── RC  AST 分析在扩展中的可行性              [独立]

Phase 1 (P1 核心功能 — 依赖 P0 结论)
├── F3   动态 JS 追踪                        [依赖 RB: UI 架构决定]
├── F5   Source Map 反向解析                  [依赖 RB: 架构环境]
├── F25  页面元素选择器                       [依赖 RB: Side Panel vs DevTools Panel]
├── F29  AI 模型接入方式                      [依赖 RB: SW 运行环境]
├── F31  数据安全与隐私                       [依赖 F29: 模型选择影响安全策略]
├── F20  请求拦截与改写                       [依赖 RB: 架构环境]
└── F11  AI 代码解释                          [依赖 RC: AST 预处理, F5: 源码映射, F29: 模型选择]

Phase 2 (P2 辅助功能 — 依赖 P1)
├── F7   请求/响应体获取                      [依赖 F20: 共用 Network CDP]
├── F10  运行时变量快照                       [依赖 RB: 架构, RC: AST 关联]
├── F13  函数调用链追踪                       [依赖 RB: 架构, F3: 脚本追踪基础]
├── F30  AI Prompt 工程                       [依赖 F11: 代码解释场景, F29: 模型特性]
└── F32  扩展分发方式                         [依赖 F31: 安全合规影响分发]

Phase 3 (P3 远期)
└── F33  多浏览器支持                         [依赖全部核心决策]
```

### 1.2 详细依赖矩阵

| 调研项 | 前置依赖 | 被依赖项 | 说明 |
|--------|---------|---------|------|
| **RA** | 无 | F16/F23 范围决定 | 独立调研，结论决定代码修改功能的实现路径 |
| **RB** | 无 | F3, F5, F20, F25, F29, F7, F10, F13 | **最关键阻塞项** — 决定整个 UI 架构和 CDP 调用方式 |
| **RC** | 无 | F11, F10, F13 | AST 可行性影响代码理解、变量快照、调用链功能 |
| **F3**  | RB | F13 | 动态脚本追踪是调用链追踪的基础 |
| **F5**  | RB | F11 | Source Map 映射让 AI 能理解原始代码 |
| **F11** | RC, F5, F29 | F30 | AI 代码解释需要 AST + 源码映射 + 模型选择三方面结论 |
| **F20** | RB | F7 | 请求拦截是响应体获取的前置能力 |
| **F25** | RB | 无 | 元素选择器方案由 UI 形态决定 |
| **F29** | RB | F11, F30, F31 | 模型接入方式影响多个 AI 相关功能 |
| **F31** | F29 | F32, F11 | 安全策略依赖模型选择（云端 vs 本地） |
| **F7**  | F20 | 无 | 响应体获取复用拦截链路 |
| **F10** | RB, RC | 无 | 变量快照依赖架构和 AST 分析 |
| **F13** | RB, F3 | 无 | 调用链追踪依赖动态脚本追踪基础 |
| **F30** | F11, F29 | 无 | Prompt 策略依赖代码解释经验和模型特性 |
| **F32** | F31 | 无 | 分发策略受安全合规要求影响 |
| **F33** | 全部 | 无 | 远期规划，待核心功能定型后评估 |

### 1.3 关键约束

1. **RB 是最大阻塞点** — 8 个调研项依赖其结论（UI 架构方向）
2. **AI 功能链** — F29 → F31 → F11 → F30 形成串行依赖链，总耗时较长
3. **RC 决定代码理解深度** — AST 可行性影响 3 个功能的设计方案
4. **RA 独立但有重大影响** — setScriptSource 可靠性决定代码修改功能走哪条路线

---

## 二、执行顺序任务表

### Phase 0: P0 阻塞性调研（并行启动，无依赖）

| 序号 | 调研项 | 文件 | 优先级 | Plan 输出 |
|------|--------|------|--------|-----------|
| T01 | Debugger.setScriptSource 可靠性 | RA-setScriptSource.md | P0 | `01-RA-setScriptSource-plan.md` |
| T02 | Side Panel + chrome.debugger 可用性 | RB-sidepanel-debugger.md | P0 | `02-RB-sidepanel-debugger-plan.md` |
| T03 | AST 分析在扩展中的可行性 | RC-ast-analysis.md | P0 | `03-RC-ast-analysis-plan.md` |

> **执行策略**：3 个任务完全独立，可并行执行。

---

### Phase 1: P1 核心功能调研

| 序号 | 调研项 | 文件 | 前置依赖 | Plan 输出 |
|------|--------|------|---------|-----------|
| T04 | 动态 JS 追踪 | F3-dynamic-js-tracking.md | T02 (RB) | `04-F3-dynamic-js-tracking-plan.md` |
| T05 | Source Map 反向解析 | F5-sourcemap-parsing.md | T02 (RB) | `05-F5-sourcemap-parsing-plan.md` |
| T06 | 页面元素选择器 | F25-element-selector.md | T02 (RB) | `06-F25-element-selector-plan.md` |
| T07 | 请求拦截与改写 | F20-request-interception.md | T02 (RB) | `07-F20-request-interception-plan.md` |
| T08 | AI 模型接入方式 | F29-ai-model-integration.md | T02 (RB) | `08-F29-ai-model-integration-plan.md` |

> **执行策略**：T04-T08 均只依赖 T02(RB)，可并行执行。
> T01(RA) 的结论虽不阻塞此阶段，但建议在 T04 前完成以获取更完整的 CDP 经验。

| 序号 | 调研项 | 文件 | 前置依赖 | Plan 输出 |
|------|--------|------|---------|-----------|
| T09 | 数据安全与隐私 | F31-data-security.md | T08 (F29) | `09-F31-data-security-plan.md` |
| T10 | AI 代码解释 | F11-ai-code-explanation.md | T03(RC) + T05(F5) + T08(F29) | `10-F11-ai-code-explanation-plan.md` |

> **执行策略**：
> - T09 在 T08 完成后即可开始
> - T10 需要 T03 + T05 + T08 全部完成才能开始（三路汇聚点）

---

### Phase 2: P2 辅助功能调研

| 序号 | 调研项 | 文件 | 前置依赖 | Plan 输出 |
|------|--------|------|---------|-----------|
| T11 | 请求/响应体获取 | F7-response-body.md | T07 (F20) | `11-F7-response-body-plan.md` |
| T12 | 运行时变量快照 | F10-runtime-variable-snapshot.md | T02(RB) + T03(RC) | `12-F10-runtime-variable-snapshot-plan.md` |
| T13 | 函数调用链追踪 | F13-call-chain-tracing.md | T02(RB) + T04(F3) | `13-F13-call-chain-tracing-plan.md` |
| T14 | AI Prompt 工程 | F30-prompt-engineering.md | T10(F11) + T08(F29) | `14-F30-prompt-engineering-plan.md` |
| T15 | 扩展分发方式 | F32-extension-distribution.md | T09 (F31) | `15-F32-extension-distribution-plan.md` |

> **执行策略**：T11-T15 可并行执行（各自依赖已在前序阶段完成）。

---

### Phase 3: P3 远期规划

| 序号 | 调研项 | 文件 | 前置依赖 | Plan 输出 |
|------|--------|------|---------|-----------|
| T16 | 多浏览器支持 | F33-multi-browser.md | 全部核心决策 | `16-F33-multi-browser-plan.md` |

---

## 三、并行度分析

```
时间轴 ──────────────────────────────────────────────────────────►

Phase 0:  [T01] [T02] [T03]                        ← 3 并行
               │
Phase 1a:      ├──── [T04] [T05] [T06] [T07] [T08] ← 5 并行
               │              │       │
Phase 1b:      │              │       └── [T09]     ← 1 (等 T08)
               │              └───────────┘
               │                    ↓
               │               [T10]                ← 1 (等 T03+T05+T08)
               │
Phase 2:       ├──── [T11] [T12] [T13] [T14] [T15] ← 5 并行
               │
Phase 3:       └──── [T16]                          ← 1 (独立)
```

- **最大并行度**：5 个任务同时执行（Phase 1a）
- **关键路径**：T02 → T08 → T09 → T15（RB → AI 模型 → 安全 → 分发）
- **最长链路**：T02 → T08 → T10 → T14（RB → AI 模型 → 代码解释 → Prompt 工程）

---

## 四、统计

| 阶段 | 任务数 | 并行度 | 预计波次 |
|------|--------|--------|---------|
| Phase 0 | 3 | 3 | 1 波 |
| Phase 1a | 5 | 5 | 1 波 |
| Phase 1b | 2 | 1-2 | 1 波 |
| Phase 2 | 5 | 5 | 1 波 |
| Phase 3 | 1 | 1 | 1 波 |
| **合计** | **16** | | **5 波** |
