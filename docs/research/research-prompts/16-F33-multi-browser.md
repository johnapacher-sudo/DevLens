# 调研 Prompt T16: 多浏览器支持

> **Phase 3 | 前置依赖：全部核心调研完成**
> 调研项：F33
> 关联功能：多浏览器支持 — Chrome 以外的 Edge/Firefox/Safari

---

## 前置依赖

执行本调研前，需先完成 **所有核心调研（T01-T15）**，因为多浏览器支持需要了解每个功能在各浏览器的 API 差异。

**请确认以下调研已完成，并粘贴关键结论摘要：**

### 核心架构结论

```
T02 (RB) UI 架构选型结论：（粘贴）
```

```
T08 (F29) AI 模型接入方式：（粘贴）
```

### 关键功能结论

```
T01 (RA) setScriptSource 结论：（粘贴）
T03 (RC) AST 分析结论：（粘贴）
T07 (F20) 请求拦截结论：（粘贴）
```

---

## 背景

DevLens 基于 Chrome Extension API 和 CDP 开发。多浏览器支持意味着需要适配 Firefox、Edge、Safari 的扩展 API 差异。Edge 基于 Chromium 内核，预期兼容性最好；Firefox 和 Safari 有较大差异。

---

## 调研指令

### 1. 各浏览器 API 兼容性

| 任务 | 验证内容 | 预期结果 |
|------|---------|---------|
| 1.1 | Edge 对 `chrome.debugger` API 的支持程度 | 预期完全兼容（Chromium 内核） |
| 1.2 | Firefox `browser.devtools` API 与 Chrome 的差异 | 需调研 |
| 1.3 | Firefox 对 CDP 的支持程度 | 需调研 — 仅部分支持 |
| 1.4 | Safari Web Extension 的能力边界 | 需调研 — 可能不支持 debugger |

### 2. 核心功能跨浏览器可行性

基于前置调研结论，评估每个核心功能在各浏览器的可行性：

| 功能 | Chrome | Edge | Firefox | Safari |
|------|--------|------|---------|--------|
| chrome.debugger + CDP | ✅ | ? | ? | ? |
| Side Panel / DevTools Panel | ✅ | ? | ? | ? |
| AST 解析 | ✅ | ? | ? | ? |
| Source Map 解析 | ✅ | ? | ? | ? |
| 请求拦截 | ✅ | ? | ? | ? |
| AI API 调用 | ✅ | ? | ? | ? |

### 3. 适配工作量评估

| 任务 | 验证内容 | 预期结果 |
|------|---------|---------|
| 3.1 | 跨浏览器 API 适配层的工作量评估 | 需评估 |
| 3.2 | 各浏览器的扩展 API 差异矩阵 | 需整理 |
| 3.3 | WXT / WebExtension API 统一框架的可行性 | 需调研 |

---

## 输出要求

### 1. 多浏览器 API 差异矩阵

### 2. 各浏览器适配工作量估算

### 3. 结论判定

- **最优**：Edge 零成本适配，Firefox 通过适配层可用 → Chrome + Edge + Firefox
- **可接受**：Edge 零成本，Firefox 需较多适配工作 → 先 Chrome/Edge，Firefox 后续
- **最低可接受**：仅 Chromium 内核浏览器可用 → Chrome + Edge
- **不可接受**：Firefox/Safari 完全无法实现核心功能 → 明确标注仅支持 Chromium

### 4. 多浏览器支持路线图

按优先级排列的浏览器支持计划，包括每个浏览器的预计适配时间和关键阻塞点。
