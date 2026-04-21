# 调研 Prompt T06: 页面元素选择器

> **Phase 1a | 前置依赖：T02 (RB)**
> 调研项：F25
> 关联功能：页面元素选择器 — 类似 DevTools 的 inspect 功能

---

## 前置依赖

执行本调研前，需先完成 **T02 (RB: Side Panel + chrome.debugger 可用性)** 调研，并获取以下结论：

- UI 形态选型结论（Side Panel / DevTools Panel / 混合方案）
- 如果是 Side Panel 或独立窗口：无法使用 DevTools 内置 inspect，需要 Content Script 方案

**请在下方粘贴 T02 的关键结论：**

```
（粘贴 T02 调研结论摘要，特别是 UI 形态选型结论）
```

---

## 背景

DevLens 需要"点击页面元素"的能力来定位对应的 JS 代码。如果 UI 在 Side Panel 或独立窗口中，则无法使用 DevTools 内置的 inspect 模式，需要通过 Content Script 注入 overlay 实现。

---

## 调研指令

### 1. 选择器方案验证

| 任务 | 验证内容 | 预期结果 |
|------|---------|---------|
| 1.1 | DevTools Panel 内置 inspect 模式的使用方式 | 可直接使用，但仅限 DevTools Panel |
| 1.2 | Content Script 注入 overlay 的实现方式 | 需验证 — 注入高亮层 + 鼠标事件拦截 |
| 1.3 | overlay 对页面布局的影响（是否导致重排/滚动条变化） | 需验证 |

### 2. 复杂场景验证

| 任务 | 验证内容 | 预期结果 |
|------|---------|---------|
| 2.1 | iframe 内元素的选择 | 需验证 — 可能需要注入到每个 iframe |
| 2.2 | Shadow DOM 内元素的选择 | 需验证 |
| 2.3 | 选中元素后获取其信息（标签、属性、样式、位置） | 需验证完整性 |

### 3. 兼容性验证

| 任务 | 验证内容 | 预期结果 |
|------|---------|---------|
| 3.1 | 移动端（触摸事件）的适配 | 需验证 |
| 3.2 | 与页面现有事件处理的冲突处理 | 需验证 — 是否影响页面原有交互 |

---

## 输出要求

### 1. 方案可行性结论

根据 T02 的 UI 形态结论，确定选择器方案：
- 如果 DevTools Panel → 直接使用内置 inspect
- 如果 Side Panel / 独立窗口 → Content Script overlay 方案

### 2. overlay 方案详细设计（如适用）

- 高亮层实现方式
- 鼠标/触摸事件处理
- iframe / Shadow DOM 兼容策略
- 与页面事件的冲突解决

### 3. 结论判定

- **最优**：Content Script overlay 方案完整支持所有场景 → F25 脱离 DevTools 运行
- **可接受**：overlay 支持大部分场景，iframe 需额外处理 → F25 带限制说明
- **最低可接受**：仅在 DevTools Panel 内可用 → F25 依赖 DevTools Panel 形态
- **不可接受**：overlay 方案严重影响页面体验 → 需探索 `chrome.devtools.inspectedWindow.eval('inspect(element)')` 方案
