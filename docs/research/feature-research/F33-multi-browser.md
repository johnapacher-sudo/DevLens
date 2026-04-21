# 调研任务：多浏览器支持

> 优先级：P3
> 关联功能：F33
> 状态：待调研

---

## 原始功能点

- **F33**：多浏览器支持 — Chrome 以外的 Edge/Firefox/Safari

## 调研方向

调研 Firefox 的 `browser.devtools` 和 CDP 兼容性，以及 Safari Web Extension 的能力边界，评估多浏览器支持的可行性和工作量。

## 调研具体任务

| 任务 | 验证内容 | 预期结果 |
|------|---------|---------|
| 1 | Edge 对 `chrome.debugger` API 的支持程度 | 预期完全兼容（Chromium 内核） |
| 2 | Firefox `browser.devtools` API 与 Chrome 的差异 | 需调研 |
| 3 | Firefox 对 CDP 的支持程度 | 需调研 — 仅部分支持 |
| 4 | Safari Web Extension 的能力边界 | 需调研 — 可能不支持 debugger |
| 5 | 跨浏览器 API 适配层的工作量评估 | 需评估 |
| 6 | 各浏览器的扩展 API 差异矩阵 | 需整理 |
| 7 | WXT/WebExtension API 统一框架的可行性 | 需调研 |

## 调研结果验证预期

- **最优结果**：Edge 零成本适配，Firefox 通过适配层可用 → Chrome + Edge + Firefox
- **可接受结果**：Edge 零成本，Firefox 需较多适配工作 → 先 Chrome/Edge，Firefox 后续
- **最低可接受**：仅 Chromium 内核浏览器可用 → Chrome + Edge
- **不可接受**：Firefox/Safari 完全无法实现核心功能 → 明确标注仅支持 Chromium

## 输出物

- 多浏览器 API 差异矩阵
- 各浏览器适配工作量估算
- F33 多浏览器支持路线图
