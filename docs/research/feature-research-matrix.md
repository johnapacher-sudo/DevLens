# DevLens 功能全景与调研矩阵

> Date: 2026-04-21
> 从用户原始需求中系统性挖掘的所有功能点，标记确定性与待调研项

---

## 一、资源感知层 — "看到页面有什么"

| # | 功能点 | 说明 | 调研项 |
|---|--------|------|--------|
| F1 | HTML 源码获取 | 获取页面完整 HTML，含动态渲染后的 DOM | 无。`chrome.devtools.inspectedWindow.getResources()` + CDP `DOM.getDocument` 确定可行 |
| F2 | JS 文件清单与内容获取 | 列出所有加载的 JS 文件，获取源码内容 | 无。`getResources()` + `getResourceContent()` 确定可行 |
| F3 | 动态加载的 JS 追踪 | 页面运行中动态 import/script 注入的 JS | **需调研**：CDP `Debugger.scriptParsed` 事件能否可靠捕获所有动态脚本（包括 `eval`、`new Function`、dynamic import） |
| F4 | CSS 文件清单与内容获取 | 所有样式表源码 | 无。同 F1 路径确定可行 |
| F5 | Source Map 反向解析 | 将打包后代码映射回原始源码 | **需调研**：① source map 文件的可获取率（线上多少比例的站点提供 source map）；② `source-map` 库在扩展环境中的解析精度；③ 内联 source map 的处理方式 |
| F6 | 网络请求列表 | 所有 HTTP 请求的 URL、方法、状态码、耗时 | 无。CDP `Network.requestWillBeSent` 确定可行 |
| F7 | 请求/响应体内容获取 | 获取请求参数和响应 body | **需调研**：`Network.getResponseBody` 对大体积响应（如几 MB 的 API 返回）是否有截断或性能问题 |
| F8 | Cookie / Storage 读取 | LocalStorage、SessionStorage、Cookie | 无。CDP 确定可行 |
| F9 | Console 日志捕获 | 捕获页面 console 输出和 JS 错误 | 无。CDP `Runtime.consoleAPICalled` + `Runtime.exceptionThrown` 确定 |
| F10 | 运行时变量状态快照 | 当前作用域内的变量值、对象引用 | **需调研**：CDP `Runtime.getProperties` 对闭包内变量、私有字段的可达性；能否在不打断点的情况下获取特定作用域的变量 |

---

## 二、理解定位层 — "AI 理解代码在干什么"

| # | 功能点 | 说明 | 调研项 |
|---|--------|------|--------|
| F11 | AI 解释 JS 代码逻辑 | 用户选中一段代码，AI 解释其含义 | **需调研**：如何控制 token 消耗 — 单个 JS 文件可能几万行，需要确定：最小上下文窗口策略；是否需要 AST 预处理提取函数签名+注释作为摘要 |
| F12 | DOM 元素 → 关联 JS 定位 | 用户点击页面元素，定位到控制它的 JS 代码 | **需调研**：① React/Vue 中，能否从虚拟 DOM 节点反查到组件函数；② 原生 JS 中，能否通过 `getEventListeners`（Chrome 私有 API）获取事件处理器并映射到源码位置；③ 框架特异性的映射规则 |
| F13 | 函数调用链追踪 | 追踪一个函数从入口到当前被调用的完整链路 | **需调研**：CDP `Debugger.pause` + `Debugger.evaluateOnCallFrame` 的性能开销；能否在不显著拖慢页面的情况下做调用链记录 |
| F14 | AI 识别请求的业务含义 | 根据请求 URL、参数、响应，AI 推断这个接口在做什么 | 无技术调研。这是纯 AI prompt 设计问题 |
| F15 | 代码依赖关系分析 | 分析模块间的引用和依赖关系 | **需调研**：AST 工具（`acorn`/`@babel/parser`）能否在扩展 Service Worker 环境中运行；对 ESM 和 CommonJS 混合场景的支持度 |

---

## 三、修改控制层 — "AI 帮你改"

| # | 功能点 | 说明 | 调研项 |
|---|--------|------|--------|
| F16 | JS 代码原地修改 | 修改运行中的 JS 逻辑并立即生效 | **核心调研**：`Debugger.setScriptSource` 的实际可靠性（见调研 A 详细拆解） |
| F17 | 注入覆盖代码 | 不改原文件，注入新代码覆盖原逻辑 | 无。`chrome.scripting.executeScript` + `world: "MAIN"` 确定可行。这是 F16 不可行时的备选方案 |
| F18 | DOM 元素属性修改 | 修改元素属性、文本、样式 | 无。确定可行 |
| F19 | CSS 样式实时修改 | 修改/覆盖样式规则并实时预览 | 无。CDP `CSS.setStyleSheetText` 确定 |
| F20 | 请求拦截与改写 | 拦截特定请求，修改请求参数或响应内容 | **需调研**：MV3 下通过 CDP `Fetch.enable` 做拦截的性能开销（对页面加载速度的影响）；能否按 pattern 过滤只拦截目标请求 |
| F21 | API Mock | 将某个接口的响应固定为指定内容 | 同 F20，技术路径一致 |
| F22 | 修改的 Diff 展示与确认 | 展示 AI 建议的修改内容，用户确认后应用 | 无技术调研。纯 UI/UX 设计问题 |
| F23 | 修改回滚 | 撤销已应用的修改，恢复原始状态 | **需调研**：`setScriptSource` 修改后，能否通过再次调用恢复原始代码来完整回滚；已执行的副作用（如已发送的请求、已修改的全局变量）如何处理 |

---

## 四、交互体验层 — "怎么用起来舒服"

| # | 功能点 | 说明 | 调研项 |
|---|--------|------|--------|
| F24 | 扩展 UI 形态选型 | DevTools Panel / Side Panel / Popup / 独立窗口 | **需调研**：Side Panel 中 `chrome.debugger` 的可用性（Side Panel 不在 DevTools 上下文中，部分 API 可能受限） |
| F25 | 页面元素选择器 | 类似 DevTools 的 inspect 功能，点击选中页面元素 | **需调研**：在非 DevTools Panel 环境下实现 inspect 模式的方式（可能需要 Content Script 注入 overlay） |
| F26 | 代码编辑器组件 | 展示和编辑代码的编辑器（语法高亮、diff） | 无调研。Monaco Editor / CodeMirror 均有成熟方案，需确认在扩展环境中的打包体积和加载性能 |
| F27 | AI 对话界面 | 用户与 AI 的多轮对话交互 | 无调研。纯前端 UI |
| F28 | 快捷操作面板 | 常用操作的一键入口（如"解释这段代码""查找调用方"） | 无调研。纯 UI 设计 |

---

## 五、基础设施层 — "底层支撑"

| # | 功能点 | 说明 | 调研项 |
|---|--------|------|--------|
| F29 | AI 模型接入方式 | 调用云端 API vs 本地模型 | **需调研**：① 云端 API（OpenAI/Claude）的延迟和成本；② 本地模型（如通过 WebLLM/Ollama）在浏览器中的推理速度和模型大小限制 |
| F30 | AI Prompt 工程策略 | 如何高效地将页面上下文喂给 AI | **需调研**：不同场景下的最优 prompt 结构 — 理解代码、修改代码、定位问题分别需要什么上下文 |
| F31 | 数据安全与隐私 | 页面源码发送到 AI API 的合规性 | **需调研**：是否需要支持纯本地模式；企业用户对代码外发的接受度 |
| F32 | 扩展分发方式 | Chrome Web Store 上架 vs 独立分发 | **需调研**：`debugger` 权限扩展在 Chrome Web Store 的审核通过率和审核周期；参考 React DevTools 等类似扩展的经验 |
| F33 | 多浏览器支持 | Chrome 以外的 Edge/Firefox/Safari | **需调研**：Firefox 的 `browser.devtools` 和 CDP 兼容性；Safari Web Extension 的能力边界 |

---

## 核心调研项详细拆解

### 调研 A：`Debugger.setScriptSource` 可靠性（阻塞 F16）

```
验证矩阵：
├── 基础场景
│   ├── 简单 <script> 标签内的代码修改          → 预期可行
│   ├── 外部 JS 文件修改                         → 预期可行
│   └── 修改后是否立即重新执行                    → 需验证
├── 打包场景
│   ├── webpack IIFE 包裹的代码修改              → 需验证闭包是否破坏
│   ├── Vite ESM 模块修改                        → 需验证 import 关系是否保持
│   └── minified 代码修改                        → 需验证 source map 反向应用
├── 已执行代码
│   ├── 修改已执行的顶层初始化逻辑               → 需验证是否生效（大概率不生效）
│   ├── 修改尚未调用的函数体                     → 预期可行
│   └── 修改事件回调函数                         → 需验证
└── 框架场景
    ├── React 组件函数修改后重渲染               → 需验证
    ├── Vue setup 函数修改                       → 需验证
    └── 修改触发热更新还是全量刷新               → 需验证
```

### 调研 B：Side Panel + `chrome.debugger` 组合可用性（阻塞 F24）

```
验证项：
├── Side Panel 中能否调用 chrome.debugger.attach()
├── Side Panel 中能否接收 CDP 事件
├── Side Panel 关闭后 debugger 会话是否保持
└── Side Panel 与 Content Script 的消息通信链路
```

### 调研 C：AST 分析在扩展中的可行性（阻塞 F12, F15）

```
验证项：
├── acorn / @babel/parser 能否在 Service Worker 中运行
├── 解析 500KB+ JS 文件的耗时是否可接受（<2s）
├── 依赖追踪算法的复杂度（从变量名反向查引用）
└── 能否构建 "DOM 元素 → 事件处理器 → 源码位置" 的映射
```

---

## 统计总览

| 分类 | 功能总数 | 无需调研 | 需要调研 |
|------|---------|----------|----------|
| 资源感知 | 10 | 6 | 4 |
| 理解定位 | 5 | 1 | 4 |
| 修改控制 | 8 | 4 | 4 |
| 交互体验 | 5 | 3 | 2 |
| 基础设施 | 5 | 0 | 5 |
| **合计** | **33** | **14** | **19** |

**3 个阻塞性调研**（决定项目能否成立）：A（setScriptSource）、B（Side Panel + debugger）、C（AST 分析）。建议先并行验证这三个，结果出来后再决定后续投入。
