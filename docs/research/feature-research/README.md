# DevLens 调研任务拆分

> 从 `feature-research-matrix.md` 拆分的 16 项调研任务
> 日期：2026-04-21

---

## 执行策略

### 第一阶段：P0 阻塞性调研（并行）

决定项目能否成立，**必须先完成**：

| 文件 | 调研项 | 阻塞功能 |
|------|--------|---------|
| [RA-setScriptSource.md](./RA-setScriptSource.md) | `Debugger.setScriptSource` 可靠性 | F16, F23 |
| [RB-sidepanel-debugger.md](./RB-sidepanel-debugger.md) | Side Panel + `chrome.debugger` 可用性 | F24 |
| [RC-ast-analysis.md](./RC-ast-analysis.md) | AST 分析在扩展中的可行性 | F12, F15 |

### 第二阶段：P1 核心功能调研

P0 通过后可并行推进：

| 文件 | 调研项 | 关联功能 |
|------|--------|---------|
| [F3-dynamic-js-tracking.md](./F3-dynamic-js-tracking.md) | 动态 JS 追踪 | F3 |
| [F5-sourcemap-parsing.md](./F5-sourcemap-parsing.md) | Source Map 反向解析 | F5 |
| [F11-ai-code-explanation.md](./F11-ai-code-explanation.md) | AI 代码解释的 token 控制 | F11 |
| [F20-request-interception.md](./F20-request-interception.md) | 请求拦截与 API Mock | F20, F21 |
| [F25-element-selector.md](./F25-element-selector.md) | 页面元素选择器 | F25 |
| [F29-ai-model-integration.md](./F29-ai-model-integration.md) | AI 模型接入方式 | F29 |
| [F31-data-security.md](./F31-data-security.md) | 数据安全与隐私 | F31 |

### 第三阶段：P2/P3 辅助调研

| 文件 | 调研项 | 关联功能 |
|------|--------|---------|
| [F7-response-body.md](./F7-response-body.md) | 请求/响应体内容获取 | F7 |
| [F10-runtime-variable-snapshot.md](./F10-runtime-variable-snapshot.md) | 运行时变量状态快照 | F10 |
| [F13-call-chain-tracing.md](./F13-call-chain-tracing.md) | 函数调用链追踪 | F13 |
| [F30-prompt-engineering.md](./F30-prompt-engineering.md) | AI Prompt 工程策略 | F30 |
| [F32-extension-distribution.md](./F32-extension-distribution.md) | 扩展分发方式 | F32 |
| [F33-multi-browser.md](./F33-multi-browser.md) | 多浏览器支持 | F33 |

---

## 统计

- 总调研任务：16 项
- P0 阻塞性：3 项（RA, RB, RC）
- P1 核心功能：7 项
- P2 辅助功能：5 项
- P3 远期规划：1 项
