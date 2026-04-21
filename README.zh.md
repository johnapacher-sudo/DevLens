# DevLens

<!-- README-I18N:START -->

[English](./README.md) | **中文**

<!-- README-I18N:END -->

**AI 驱动的 Chrome 扩展，实时检查、分析和修改网页 — 像一个有大脑的 DevTools。**

DevLens 让你以编程方式完整访问网页的所有资源 — HTML、CSS、JavaScript、网络请求 — 并将它们连接到一个 AI，通过自然语言理解、导航和修改页面上的一切。它就是你在 Chrome DevTools 中做的所有事情，只不过由 AI 驱动，而不是手动点击。

## 功能特性

- **源码理解** — 通过 Source Map 还原原始源码，或回退到基于 AST 的反混淆。利用智能分片和语义搜索在大型打包文件中高效导航。
- **框架检测** — 自动检测运行时的 React、Vue、Angular 和 Svelte。遍历组件树、检查 props/state，并从 DOM 元素追溯到拥有它的组件。
- **事件追踪** — 选择任意元素，即时查看附加在其上的所有事件监听器、处理函数源码以及通过 CDP `DOMDebugger.getEventListeners` 获取的原始文件位置。
- **网络拦截** — 使用 CDP `Fetch` domain 捕获、检查和修改传输中的 HTTP 请求和响应。模拟 API 响应、注入请求头或模拟错误状态。
- **实时 DOM 与 CSS 编辑** — 用自然语言描述修改，让 AI 生成并应用 DOM 变更或 CSS 覆盖。所有修改均有快照备份，可即时回滚。
- **AI 驱动分析** — 提出开放式问题，例如 *"登录流程是怎么工作的？"* 或 *"为什么这个按钮点击没有响应？"*，获得基于实际运行代码的回答。

## 工作原理

DevLens 由三层架构组成：

```mermaid
graph LR
    subgraph collection [资源采集]
        HTML[HTML / DOM]
        CSS[样式表]
        JS[JS 源码]
        Net[网络请求]
        Runtime[运行时状态]
    end

    subgraph ai [AI 处理]
        Context[上下文构建器]
        LLM[LLM 路由]
        Planner[操作规划器]
    end

    subgraph execution [操作执行]
        DOMmod[DOM 修改器]
        CSSmod[CSS 修改器]
        JSinject[JS 注入器]
        NetMod[请求修改器]
    end

    HTML --> Context
    CSS --> Context
    JS --> Context
    Net --> Context
    Runtime --> Context
    Context --> LLM
    LLM --> Planner
    Planner --> DOMmod
    Planner --> CSSmod
    Planner --> JSinject
    Planner --> NetMod
```

1. **资源采集** — Content Script 和 Chrome DevTools Protocol 收集页面资源：DOM 树、样式表、JS 源码（支持 Source Map 解析）、网络流量和运行时状态。
2. **AI 处理** — 上下文构建器仅组装相关的页面数据切片（使用 AST 索引和语义搜索），然后路由到 LLM 进行分析或操作规划。
3. **操作执行** — AI 的规划被转化为具体的浏览器操作：DOM 变更、CSS 覆盖、JS 注入或请求修改 — 所有操作都有快照备份，支持即时回滚。

## 使用场景

### 定位并理解 JS 逻辑

> *"找到这个页面处理表单提交的函数，并解释它执行了哪些验证。"*

DevLens 从提交按钮的事件监听器出发，通过 Source Map 追溯到原始处理函数代码，然后将相关代码片段发送给 AI 进行解释。

### 即时修改页面状态

> *"隐藏付费墙弹窗并恢复页面滚动。"*

AI 识别弹窗元素和滚动锁定样式，生成最小化的 DOM/CSS 修改，预览后确认即可应用。

### 拦截并模拟 API 响应

> *"让 /api/user 接口返回一个高级用户，这样我就能测试高级版 UI 了。"*

DevLens 设置 CDP Fetch 拦截，捕获匹配的请求，并返回修改后的响应体 — 无需代理服务器。

### 调试框架组件

> *"展示当前选中组件的 React state，并解释它为什么会重新渲染。"*

DevLens 读取选中元素的 React Fiber 树，提取 props、state 和 hooks，然后让 AI 分析重渲染的触发原因。

## 技术能力

DevLens 在 Chrome 扩展沙箱内运行，由 CDP（Chrome DevTools Protocol）驱动。以下是其能力范围：

| | 能力 | 机制 |
|---|---|---|
| **可以做到** | 完整的 DOM/CSS 读写 | Content Script |
| | 在页面上下文中执行任意 JS | `chrome.scripting`，使用 `world: 'MAIN'` |
| | 读取所有 JS 源文件 | CDP `Debugger.getScriptSource` |
| | 拦截和修改请求/响应 | CDP `Fetch` domain |
| | 设置断点、单步调试 | CDP `Debugger` domain |
| | 访问 Cookie、localStorage、IndexedDB | CDP `Storage` / `Network` domains |
| | 截取屏幕截图 | CDP `Page.captureScreenshot` |
| | 性能与内存分析 | CDP `Performance` / `HeapProfiler` |
| **做不到** | 访问 `chrome://` 内部页面 | 浏览器安全策略 |
| | 为页面级 JS 绕过 CORS | 同源策略由浏览器强制执行 |
| | 跨页面刷新持久化修改 | 修改仅存在于运行时（重注入可模拟持久化） |
| | 检查其他扩展 | 扩展隔离机制 |
| | 访问浏览器外的系统进程 | 浏览器沙箱 |

## 对比

| | DevLens | Chrome DevTools MCP | Claude Browser Use | GitHub Copilot |
|---|---|---|---|---|
| 在浏览器内运行 | 是 | 否（外部 MCP 服务器） | 是（基于截图） | 否（仅编辑器） |
| 读取实际源码 | 是（Source Map + AST） | 部分（CDP 访问） | 否 | 是（本地文件） |
| 框架感知 | 是（React、Vue、Angular、Svelte） | 否 | 否 | 否 |
| 修改运行中的页面 | 是（支持回滚） | 是（通过 CDP） | 是（点击/输入） | 否 |
| 自然语言交互 | 是 | 是（通过 MCP 客户端） | 是 | 是 |
| 无需外部服务器 | 是 | 否 | 否 | 否 |

## 快速开始

> **注意**：DevLens 正处于早期开发阶段。以下说明描述的是计划中的开发环境搭建流程。

### 前置要求

- Node.js >= 18
- Chrome 或基于 Chromium 的浏览器
- LLM API 密钥（Claude、OpenAI 或兼容接口）

### 开发

```bash
# 克隆仓库
git clone https://github.com/user/DevLens.git
cd DevLens

# 安装依赖
npm install

# 构建扩展
npm run build

# 在 Chrome 中加载：
# 1. 打开 chrome://extensions
# 2. 启用"开发者模式"
# 3. 点击"加载已解压的扩展程序"并选择 dist/ 目录
```

## 路线图

### 第一阶段 — 资源浏览器（MVP）

- 收集并展示所有页面资源（HTML、CSS、JS、网络请求）
- 为已加载的脚本构建基于 AST 的文件索引
- Source Map 检测与原始源码还原
- 侧边面板 UI，用于浏览资源树

### 第二阶段 — AI DOM 操作

- 自然语言转 DOM/CSS 修改
- 基于快照的撤销/重做
- 带 AI 上下文的元素选择器
- 应用修改前的可视化差异预览

### 第三阶段 — 深度代码智能

- 框架组件树提取（React、Vue）
- 结合 Source Map 的事件处理函数追踪
- 跨所有页面脚本的语义代码搜索
- 多轮对话与持久化页面上下文

### 第四阶段 — 网络与运行时控制

- 请求/响应拦截与修改
- 通过自然语言模拟 API 响应
- 运行时变量检查与修改
- 性能分析与 AI 生成的优化建议

## 贡献

欢迎贡献。请先开一个 Issue 讨论你想修改的内容。

## 许可证

[MIT](LICENSE)
