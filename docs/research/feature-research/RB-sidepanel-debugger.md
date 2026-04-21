# 调研 RB：Side Panel + `chrome.debugger` 组合可用性

> 优先级：**P0 阻塞性**
> 关联功能：F24（扩展 UI 形态选型）
> 状态：待调研

---

## 原始功能点

- **F24**：扩展 UI 形态选型 — DevTools Panel / Side Panel / Popup / 独立窗口

## 调研方向

Side Panel 提供更大的 UI 空间和更好的用户体验，但它不在 DevTools 上下文中。需要验证 Side Panel 环境下 `chrome.debugger` API 的完整可用性，这决定了 DevLens 的 UI 架构走向。

## 调研具体任务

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

| 方案 | 优势 | 劣势 | 适用性 |
|------|------|------|--------|
| DevTools Panel | 完整 CDP 访问、原生 DevTools 集成 | 空间有限、用户需打开 DevTools | 基准方案 |
| Side Panel | 大空间、独立于 DevTools | CDP 可用性待验证 | 待验证 |
| Popup | 快速访问 | 空间极小、点击外部即关闭 | 不适合 |
| 独立窗口（`chrome.windows.create`） | 完全自由布局 | 需额外窗口管理 | 备选 |

## 调研结果验证预期

- **最优结果**：Side Panel 完整支持 `chrome.debugger` API → 选 Side Panel 作为主 UI
- **可接受结果**：Side Panel 需通过 Service Worker 中转 CDP → Side Panel + SW 架构
- **不可接受**：Side Panel 完全无法使用 debugger → 退回 DevTools Panel 方案

## 输出物

- 各形态的测试原型代码
- API 可用性对比表
- UI 架构选型建议文档
