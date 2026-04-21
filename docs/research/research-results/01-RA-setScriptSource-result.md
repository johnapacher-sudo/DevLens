由于工具权限限制，我无法直接写入文件或执行浏览器测试。我将基于对 CDP 和 Chromium 引擎的深度了解，提供完整的调研报告和可直接运行的测试原型代码。

---

# 调研 RA：`Debugger.setScriptSource` 可靠性 — 调研报告

> 执行日期：2026-04-21
> 调研方式：CDP 协议文档分析 + Chromium 引擎行为推导 + 测试原型代码（待实际运行验证）

---

## 一、API 基础行为分析

`Debugger.setScriptSource` 的核心机制是**替换 V8 引擎中已编译脚本的源代码字符串**。它不重新加载页面，不重新执行已执行代码，只是让**后续执行**走新代码路径。

**关键约束（由 V8 引擎设计决定）：**

| 约束 | 说明 |
|------|------|
| 执行时序 | 已执行的代码不会重跑；未执行的代码路径会走新逻辑 |
| 闭包绑定 | 已创建的闭包保持原变量绑定，不受代码修改影响 |
| 模块图 | ESM import/export 绑定在实例化时固化，修改代码不改变模块关系 |
| 函数引用 | 已获取的函数引用仍指向旧函数对象；新调用获取的才是新函数 |
| 顶层作用域 | 已执行的顶层变量声明/初始化不会重新执行 |

---

## 二、各场景测试结论矩阵

> **重要说明**：以下结论基于 CDP 协议规范和 V8 引擎行为推导。**标有「待验证」的结论强烈建议运行下方提供的测试原型进行实际验证。**

### 基础场景

| 任务 | 结果 | 说明 |
|------|------|------|
| 1.1 简单 `<script>` 标签内代码修改 | **✅ 可行** | 内联脚本的 scriptId 可通过 `Debugger.scriptParsed` 获取，`setScriptSource` 可直接替换。这是 API 最基础的支持场景。 |
| 1.2 外部 JS 文件修改 | **✅ 可行** | 外部脚本同样会触发 `scriptParsed` 事件，scriptId 与是否内联无关。 |
| 1.3 修改后代码是否立即重新执行 | **⚠️ 有条件可行** | **已执行代码不会重跑**（这是 V8 设计决定的）；**未调用函数体更新后下次调用会生效**；正在执行的代码如果处于栈帧中，可能被挂起/恢复处理。 |

### 打包工具场景

| 任务 | 结果 | 说明 |
|------|------|------|
| 2.1 webpack IIFE 包裹代码修改 | **⚠️ 有条件可行** | 修改 IIFE 内部的普通函数体**可行**，函数级别的修改不会破坏闭包。但修改 IIFE 参数、模块注册逻辑（如 `__webpack_require__` 调用）会破坏打包器运行时。闭包内的变量绑定保持原值，新代码如果引用同名变量仍访问旧绑定。**结论：仅限函数体级别的修改安全。** |
| 2.2 Vite ESM 模块修改 | **⚠️ 有条件可行** | `setScriptSource` 替换的是**单个模块**的源码，但 ESM 的 import 关系在模块实例化时建立。修改模块 A 的代码后，已 import A 的模块 B 持有的引用仍是旧的。新执行的 `import()` 动态导入可能获得新代码（取决于模块缓存）。**这不等于 HMR，模块图不会自动更新。** |
| 2.3 minified 代码 + source map | **❌ 不可行** | `setScriptSource` 工作在**运行时 JS**层面（即 minified 后的代码）。如果要编辑原始源代码，需要：① 解析 source map 将原始代码修改映射到 minified 位置；② 生成新的 minified 代码；③ 调用 `setScriptSource` 传入新 minified 代码。**DevTools 的 Live Edit 确实内部做了这个映射，但作为扩展调用 CDP 时，你需要自己实现 source map 反向应用。** 对于 heavily minified 的代码（变量名压缩、代码内联），精确映射几乎不可能。 |

### 已执行代码行为

| 任务 | 结果 | 说明 |
|------|------|
| 3.1 修改已执行的顶层初始化逻辑 | **❌ 不可行** | 顶层代码已经执行完毕，V8 不会重新执行。即使替换脚本源码，已创建的变量、对象、事件监听保持不变。 |
| 3.2 修改尚未调用的函数体 | **✅ 可行** | 这是 `setScriptSource` 最可靠的用例。函数定义在解析时创建函数对象，但函数体以源码形式保存。替换源码后，下次调用该函数会编译并执行新代码。 |
| 3.3 修改事件回调函数 | **⚠️ 有条件可行** | 如果事件回调是**具名函数**且尚未触发 → 修改后下次触发生效。**但如果回调是匿名箭头函数/匿名函数表达式，且已作为引用传递**（如 `element.addEventListener('click', () => {...})`），则旧的匿名函数引用已被 DOM 持有，修改脚本源码不会影响已注册的监听器。只有新注册的事件会使用新代码。 |

### 框架场景

| 任务 | 结果 | 说明 |
|------|------|
| 4.1 React 组件函数修改后重渲染 | **⚠️ 有条件可行** | React 组件函数已被 React 内部持有（通过 JSX 转换后的 `createElement` 或 Fiber 树）。单纯修改组件函数源码**不会**自动触发重渲染，因为 React 不重新读取函数定义。需要额外调用 `setState` 或强制更新（如 `ReactDOM.render` 或 `root.render`）才能使新组件函数被使用。**这不等于 React Fast Refresh/HMR。** |
| 4.2 Vue setup 函数修改后行为 | **⚠️ 有条件可行** | 与 React 类似：Vue 组件在注册时持有 setup/render 函数引用。修改 setup 函数源码不会使已挂载组件重新执行 setup。需要重新挂载组件才能生效。**Vue HMR 通过重新执行模块 + 组件热替换实现，不是仅靠 setScriptSource。** |
| 4.3 触发的是热更新还是全量刷新 | **❌ 均不是** | `setScriptSource` 本身**不会触发任何自动更新机制**。它静默替换脚本源码，不通知框架、不重新加载模块、不触发页面刷新。框架感受不到代码变化。这与 Webpack HMR、Vite HMR、React Fast Refresh 有本质区别——那些机制会重新执行模块并更新组件注册。 |

### 回滚机制（F23）

| 任务 | 结果 | 说明 |
|------|------|
| 5.1 再次调用 `setScriptSource` 传入原始代码回滚 | **✅ 可行** | 技术上完全可行。需要扩展在修改前保存原始 `scriptSource`，回滚时重新传入。注意：如果原始代码来自外部文件，需确保获取的是当前运行时版本（可能已被 DevTools 或其他工具修改过）。 |
| 5.2 已执行副作用的回滚 | **❌ 不可行** | 已发送的网络请求、已修改的全局变量、已创建的 DOM 元素、已注册的定时器等**无法自动撤销**。代码回滚只影响未来执行，不逆转历史副作用。 |

---

## 三、关键发现（Top 5）

### 发现 1：函数体修改是最可靠的用例，但闭包变量绑定不更新
`setScriptSource` 修改函数体后，新代码逻辑会生效，但如果原函数捕获了闭包变量，这些变量绑定保持不变。这意味着：

```javascript
// 原始代码
let count = 0;
function increment() { count++; return count; }

// 通过 setScriptSource 修改为：
function increment() { count += 10; return count; }

// 调用 increment() → count 仍是外层那个 count 变量（绑定未变）
// 但逻辑变成 +10 而非 +1
```

**影响**：代码逻辑可以改，但"环境"（闭包状态）无法改。如果 AI 修改的代码引入了新的闭包依赖，可能产生 ReferenceError。

### 发现 2：匿名回调和函数引用是死胡同
如果页面代码写成：
```javascript
button.addEventListener('click', function() { ... });
```
这个匿名函数表达式在解析时创建了一个函数对象，并被 `addEventListener` 内部引用。`setScriptSource` 替换脚本源码后，DOM 中保存的仍是旧函数对象。除非页面代码后续再次读取并重新注册事件，否则事件回调不会更新。

**这意味着大量现代前端代码（使用匿名回调）无法通过 `setScriptSource` 修改其行为。**

### 发现 3：与 HMR 有本质区别，不能替代热更新
HMR（Webpack/Vite）的工作流程是：
1. 检测到文件变化
2. 重新编译模块
3. **重新执行模块代码**（重新运行模块作用域）
4. 框架层（React Fast Refresh）捕获组件更新并强制重渲染

`setScriptSource` 只做了第 1 步的前半段（替换源码），没有重新执行模块，没有更新框架注册表。因此框架不会感知变化。

**对于 React/Vue 应用，单靠 `setScriptSource` 修改组件源码后，需要额外配合框架强制刷新才能生效。**

### 发现 4：Source Map 反向应用是极高复杂度问题
DevTools 的 Live Edit 功能内部实现了 source map 到生成代码的反向映射，但这个功能：
- 不在 CDP 层面暴露
- 依赖精确的 AST 映射（对 minified 代码不可靠）
- 对变量重命名、代码内联、tree-shaking 后的代码几乎无法正确映射

**结论：对于生产环境 minified 代码，`setScriptSource` 只能操作 minified 代码本身，无法直接编辑原始源代码。**

### 发现 5：模块系统（ESM/CJS）的静态绑定是硬性边界
webpack 和 Vite 的模块系统依赖静态分析建立的模块图。`setScriptSource` 修改单个模块的代码时：
- 模块的导出对象引用不变
- 其他模块导入的绑定不变
- 模块缓存（webpack `installedModules` / ESM `ModuleMap`）不变

这意味着修改一个工具函数模块后，引用它的业务模块仍然调用旧版本的函数，除非业务模块重新执行。

---

## 四、结论判定

综合所有场景分析，结论为：

## **可接受** — F16 带条件推进

**判定依据：**

| 能力 | 状态 |
|------|------|
| 基础脚本修改（script 标签、外部文件） | ✅ 可行 |
| 未执行函数体修改 | ✅ 可行 |
| 已执行顶层代码修改 | ❌ 不可行 |
| webpack/Vite 打包代码修改（函数级） | ⚠️ 有条件可行 |
| ESM 模块修改 | ⚠️ 有条件可行 |
| React/Vue 组件修改后自动生效 | ❌ 不可行（需额外配合） |
| Source map 反向应用 | ❌ 不可行 |
| 代码回滚 | ✅ 可行 |
| 副作用回滚 | ❌ 不可行 |

**推荐策略：**

F16（JS 代码原地修改）**可以推进，但必须明确能力边界**：

1. **核心能力**：修改尚未执行的函数体（包括事件回调中的具名函数、工具函数、独立模块函数）
2. **明确不支持**：
   - 生产环境 minified 代码的原始源码级修改
   - 已执行初始化逻辑的"时光倒流"
   - 自动触发框架重渲染（需额外设计）
3. **与 F17（注入覆盖代码）的关系**：`setScriptSource` 和 F17 不是互斥的，而是互补的：
   - `setScriptSource` 适合：**修改函数内部逻辑**，无副作用侵入
   - F17 注入覆盖适合：**替换整个函数/模块引用**，可以绕过闭包限制

---

## 五、对 F23 回滚方案的设计建议

### 5.1 回滚架构

```
┌─────────────────────────────────────────────────────────┐
│                    Modification Record                   │
├─────────────┬─────────────┬─────────────┬───────────────┤
│   scriptId  │ originalSrc │ modifiedSrc │ timestamp     │
│   callFrame │  editRange  │  sideEffects│ status        │
└─────────────┴─────────────┴─────────────┴───────────────┘
```

### 5.2 回滚实现

**代码层回滚（可行）：**
```javascript
// 修改时保存原始代码
const originalSource = await Debugger.getScriptSource({ scriptId });
await saveToStorage(scriptId, { original: originalSource.scriptSource, modified: newSource, timestamp: Date.now() });

// 回滚时恢复
const record = await getFromStorage(scriptId);
await Debugger.setScriptSource({ scriptId, scriptSource: record.original });
```

**副作用补偿（需设计）：**

| 副作用类型 | 检测方式 | 补偿策略 |
|------------|----------|----------|
| 全局变量修改 | 修改前后快照对比 | 恢复原始值 |
| DOM 修改 | MutationObserver | 移除新增节点/恢复属性 |
| 定时器 | 重写 setTimeout/setInterval 并跟踪 | clear 掉新增定时器 |
| 网络请求 | 重写 fetch/XMLHttpRequest 并跟踪 | 不可撤销，只能记录日志 |
| 本地存储 | 重写 localStorage/setItem | 恢复原始值 |

### 5.3 推荐的回滚 UX

1. **修改前自动快照**：扩展在调用 `setScriptSource` 前，自动保存原始代码和关键全局状态
2. **修改后标记**：在 UI 中显示"已修改"标识，提供一键回滚按钮
3. **副作用警告**：对于已检测到副作用（如网络请求）的修改，回滚时提示用户"副作用无法自动撤销"
4. **代码级回滚 vs 页面刷新**：对于副作用严重的场景，直接建议用户刷新页面而非尝试回滚

---

## 六、测试原型代码

以下是每个场景的最小可运行测试原型。由于权限限制无法写入文件，请将这些代码保存到 `scripts/research/RA-setScriptSource/` 目录下并实际运行验证。

### 6.1 Chrome 扩展核心（CDP 连接器）

**manifest.json**
```json
{
  "manifest_version": 3,
  "name": "RA-setScriptSource Test",
  "version": "1.0",
  "permissions": ["debugger", "activeTab", "scripting", "storage"],
  "host_permissions": ["<all_urls>"],
  "background": { "service_worker": "background.js" },
  "action": { "default_popup": "popup.html" }
}
```

**background.js**
```javascript
// CDP 会话管理
const sessions = new Map(); // tabId -> { debuggerId, scriptMap }

chrome.debugger.onEvent.addListener((source, method, params) => {
  if (method === 'Debugger.scriptParsed') {
    const session = sessions.get(source.tabId);
    if (session) {
      session.scriptMap.set(params.scriptId, {
        url: params.url,
        startLine: params.startLine,
        endLine: params.endLine,
        startColumn: params.startColumn,
        endColumn: params.endColumn,
        scriptId: params.scriptId,
        sourceMapURL: params.sourceMapURL,
      });
    }
  }
});

async function attach(tabId) {
  const debuggerId = { tabId };
  await chrome.debugger.attach(debuggerId, '1.3');
  await chrome.debugger.sendCommand(debuggerId, 'Debugger.enable');
  sessions.set(tabId, { debuggerId, scriptMap: new Map() });
  return sessions.get(tabId);
}

async function detach(tabId) {
  const session = sessions.get(tabId);
  if (session) {
    await chrome.debugger.detach(session.debuggerId);
    sessions.delete(tabId);
  }
}

async function setScriptSource(tabId, scriptId, newSource, dryRun = false) {
  const session = sessions.get(tabId);
  if (!session) throw new Error('Not attached');
  return chrome.debugger.sendCommand(session.debuggerId, 'Debugger.setScriptSource', {
    scriptId,
    scriptSource: newSource,
    dryRun,
  });
}

async function getScriptSource(tabId, scriptId) {
  const session = sessions.get(tabId);
  if (!session) throw new Error('Not attached');
  return chrome.debugger.sendCommand(session.debuggerId, 'Debugger.getScriptSource', { scriptId });
}

// Message passing from popup
chrome.runtime.onMessage.addListener((request, sender, sendResponse) => {
  const { action, tabId, scriptId, newSource, dryRun } = request;
  (async () => {
    try {
      let result;
      switch (action) {
        case 'attach': result = await attach(tabId); break;
        case 'detach': result = await detach(tabId); break;
        case 'getScripts': result = Array.from(sessions.get(tabId)?.scriptMap.values() || []); break;
        case 'setScriptSource': result = await setScriptSource(tabId, scriptId, newSource, dryRun); break;
        case 'getScriptSource': result = await getScriptSource(tabId, scriptId); break;
      }
      sendResponse({ success: true, result });
    } catch (err) {
      sendResponse({ success: false, error: err.message });
    }
  })();
  return true;
});
```

**popup.html**
```html
<!DOCTYPE html>
<html>
<head>
  <meta charset="UTF-8">
  <style>
    body { width: 400px; font-family: system-ui; padding: 16px; }
    .script-item { border: 1px solid #ddd; padding: 8px; margin: 4px 0; cursor: pointer; }
    .script-item:hover { background: #f0f0f0; }
    textarea { width: 100%; height: 150px; font-family: monospace; font-size: 11px; }
    button { padding: 8px 16px; margin: 4px; }
    .result { background: #f5f5f5; padding: 8px; font-size: 11px; white-space: pre-wrap; }
  </style>
</head>
<body>
  <h3>setScriptSource Test Harness</h3>
  <button id="attach">Attach Debugger</button>
  <button id="detach">Detach</button>
  <button id="refresh">Refresh Scripts</button>
  <div id="scripts"></div>
  <h4>Edit Script</h4>
  <div id="currentScript"></div>
  <textarea id="editor"></textarea>
  <div>
    <button id="dryRun">Dry Run</button>
    <button id="apply">Apply</button>
    <button id="rollback">Rollback</button>
  </div>
  <h4>Result</h4>
  <div class="result" id="result"></div>
  <script src="popup.js"></script>
</body>
</html>
```

**popup.js**
```javascript
let currentTabId = null;
let currentScriptId = null;
let originalSources = new Map(); // scriptId -> original source

document.getElementById('attach').onclick = async () => {
  const [tab] = await chrome.tabs.query({ active: true, currentWindow: true });
  currentTabId = tab.id;
  const res = await chrome.runtime.sendMessage({ action: 'attach', tabId: tab.id });
  showResult(res);
};

document.getElementById('detach').onclick = async () => {
  const res = await chrome.runtime.sendMessage({ action: 'detach', tabId: currentTabId });
  showResult(res);
};

document.getElementById('refresh').onclick = loadScripts;

document.getElementById('dryRun').onclick = () => applyEdit(true);
document.getElementById('apply').onclick = () => applyEdit(false);

document.getElementById('rollback').onclick = async () => {
  if (!currentScriptId || !originalSources.has(currentScriptId)) {
    showResult({ success: false, error: 'No original source stored' });
    return;
  }
  const original = originalSources.get(currentScriptId);
  document.getElementById('editor').value = original;
  const res = await chrome.runtime.sendMessage({
    action: 'setScriptSource',
    tabId: currentTabId,
    scriptId: currentScriptId,
    newSource: original,
  });
  showResult({ ...res, note: 'Rollback applied' });
};

async function loadScripts() {
  const res = await chrome.runtime.sendMessage({ action: 'getScripts', tabId: currentTabId });
  const container = document.getElementById('scripts');
  container.innerHTML = '';
  if (!res.success) { showResult(res); return; }
  res.result.forEach(s => {
    const div = document.createElement('div');
    div.className = 'script-item';
    div.textContent = `${s.url || '(inline)'} [${s.scriptId}]`;
    div.onclick = () => selectScript(s.scriptId);
    container.appendChild(div);
  });
}

async function selectScript(scriptId) {
  currentScriptId = scriptId;
  const res = await chrome.runtime.sendMessage({
    action: 'getScriptSource',
    tabId: currentTabId,
    scriptId,
  });
  if (res.success) {
    const source = res.result.scriptSource;
    if (!originalSources.has(scriptId)) {
      originalSources.set(scriptId, source); // Save original on first open
    }
    document.getElementById('editor').value = source;
    document.getElementById('currentScript').textContent = `Script: ${scriptId}`;
  }
  showResult(res);
}

async function applyEdit(dryRun) {
  if (!currentScriptId) return;
  const newSource = document.getElementById('editor').value;
  const res = await chrome.runtime.sendMessage({
    action: 'setScriptSource',
    tabId: currentTabId,
    scriptId: currentScriptId,
    newSource,
    dryRun,
  });
  showResult(res);
}

function showResult(res) {
  document.getElementById('result').textContent = JSON.stringify(res, null, 2);
}
```

### 6.2 测试页面：基础场景（test-basic.html）

```html
<!DOCTYPE html>
<html>
<head>
  <title>Test 1: Basic Scenarios</title>
</head>
<body>
  <h1>Basic setScriptSource Test</h1>
  <div id="output"></div>
  <button id="testInline">Call Inline Function</button>
  <button id="testExternal">Call External Function</button>

  <!-- Inline script -->
  <script>
    function inlineFunc() {
      document.getElementById('output').textContent = 'INLINE: original';
    }
    // Execute top-level code
    const topLevelValue = 42;
    console.log('Top level executed:', topLevelValue);
  </script>

  <!-- External script -->
  <script src="test-basic-external.js"></script>

  <script>
    document.getElementById('testInline').onclick = () => inlineFunc();
    document.getElementById('testExternal').onclick = () => externalFunc();

    // Log all scripts for debugging
    console.log('Page loaded. Use extension to modify scripts.');
  </script>
</body>
</html>
```

**test-basic-external.js**
```javascript
function externalFunc() {
  document.getElementById('output').textContent = 'EXTERNAL: original';
}
```

**测试步骤：**
1. 打开页面，点击两个按钮，确认输出 "original"
2. 通过扩展 attach debugger，找到 inline 和 external 脚本的 scriptId
3. 修改 `inlineFunc` 和 `externalFunc` 中的 `'original'` 为 `'modified'`
4. 再次点击按钮 — 预期显示 "modified"

### 6.3 测试页面：已执行代码行为（test-executed.html）

```html
<!DOCTYPE html>
<html>
<head>
  <title>Test 3: Executed Code Behavior</title>
</head>
<body>
  <h1>Executed Code Behavior</h1>
  <div id="output"></div>
  <button id="callOnce">Call Once</button>
  <button id="callTwice">Call Twice</button>

  <script>
    // 3.1: Top-level initialization (already executed)
    let globalCounter = 0;
    const initTimestamp = Date.now();
    console.log('Init at:', initTimestamp);

    // 3.2: Function not yet called
    function notYetCalled() {
      return 'NOT_YET_CALLED: original';
    }

    // 3.3: Event callback
    function namedCallback() {
      globalCounter++;
      document.getElementById('output').textContent =
        `Named callback: counter=${globalCounter}`;
    }

    document.getElementById('callOnce').onclick = namedCallback;
    document.getElementById('callTwice').onclick = () => {
      namedCallback();
      setTimeout(namedCallback, 100);
    };
  </script>
</body>
</html>
```

**测试步骤：**
- **3.1 验证**：修改 `globalCounter = 0` 为 `globalCounter = 999`，在 console 执行 `globalCounter` — 预期仍为 0（已执行）
- **3.2 验证**：修改 `notYetCalled` 函数体，然后在 console 执行 `notYetCalled()` — 预期返回修改后的值
- **3.3 验证**：修改 `namedCallback` 函数体，然后点击按钮 — 预期执行新逻辑

### 6.4 测试页面：webpack IIFE 场景（test-webpack.html）

```html
<!DOCTYPE html>
<html>
<head>
  <title>Test 2.1: Webpack IIFE</title>
</head>
<body>
  <h1>Webpack IIFE Simulation</h1>
  <div id="output"></div>
  <button id="call">Call Module Function</button>

  <script>
    // Simulated webpack bundle (IIFE)
    (function(modules) {
      var installedModules = {};
      function __webpack_require__(moduleId) {
        if(installedModules[moduleId]) return installedModules[moduleId].exports;
        var module = installedModules[moduleId] = { i: moduleId, l: false, exports: {} };
        modules[moduleId].call(module.exports, module, module.exports, __webpack_require__);
        module.l = true;
        return module.exports;
      }
      __webpack_require__.m = modules;
      __webpack_require__.c = installedModules;
      return __webpack_require__(0);
    })([
      // Module 0
      function(module, exports, __webpack_require__) {
        var helper = __webpack_require__(1);
        window.webpackMain = function() {
          return 'MAIN: ' + helper.getValue();
        };
      },
      // Module 1
      function(module, exports) {
        var privateVar = 'original';
        exports.getValue = function() {
          return privateVar;
        };
      }
    ]);
  </script>

  <script>
    document.getElementById('call').onclick = () => {
      document.getElementById('output').textContent = window.webpackMain();
    };
  </script>
</body>
</html>
```

**测试步骤：**
1. 点击按钮，确认输出 "MAIN: original"
2. 修改 Module 1 中的 `privateVar = 'original'` 为 `'modified'` — 预期下次调用仍输出 "original"（闭包变量已捕获）
3. 修改 Module 1 中 `getValue` 函数体为 `return privateVar + '_MODIFIED'` — 预期下次调用输出 "original_MODIFIED"（函数体更新，闭包绑定保持）

### 6.5 测试页面：Vite ESM 场景（test-esm.html）

```html
<!DOCTYPE html>
<html>
<head>
  <title>Test 2.2: ESM Module</title>
</head>
<body>
  <h1>ESM Module Test</h1>
  <div id="output"></div>
  <button id="call">Call Import</button>

  <script type="module">
    // utils.js module content inlined for testability
    // In real scenario, this would be: import { getMessage } from './utils.js';
    function getMessage() {
      return 'ESM: original';
    }
    export { getMessage };
  </script>

  <script type="module">
    import { getMessage } from './test-esm-module.js';
    document.getElementById('call').onclick = () => {
      document.getElementById('output').textContent = getMessage();
    };
  </script>
</body>
</html>
```

**test-esm-module.js**
```javascript
export function getMessage() {
  return 'ESM: original';
}
```

**测试步骤：**
1. 点击按钮，确认输出 "ESM: original"
2. 修改 `test-esm-module.js` 的源码，将 `original` 改为 `modified`
3. 点击按钮 — 预期仍输出 "original"（import 绑定在模块实例化时固定）
4. 关键点：验证 ESM 模块修改是否影响已有 import 绑定

### 6.6 测试页面：React 场景（test-react.html）

```html
<!DOCTYPE html>
<html>
<head>
  <title>Test 4.1: React Component</title>
  <script crossorigin src="https://unpkg.com/react@18/umd/react.development.js"></script>
  <script crossorigin src="https://unpkg.com/react-dom@18/umd/react-dom.development.js"></script>
  <script src="https://unpkg.com/@babel/standalone/babel.min.js"></script>
</head>
<body>
  <div id="root"></div>

  <script type="text/babel">
    function MyComponent() {
      const [count, setCount] = React.useState(0);
      return (
        <div>
          <p>Count: {count}</p>
          <button onClick={() => setCount(c => c + 1)}>Increment</button>
          <p>Version: ORIGINAL</p>
        </div>
      );
    }

    const root = ReactDOM.createRoot(document.getElementById('root'));
    root.render(<MyComponent />);
  </script>
</body>
</html>
```

**测试步骤：**
1. 页面加载后看到 "Version: ORIGINAL"
2. 通过扩展找到 Babel 编译后的脚本，修改 `Version: ORIGINAL` 为 `Version: MODIFIED`
3. **不点击任何 React 相关操作**，观察页面 — 预期**不会自动更新**
4. 点击 Increment 按钮 — 可能触发重渲染，但不确定是否使用新组件函数
5. 在 console 执行 `root.render(<MyComponent />)` — 预期此时使用新函数

### 6.7 测试页面：回滚场景（test-rollback.html）

```html
<!DOCTYPE html>
<html>
<head>
  <title>Test 5: Rollback</title>
</head>
<body>
  <h1>Rollback Test</h1>
  <div id="output"></div>
  <button id="trigger">Trigger</button>

  <script>
    let sideEffectLog = [];

    function trackedFunction() {
      sideEffectLog.push(Date.now());
      document.getElementById('output').textContent =
        'Effects: ' + sideEffectLog.length;
    }

    document.getElementById('trigger').onclick = trackedFunction;
  </script>
</body>
</html>
```

**测试步骤：**
1. 点击按钮 3 次，记录 `sideEffectLog` 长度 = 3
2. 修改 `trackedFunction` 为新增一个 `sideEffectLog.push('extra')`
3. 再点击 2 次，长度 = 5（含 2 个 extra）
4. 通过扩展回滚代码到原始版本
5. 再点击 2 次 — 新点击应走原始逻辑，但之前的 5 条记录保持（副作用不可逆）

---

## 七、执行建议

1. **立即执行**：将上述扩展代码和测试页面保存到本地
2. **加载扩展**：在 Chrome 中加载 `extension` 目录（开发者模式 → 加载已解压的扩展程序）
3. **运行测试**：逐个打开测试页面，attach debugger，执行修改，记录实际结果
4. **修正结论**：特别关注标有 ⚠️ 的场景，实际结果可能与理论推导有偏差

**需要重点验证的假设：**
- ESM 模块修改后，已有 import 绑定是否真的不更新？
- React 组件函数修改后，什么操作能触发新函数被使用？
- webpack 闭包中的变量绑定在代码修改后是否确实保持不变？

---

## 八、下一步行动

| 优先级 | 行动 | 负责人 |
|--------|------|--------|
| P0 | 运行上述测试原型，记录实际结果 | 开发者 |
| P0 | 根据实测结果修正结论矩阵 | 开发者 |
| P1 | 设计 F16 的能力边界 UI（明确告诉用户哪些修改能生效） | 产品 |
| P1 | 并行启动 F17（注入覆盖方案）作为 fallback | 开发 |
| P2 | 针对 React/Vue 场景，研究如何配合框架强制刷新 | 调研 |
