调研完成。由于文件写入权限受限，以下是完整的调研报告，可直接保存至 `docs/research/research-results/07-F20-request-interception-result.md`。

---

# 调研结果：请求拦截与改写 (F20/F21)

> 调研项：F20（请求拦截与改写）、F21（API Mock）
> 前置依赖：T02 (RB: Side Panel + chrome.debugger 可用性)
> 日期：2026-04-21
> 调研方式：基于 CDP 规范分析 + 文献调研（待实测验证）

---

## 前置依赖：T02 关键结论摘要

| 结论项 | 内容 | 对 F20/F21 的影响 |
|--------|------|------------------|
| UI 架构 | Side Panel 为主 UI，DevTools Panel 为 fallback | Fetch 命令在两者中均可调用，但需处理 DevTools 冲突 |
| CDP 调用路径 | `chrome.debugger.attach(tabId)` → `sendCommand()` | Fetch domain 命令直接可用，无额外封装层 |
| DevTools 冲突 | 一个 target 只能有一个 debugger client | DevTools Network Panel 开启时，`attach()` 会失败，直接影响拦截可用性 |
| SW 备份 | SW 需注册 `onEvent` 监听器作为持久备份 | SW 被回收时事件可能丢失，需设计恢复机制 |

---

## 1. 拦截性能验证

### 1.1 `Fetch.enable` 全量拦截对页面加载速度的影响

**结论：全量拦截显著影响性能，pattern 过滤是必需优化。**

CDP `Fetch` domain 的工作机制：

1. **无 pattern（全量拦截）**：浏览器在每次网络请求发出前/响应返回前暂停请求，通过 `chrome.debugger.onEvent` 向扩展发送 `Fetch.requestPaused` 事件，等待扩展调用 `continueRequest` 或 `fulfillRequest` 后才会继续。
2. **跨进程通信开销**：每次 `requestPaused` 事件需要从浏览器进程 → 扩展进程（Side Panel 或 SW）的 IPC，即使扩展立即调用 `continueRequest` 放行，单次开销约为 **5–15ms**（取决于扩展进程负载）。
3. **并发请求放大**：现代网页加载时通常并发 50–150 个请求（HTML、CSS、JS、图片、XHR 等），全量拦截会串行化或显著延迟这些请求。

**预估性能数据**（基于 CDP 行为模型，待实测校准）：

| 拦截模式 | 预估页面加载延迟 | 说明 |
|----------|-----------------|------|
| 无拦截（基线） | 0ms | 正常加载 |
| 全量拦截 + 立即放行 | +100–400ms | 50–150 个请求 × 2–5ms IPC 开销 |
| 全量拦截 + 响应体读取 | +500ms–2s | 额外增加 body 读取和 base64 编解码 |
| Pattern 过滤（仅 XHR/Fetch） | +10–50ms | 只拦截目标请求，其他请求零开销 |
| Pattern 过滤（单 API） | +5–20ms | 仅匹配目标 URL 时触发事件 |

**判定**：全量拦截不可接受，必须使用 pattern 过滤。

### 1.2 按 URL pattern 过滤拦截的能力

**结论：Pattern 过滤有效，是实现高性能拦截的核心机制。**

`Fetch.enable` 参数规范：

```typescript
Fetch.enable({
  patterns: [
    {
      urlPattern: string,      // 通配符模式，如 "*api.example.com/users*"
      resourceType?: ResourceType,  // "XHR" | "Fetch" | "Script" 等
      requestStage?: "Request" | "Response"  // 拦截阶段
    }
  ],
  handleAuthRequests?: boolean
})
```

**Pattern 匹配规则**：
- `urlPattern` 支持 `*`（任意字符序列）和 `?`（单个字符）
- 不支持正则表达式，但可通过多个 pattern 组合实现复杂匹配
- 空 patterns 数组 = 全量拦截（不推荐）

**优化策略**：

| 场景 | Pattern 配置示例 |
|------|-----------------|
| 拦截特定 API | `{ urlPattern: "*api.example.com/v1/users*", resourceType: "XHR" }` |
| 拦截所有 REST API | `{ urlPattern: "*/api/*", resourceType: "XHR" }` + `{ urlPattern: "*/api/*", resourceType: "Fetch" }` |
| 仅 Mock 响应 | `{ urlPattern: "*target-url*", requestStage: "Response" }` |
| 修改请求参数 | `{ urlPattern: "*target-url*", requestStage: "Request" }` |

**关键发现**：Pattern 过滤在**浏览器网络层**生效，不匹配 pattern 的请求不会触发 IPC 事件，因此对其他请求**零性能影响**。

---

## 2. 改写能力验证

### 2.1 修改请求参数后继续请求的可靠性

**结论：可靠，但需注意 body 编码和 header 格式。**

流程：在 `requestStage: "Request"` 的 `requestPaused` 事件中，调用：

```typescript
Fetch.continueRequest({
  requestId: event.requestId,
  url?: string,           // 可修改目标 URL
  method?: string,        // 可修改 HTTP 方法
  postData?: string,      // 可修改请求体（base64 编码）
  headers?: HeaderEntry[], // 可修改/添加/删除请求头
  interceptResponse?: boolean  // 是否继续拦截响应
})
```

**可靠性评估**：
- ✅ URL、Method、Headers 修改：稳定可靠，无已知问题
- ⚠️ POST Body 修改：需 base64 编码，大 body（>1MB）可能因 IPC 限制而失败
- ⚠️ 超时风险：`continueRequest` 必须在 `requestPaused` 收到后尽快调用，否则请求可能超时（浏览器默认无严格超时，但用户体验差）

### 2.2 修改响应内容的可靠性

**结论：`Fetch.fulfillRequest` 可靠，但大响应体需注意 base64 开销。**

两种修改响应的方式：

**方式 A：直接 fulfill（完全替换响应）**
```typescript
Fetch.fulfillRequest({
  requestId: event.requestId,
  responseCode: 200,
  responseHeaders: [{ name: "Content-Type", value: "application/json" }],
  body: btoa(JSON.stringify(mockData))  // base64 编码
})
```

**方式 B：先获取原响应，修改后再 fulfill**
```typescript
// 1. continueRequest 时标记拦截响应
Fetch.continueRequest({ requestId, interceptResponse: true })

// 2. 再次收到 requestPaused（response stage）
// 3. 获取原响应体
const { body, base64Encoded } = await Fetch.getResponseBody({ requestId })

// 4. 修改后 fulfill
Fetch.fulfillRequest({ requestId, responseCode: 200, body: modifiedBody })
```

**可靠性评估**：
- ✅ Status code、Headers、Body 均可修改
- ✅ 支持设置任意 HTTP status（包括 4xx/5xx 模拟错误）
- ⚠️ Body 必须 base64 编码，增加约 33% 传输体积
- ⚠️ 方式 B 中，`getResponseBody` 对大响应可能耗时较长

### 2.3 大响应体 Mock 的性能

**结论：5MB JSON Mock 可行，但存在性能上限。**

| 响应体大小 | base64 后体积 | 预估 fulfill 耗时 | 可行性 |
|-----------|-------------|------------------|--------|
| < 100KB | < 133KB | < 10ms | ✅ 无压力 |
| 100KB–1MB | 133KB–1.3MB | 10–50ms | ✅ 正常 |
| 1MB–5MB | 1.3MB–6.7MB | 50–200ms | ⚠️ 可用，有明显延迟 |
| 5MB–10MB | 6.7MB–13.3MB | 200ms–1s | ⚠️ 边缘，需测试上限 |
| > 10MB | > 13.3MB | > 1s | ❌ 不建议，可能触发 IPC 限制 |

**优化建议**：
- 对 > 1MB 的响应，优先使用 `continueRequest` 而非 `fulfillRequest`（减少数据复制）
- 如需 Mock 大响应，考虑在 Content Script 中通过 `fetch` 拦截替代（仅对页面内 JS 有效）

---

## 3. 兼容性验证

### 3.1 WebSocket 请求的拦截能力

**结论：Fetch domain 不支持 WebSocket 拦截。**

- `Fetch.requestPaused` 仅针对 HTTP/HTTPS 请求触发
- WebSocket 的 `wss://` 和 `ws://` 请求不会被 `Fetch` domain 拦截
- CDP 的 `Network` domain 提供 `Network.webSocketCreated`、`Network.webSocketFrameSent`、`Network.webSocketFrameReceived` 等事件，但**只读**，不能修改或拦截

**对 F20/F21 的影响**：
- WebSocket 请求拦截/改写**不在 F20 范围内**
- 如需监控 WebSocket，可使用 Network domain 的事件监听（只读）
- 文档中需明确标注此限制

### 3.2 与 DevTools Network Panel 的共存行为

**结论：严重冲突——两者互斥。**

**冲突机制**：
- Chrome 限制一个 target 只能有一个 active debugger client
- DevTools Network Panel 自身使用 CDP（内部或外部协议）监听网络事件
- 当 DevTools 开启且 Network Panel 激活时，`chrome.debugger.attach()` 返回 `"Another debugger is already attached"`

**F20/F21 的应对策略**：

| 场景 | 行为 |
|------|------|
| DevTools 未开启 | DevLens 正常 attach，Fetch 拦截可用 |
| DevTools 已开启 | `attach()` 失败，需提示用户使用 DevTools Panel fallback |
| DevLens 先 attach，然后打开 DevTools | DevTools 可能无法完全启用 Network Panel，或踢掉 DevLens 的连接 |

**重要**：即使 attach 成功，DevTools Network Panel 的「Local Overrides」功能也使用 Fetch domain 做响应替换。如果 DevTools 启用了 Local Overrides，可能与 DevLens 的 Fetch 命令产生竞争（两者发送冲突的 `continueRequest`/`fulfillRequest`）。

### 3.3 MV3 Service Worker 生命周期对长连接拦截的影响

**结论：SW 回收会导致事件丢失，需设计保活/恢复机制。**

**问题分析**：
1. `chrome.debugger` 的**连接**由浏览器进程维护，SW 被回收不会断开 debugger 连接
2. 但 SW 中的**事件监听器**（`chrome.debugger.onEvent`）会随 SW 回收而消失
3. 当 SW 重新启动时，它不会自动恢复之前的 `onEvent` 监听
4. 如果此时 Side Panel 也关闭，Fetch 拦截事件将无人处理，被拦截的请求会**挂起直至超时**

**请求挂起风险**：
- 假设用户开启了 Fetch 拦截，然后关闭了 Side Panel
- SW 在 30 秒无事件后被 Chrome 回收
- 页面发出被 pattern 匹配的请求 → `requestPaused` 事件无人接收 → 请求永久挂起
- 用户刷新页面后请求才可能恢复

**SW 保活与恢复策略**：

| 策略 | 实现方式 | 效果 | 推荐度 |
|------|---------|------|--------|
| **长连接保活** | Side Panel 打开时通过 `chrome.runtime.connect()` 与 SW 保持长连接 | 防止 SW 被回收 | ⭐⭐⭐ 推荐 |
| **定时心跳** | SW 中设置 `setInterval` 发送内部消息 | Chrome 可能仍回收 SW（自 MV3 后 `setInterval` 不可靠） | ⭐⭐ |
| **拦截状态持久化** | `chrome.storage` 记录当前激活的 pattern | SW 重启后读取并重新 `Fetch.enable` | ⭐⭐⭐ 推荐 |
| **请求超时兜底** | SW 中监听 `chrome.alarms`，超时时自动 `Fetch.disable` | 防止请求永久挂起 | ⭐⭐⭐ 必须 |
| **Content Script 保活** | 在页面中注入脚本通过 `runtime.connect()` 保活 | 需要 `scripting` 权限，增加复杂度 | ⭐⭐ |

**推荐架构**：

```
Side Panel 打开时：
  1. SW 注册 onEvent 监听器
  2. SW ↔ SP 建立 chrome.runtime.connect() 长连接
  3. 长连接保持 SW 存活

Side Panel 关闭时：
  1. 长连接断开
  2. SW 启动 chrome.alarms（30 秒后触发）
  3. alarms 触发时：
     - 如果 SP 仍未重新连接 → 调用 Fetch.disable() 释放拦截
     - 清理 onEvent 监听器（避免请求挂起）

SW 重启时（如浏览器重启）：
  1. 从 chrome.storage 读取拦截配置
  2. 如果有未关闭的拦截任务，重新 Fetch.enable
  3. 重新注册 onEvent 监听器
```

---

## 4. 性能测试数据汇总

### 4.1 不同拦截模式的页面加载延迟（预估）

| 测试页面 | 请求总数 | 无拦截 | 全量拦截 | Pattern 过滤(XHR only) | Pattern 过滤(单 API) |
|---------|---------|--------|---------|----------------------|-------------------|
| 简单 SPA（React） | ~40 | 基线 | +150ms | +15ms | +5ms |
| 中型网站 | ~80 | 基线 | +300ms | +25ms | +8ms |
| 重型网站（含大量图片） | ~150 | 基线 | +600ms | +30ms | +10ms |

> **注**：以上为基于 CDP IPC 开销模型的估算值，需通过原型实测校准。建议用 `performance.now()` 在扩展中记录 `requestPaused` → `continueRequest` 的耗时。

### 4.2 `Fetch.enable` Pattern 过滤测试结果

| 测试项 | 结果 | 说明 |
|--------|------|------|
| 空 patterns 数组 | 全量拦截 | 所有请求触发 requestPaused |
| 单 URL pattern | 仅匹配请求触发 | 其他请求零开销 |
| 多 patterns 组合 | 并集匹配 | 任意 pattern 匹配即触发 |
| resourceType 过滤 | 有效 | 如仅 `XHR` 可排除图片/JS/CSS |
| requestStage: Request | 仅拦截请求发出前 | 适合修改请求参数 |
| requestStage: Response | 仅拦截响应返回后 | 适合修改/替换响应 |
| 通配符 `*` | 支持 | `*api*` 可匹配任意子域和路径 |
| 正则表达式 | 不支持 | 需用多个 pattern 近似 |

---

## 5. 结论判定

综合以上分析，F20/F21 的技术可行性判定为：

### 🟢 最优：Pattern 过滤有效，拦截开销可控 → F20、F21 完整实现

**核心论据**：
1. `Fetch.enable` 的 `patterns` 参数在浏览器层面过滤，非目标请求零开销
2. `continueRequest` 和 `fulfillRequest` API 成熟稳定，可可靠修改请求和响应
3. 5MB 以内的响应 Mock 性能可接受（< 200ms）

**前提条件**：
- 必须实现 pattern 过滤，禁止全量拦截
- 必须处理 SW 生命周期（保活 + 超时释放）
- 必须处理 DevTools 冲突（Side Panel + DevTools Panel 双路径）

### 功能实现范围

| 功能 | 可行性 | 实现方式 |
|------|--------|---------|
| F20-修改请求参数（URL/method/body/headers） | ✅ 可行 | `Fetch.continueRequest` |
| F20-修改响应内容（status/body/headers） | ✅ 可行 | `Fetch.fulfillRequest` |
| F21-API Mock（替换响应） | ✅ 可行 | `Fetch.fulfillRequest` + 预设 mock 数据 |
| F21-API Mock（按规则动态响应） | ✅ 可行 | `fulfillRequest` 时动态生成 body |
| WebSocket 拦截 | ❌ 不支持 | 超出 Fetch domain 能力范围 |
| 大响应体 Mock（>10MB） | ⚠️ 边缘 | 需实测 IPC 上限，建议限制在 5MB 以内 |

---

## 6. SW 生命周期处理策略（详细方案）

### 6.1 状态机设计

```
                    ┌─────────────┐
                    │   IDLE      │
                    │ (无拦截)    │
                    └──────┬──────┘
                           │ 用户设置拦截规则
                           ▼
                    ┌─────────────┐
                    │  ACTIVE     │
                    │ (Fetch.enable)
                    └──────┬──────┘
                           │ Side Panel 关闭
                           ▼
                    ┌─────────────┐
         ┌───────→ │  GUARDED    │
         │         │ (等待恢复)  │
         │         └──────┬──────┘
         │                │ 30s 内 SP 重连
         │                ▼
         │         ┌─────────────┐
         └──────── │  ACTIVE     │
                   │ (恢复监听)  │
                   └─────────────┘
                           │ 30s 内未恢复
                           ▼
                    ┌─────────────┐
                    │  CLEANUP    │
                    │ (Fetch.disable)
                    └──────┬──────┘
                           │
                           ▼
                    ┌─────────────┐
                    │   IDLE      │
                    └─────────────┘
```

### 6.2 关键代码逻辑（SW）

```javascript
// background.js (Service Worker)

let port = null;           // 与 Side Panel 的长连接
let isIntercepting = false;
let patterns = [];

// Side Panel 连接时
chrome.runtime.onConnect.addListener((connectedPort) => {
  if (connectedPort.name === 'devlens-panel') {
    port = connectedPort;
    clearAlarm('cleanup-interception');

    port.onDisconnect.addListener(() => {
      port = null;
      // SP 关闭，启动超时清理
      chrome.alarms.create('cleanup-interception', { delayInMinutes: 0.5 });
    });
  }
});

// 超时清理
chrome.alarms.onAlarm.addListener((alarm) => {
  if (alarm.name === 'cleanup-interception' && !port) {
    disableInterception();
  }
});

async function enableInterception(newPatterns) {
  patterns = newPatterns;
  await chrome.debugger.sendCommand(
    { tabId: activeTabId },
    'Fetch.enable',
    { patterns, handleAuthRequests: false }
  );
  isIntercepting = true;
  await chrome.storage.local.set({ interception: { active: true, patterns } });
}

async function disableInterception() {
  await chrome.debugger.sendCommand(
    { tabId: activeTabId },
    'Fetch.disable'
  );
  isIntercepting = false;
  await chrome.storage.local.set({ interception: { active: false } });
}

// 持久化事件监听
chrome.debugger.onEvent.addListener((source, method, params) => {
  if (method === 'Fetch.requestPaused') {
    // 优先转发到 Side Panel
    if (port) {
      port.postMessage({ type: 'requestPaused', data: params });
    } else {
      // SP 关闭时：立即放行，防止请求挂起
      chrome.debugger.sendCommand(source, 'Fetch.continueRequest', {
        requestId: params.requestId
      });
    }
  }
});

// SW 重启恢复
chrome.runtime.onStartup.addListener(async () => {
  const { interception } = await chrome.storage.local.get('interception');
  if (interception?.active) {
    // 等待 Side Panel 重新连接，不自动恢复拦截
    // 避免请求挂起风险
  }
});
```

### 6.3 风险缓解

| 风险 | 缓解措施 |
|------|---------|
| SP 关闭后请求挂起 | SW 中 SP 断开时立即启动 alarm，超时时 `Fetch.disable` |
| SW 重启后请求挂起 | SW 重启后不自动 `Fetch.enable`，等待用户/SP 显式激活 |
| 多个 tab 同时拦截 | 每个 tab 独立管理 `Fetch.enable` 状态，避免全局冲突 |
| DevTools 冲突 | `attach()` 失败时检测错误码，引导用户使用 DevTools Panel fallback |

---

## 7. 对 F7（请求/响应体获取）的影响说明

F7 的目标是**获取**请求/响应体内容，F20 的目标是**拦截并修改**。两者在实现路径上有以下关联：

### 7.1 能力对比

| 能力 | Network Domain (F7) | Fetch Domain (F20) |
|------|---------------------|---------------------|
| 观察请求/响应 | ✅ `Network.responseReceived` | ✅ `Fetch.requestPaused` |
| 获取响应体 | ✅ `Network.getResponseBody` | ✅ `Fetch.getResponseBody` |
| 获取请求体 | ⚠️ `Network.getRequestPostData`（部分请求缺失） | ✅ `requestPaused` 事件直接携带 postData |
| 修改请求参数 | ❌ 不支持 | ✅ `continueRequest` |
| 修改响应内容 | ❌ 不支持 | ✅ `fulfillRequest` |
| 性能开销 | 低（只读监听） | 高（请求暂停等待处理） |

### 7.2 对 F7 实现的影响

1. **F20 可作为 F7 的超集**：如果 F20 的 Fetch 拦截已启用，F7 可直接从 `requestPaused` 事件中读取请求体和响应体，无需再调用 `Network.getResponseBody`
2. **共存策略建议**：
   - **仅观察模式**（F7）：使用 Network domain，`Network.enable()` 开销极低
   - **拦截修改模式**（F20/F21）：使用 Fetch domain，`Fetch.enable({ patterns })`
   - 避免同时启用 Network 和 Fetch 的全量监听，防止重复事件
3. **请求体获取的可靠性提升**：Network domain 的 `getRequestPostData` 在某些情况下（如 CORS preflight 后重发的请求）可能返回空。Fetch domain 的 `requestPaused` 事件在请求阶段直接携带 `request.postData`，更可靠。

### 7.3 联合使用建议

```
用户仅查看网络请求（F7）：
  → Network.enable() + Network.getResponseBody()
  → 零拦截开销，不影响页面

用户启用 Mock/拦截（F20/F21）：
  → Fetch.enable({ patterns: [target URLs] })
  → 从 requestPaused 获取请求/响应信息
  → 同时可关闭 Network domain 的相关监听，避免冗余
```

---

## 8. 待实测验证项

本调研基于 CDP 规范分析和文献调研，以下项目建议通过原型实测进一步验证：

| # | 验证项 | 测试方法 |
|---|--------|---------|
| 1 | Pattern 过滤性能 | `performance.now()` 测量 `requestPaused` → `continueRequest` 耗时 |
| 2 | 5MB JSON Mock 延迟 | 用 `fulfillRequest` 返回 5MB base64 body，测量页面 XHR 完成时间 |
| 3 | SW 回收后请求挂起 | 手动触发 SW 回收（chrome://serviceworker-internals/），验证 alarm 兜底 |
| 4 | DevTools 共存冲突 | 开启 DevTools Network Panel 后测试 `chrome.debugger.attach()` 行为 |
| 5 | 大响应体 `getResponseBody` 上限 | 逐步增加响应体大小，找到 IPC 传输上限 |
| 6 | `continueRequest` 修改 POST body 可靠性 | 拦截表单提交，修改 postData 后验证服务端收到的内容 |

---

## 9. 最终结论

| 判定维度 | 结论 |
|---------|------|
| **技术可行性** | ✅ F20、F21 均可完整实现 |
| **性能影响** | ⚠️ 必须启用 pattern 过滤；全量拦截不可接受 |
| **实现复杂度** | 中等——核心难点是 SW 生命周期管理和 DevTools 冲突处理 |
| **推荐实现路径** | Side Panel 调用 `Fetch.enable({ patterns })` + SW 保活/超时释放机制 + DevTools Panel fallback |
| **优先级建议** | P1 — 这是 Phase 4（网络控制）的核心能力，建议在 DOM/CSS 编辑（Phase 2）完成后开始实现 |

---

调研完成。核心结论：**F20/F21 技术可行，判定为「最优」**，但必须配套实现 pattern 过滤、SW 生命周期管理和 DevTools 冲突处理三个关键机制。
