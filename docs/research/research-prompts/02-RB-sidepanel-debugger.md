# 调研 Prompt T02: Side Panel + chrome.debugger 组合可用性

> **Phase 0 | 无依赖 | 可立即执行**
> 调研项：RB
> 关联功能：F24（扩展 UI 形态选型）
> **⚠️ 最关键阻塞项 — 决定整个 UI 架构和 8 个后续调研项的方向**

---

## 背景

DevLens 是一个 Chrome 扩展，需要为开发者提供 AI 辅助的代码理解和调试界面。UI 形态选型是项目最基础的架构决策：

- **Side Panel**：提供更大的 UI 空间，用户无需打开 DevTools 即可使用，体验更好。但它不在 DevTools 上下文中，需要验证 CDP API 的可用性。
- **DevTools Panel**：原生集成 DevTools，完整 CDP 访问，但空间有限，用户必须打开 DevTools。

如果 Side Panel 环境下 `chrome.debugger` API 完整可用，则选择 Side Panel 作为主 UI；否则退回 DevTools Panel。这个结论直接决定了后续 8 个功能调研项的技术方案。

---

## 调研指令

请对 Side Panel + chrome.debugger 的组合可用性进行全面调研。

### 1. API 可用性验证

| 任务 | 验证内容 | 预期结果 |
|------|---------|---------|
| 1.1 | Side Panel 中能否调用 `chrome.debugger.attach()` | 需验证 |
| 1.2 | Side Panel 中能否调用 `chrome.debugger.sendCommand()` 发送 CDP 命令 | 需验证 |
| 1.3 | Side Panel 中能否接收 CDP 事件（通过 `chrome.debugger.onEvent`） | 需验证 |

### 2. 会话生命周期验证

| 任务 | 验证内容 | 预期结果 |
|------|---------|---------|
| 2.1 | Side Panel 关闭后 debugger 会话是否保持 | 需验证 |
| 2.2 | 多个 tab 切换时 debugger 会话的绑定关系 | 需验证 |
| 2.3 | Side Panel 与 DevTools Panel 同时打开时是否冲突 | 需验证 |

### 3. 消息通信链路验证

| 任务 | 验证内容 | 预期结果 |
|------|---------|---------|
| 3.1 | Side Panel → Content Script 的消息通信 | 需验证 |
| 3.2 | Side Panel → Service Worker → Content Script 链路延迟 | 需验证 |
| 3.3 | 大量 CDP 事件通过消息链路转发的性能影响 | 需验证 |

### 4. 备选方案对比

对比以下 UI 形态方案：

| 方案 | 优势 | 劣势 |
|------|------|------|
| DevTools Panel | 完整 CDP 访问、原生 DevTools 集成 | 空间有限、用户需打开 DevTools |
| Side Panel | 大空间、独立于 DevTools | CDP 可用性待验证 |
| Popup | 快速访问 | 空间极小、点击外部即关闭 |
| 独立窗口（`chrome.windows.create`） | 完全自由布局 | 需额外窗口管理 |

---

## 输出要求

### 1. API 可用性结论表

每个验证点的结论：✅ 完全可用 / ⚠️ 需中转 / ❌ 不可用，附具体表现说明。

### 2. 推荐架构方案

从以下三档中选择一个：
- **最优**：Side Panel 完整支持 `chrome.debugger` API → 选 Side Panel 作为主 UI
- **可接受**：Side Panel 需通过 Service Worker 中转 CDP → Side Panel + SW 架构
- **不可接受**：Side Panel 完全无法使用 debugger → 退回 DevTools Panel 方案

### 3. 消息通信架构图

根据结论，画出推荐方案的消息通信链路图（文字描述即可）。

### 4. 对后续调研项的影响说明

明确说明结论对以下后续调研的影响：
- F3（动态 JS 追踪）
- F5（Source Map 解析）
- F20（请求拦截）
- F25（元素选择器）
- F29（AI 模型接入）
