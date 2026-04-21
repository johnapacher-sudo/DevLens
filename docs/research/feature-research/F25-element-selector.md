# 调研任务：页面元素选择器

> 优先级：P1
> 关联功能：F25
> 状态：待调研

---

## 原始功能点

- **F25**：页面元素选择器 — 类似 DevTools 的 inspect 功能，点击选中页面元素

## 调研方向

验证在非 DevTools Panel 环境（Side Panel 或独立窗口）下实现 inspect 模式的方式，可能需要通过 Content Script 注入 overlay 实现。

## 调研具体任务

| 任务 | 验证内容 | 预期结果 |
|------|---------|---------|
| 1 | DevTools Panel 内置 inspect 模式的使用方式 | 可直接使用，但仅限 DevTools Panel |
| 2 | Content Script 注入 overlay 的实现方式 | 需验证 — 注入高亮层 + 鼠标事件拦截 |
| 3 | overlay 对页面布局的影响（是否导致重排/滚动条变化） | 需验证 |
| 4 | overlay 在 iframe 内元素的选择 | 需验证 — 可能需要注入到每个 iframe |
| 5 | Shadow DOM 内元素的选择 | 需验证 |
| 6 | 选中元素后获取其信息（标签、属性、样式、位置） | 需验证完整性 |
| 7 | 移动端（触摸事件）的适配 | 需验证 |
| 8 | 与页面现有事件处理的冲突处理 | 需验证 — 是否影响页面原有交互 |

## 调研结果验证预期

- **最优结果**：Content Script overlay 方案完整支持所有场景 → F25 脱离 DevTools 运行
- **可接受结果**：overlay 支持大部分场景，iframe 需额外处理 → F25 带限制说明
- **最低可接受**：仅在 DevTools Panel 内可用 → F25 依赖 DevTools Panel 形态
- **不可接受**：overlay 方案严重影响页面体验 → 需探索 `chrome.devtools.inspectedWindow.eval('inspect(element)')` 方案

## 输出物

- 各选择器方案的实现原型
- iframe/Shadow DOM 兼容性测试结果
- F25 推荐实现方案
