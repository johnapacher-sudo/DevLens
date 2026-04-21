# DevLens 调研指令 Prompt 索引

> 按 Phase 和依赖顺序排列，需按编号顺序逐个执行。
> 同一 Phase 内的任务可以并行执行，也可以按顺序执行。
> 每个执行完毕后，将结论文件放入 `docs/research/research-results/` 目录。

---

## 执行顺序

| 编号 | 调研项 | 文件 | 前置依赖 |
|------|--------|------|---------|
| **Phase 0 — 可并行，无依赖** ||||
| T01 | Debugger.setScriptSource 可靠性 | `01-RA-setScriptSource.md` | 无 |
| T02 | Side Panel + chrome.debugger 可用性 | `02-RB-sidepanel-debugger.md` | 无 |
| T03 | AST 分析在扩展中的可行性 | `03-RC-ast-analysis.md` | 无 |
| **Phase 1a — 均依赖 T02** ||||
| T04 | 动态 JS 追踪 | `04-F3-dynamic-js-tracking.md` | T02 |
| T05 | Source Map 反向解析 | `05-F5-sourcemap-parsing.md` | T02 |
| T06 | 页面元素选择器 | `06-F25-element-selector.md` | T02 |
| T07 | 请求拦截与改写 | `07-F20-request-interception.md` | T02 |
| T08 | AI 模型接入方式 | `08-F29-ai-model-integration.md` | T02 |
| **Phase 1b — 依赖多路汇聚** ||||
| T09 | 数据安全与隐私 | `09-F31-data-security.md` | T08 |
| T10 | AI 代码解释 | `10-F11-ai-code-explanation.md` | T03 + T05 + T08 |
| **Phase 2 — 辅助功能** ||||
| T11 | 请求/响应体获取 | `11-F7-response-body.md` | T07 |
| T12 | 运行时变量快照 | `12-F10-runtime-variable-snapshot.md` | T02 + T03 |
| T13 | 函数调用链追踪 | `13-F13-call-chain-tracing.md` | T02 + T04 |
| T14 | AI Prompt 工程 | `14-F30-prompt-engineering.md` | T10 + T08 |
| T15 | 扩展分发方式 | `15-F32-extension-distribution.md` | T09 |
| **Phase 3 — 远期** ||||
| T16 | 多浏览器支持 | `16-F33-multi-browser.md` | 全部核心 |

---

## 使用方法

1. 按编号顺序打开对应 `.md` 文件
2. 将文件内容作为 prompt 输入给 AI
3. 根据前置依赖部分，提供已完成的调研结论
4. 将 AI 的调研结果保存到 `docs/research/research-results/` 对应文件
