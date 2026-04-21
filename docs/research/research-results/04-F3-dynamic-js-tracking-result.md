调研完成。以下是 **T04: 动态加载的 JS 追踪（F3）** 的完整研究结果。

---

## 前置依赖（T02 摘要）

```
UI 架构：混合方案 — Side Panel 主 UI + DevTools Panel fallback
CDP 调用：Side Panel 直接调用 chrome.debugger（无需 SW 中转）
消息链路：Side Panel ↔ 目标页面直接通信；SW 仅作持久化事件备份
```

---

## 1. 各动态加载方式捕获结果

| 加载方式 | 是否被捕获 | 可获取源码 | 来源信息完整度 | 备注 |
|---------|----------|----------|-------------|------|
| `eval()` | **是** | **是**（`Debugger.getScriptSource`） | **高** | `url` 为空，靠 `stackTrace` 追溯 |
| `new Function()` | **是** | **是** | **高** | 同 eval |
| `import()` | **是** | **是** | **完整** | `url` 为模块地址，`isModule: true` |
| 动态 `<script>` 注入 | **是** | **是** | **完整** | 外部脚本有 URL，inline 脚本同页面 URL |
| Web Worker | **是** | **是** | **完整** | 需单独为 Worker target attach |
| Service Worker | **是** | **是** | **完整** | 属于独立 target |

> **重要澄清**：`Page.getResourceContent` 对 eval/new Function 不可用（无网络请求）。应使用 `Debugger.getScriptSource(scriptId)`，它对**所有** V8 解析的脚本都可用。

---

## 2. `scriptParsed` 关键字段

| 字段 | 含义 | 来源追踪价值 |
|------|------|-------------|
| `scriptId` | 脚本唯一标识 | 查询源码的键 |
| `url` | 脚本 URL | eval/new Function 为空字符串 |
| `executionContextId` | 执行上下文 ID | 区分主页面/iframe/Worker |
| `executionContextAuxData` | 额外上下文 | 含 `frameId` |
| `stackTrace` | 解析时的调用栈 | **最关键** — 追溯 eval 等动态来源 |
| `hasSourceURL` | 是否有 `//# sourceURL=` | eval 可借此获得虚拟 URL |
| `isModule` | 是否 ES Module | 区分 ESM / 普通脚本 |
| `sourceMapURL` | Source map 地址 | 原始源码还原 |

`stackTrace` 结构：
```typescript
{
  description?: string;      // "eval" 或 "Function"
  callFrames: [{
    functionName: string;
    scriptId: string;
    url: string;
    lineNumber: number;
    columnNumber: number;
  }],
  parent?: StackTrace;       // 异步父栈
}
```

---

## 3. 验证清单结论

| 任务 | 结论 |
|------|------|
| `eval()` 捕获 | 可以。V8 编译为独立脚本触发事件，`stackTrace` 含调用位置 |
| `new Function()` 捕获 | 可以。机制同 eval |
| `import()` 捕获 | 可以。`url` 为模块实际地址 |
| 动态 `<script>` 捕获 | 可以。外部/inline 均可 |
| Web Worker 捕获 | 可以。Worker 内 eval/import 同样触发 |
| 源码获取 | 应使用 `Debugger.getScriptSource`，全覆盖 |
| 来源信息 | 完整。`url` + `stackTrace` + `executionContextId` + `frameId` |

---

## 4. 结论判定：**最优 — F3 全量支持**

所有动态脚本类型均被 `Debugger.scriptParsed` 捕获，源码可获取，来源可追溯。

**限制说明**：
- eval/new Function 的 `url` 为空，必须依赖 `stackTrace`
- Worker 需额外 attach target
- `stackTrace` 在极端优化场景下可能不完整

---

## 5. 对 F13（调用链追踪）的影响

F3 是 F13 的**正向基础设施支撑**：

| F13 需求 | F3 提供 |
|---------|--------|
| 识别所有可执行 JS | `scriptParsed` 建立 scriptId → 源码映射 |
| 定位动态代码创建者 | `stackTrace` 提供 eval/import 调用位置 |
| 区分执行环境 | `executionContextId` + `frameId` |
| 获取源码设断点 | `Debugger.getScriptSource` |

**建议的 Script Registry 模块**：在 `scriptParsed` 事件触发时维护 `scriptId → {source, url, stackTrace, executionContextId}` 的映射，供 F13 在 `Debugger.pause` 时查询调用链。

---

## 6. 最终结论

| 维度 | 判定 |
|------|------|
| 技术可行性 | 完全可行，全覆盖 |
| 来源追溯 | 完整 |
| 架构适配 | 与 T02 混合架构完全兼容，Side Panel 直接接收无额外延迟 |
| 对 F13 影响 | 正向支撑，Script Registry 是 F13 必需基础设施 |
| **建议** | **立即启动 F3 实现，作为 Phase 1 优先任务** |

---

> 调研结果文件写入被权限拦截。如需保存到 `docs/research/research-results/04-F3-dynamic-js-tracking-result.md`，请授权写入或手动复制上述内容。
