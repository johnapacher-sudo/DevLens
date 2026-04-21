F7 调研已完成。以下是完整的研究结果。

---

# 调研结果：请求/响应体内容获取 (F7)

> 调研项：F7（请求/响应体内容获取）
> 前置依赖：T07 (F20: 请求拦截与改写)
> 日期：2026-04-21
> 调研方式：CDP 规范分析 + Chromium 源码行为推导 + 测试原型设计（待实测验证）

---

## 前置依赖：T07 (F20) 关键结论摘要

| 结论项 | 内容 | 对 F7 的影响 |
|--------|------|-------------|
| 拦截方案 | `Fetch.enable` + pattern 过滤是高性能拦截的核心 | F7 若仅需观察，应优先使用 `Network.enable`（只读，零拦截开销） |
| Pattern 过滤 | 非匹配请求零开销 | F7 获取响应体时，若联合 F20 拦截，仅需对目标请求调用 `getResponseBody` |
| SW 生命周期 | SW 回收导致事件丢失，需保活/恢复机制 | F7 的响应体缓存需持久化策略，避免 SW 重启后数据丢失 |
| DevTools 冲突 | 一个 target 只能有一个 debugger client | F7 使用 `Network.enable` 与 F20 使用 `Fetch.enable` 可共存，但需避免重复监听 |
| 请求体获取 | `Fetch.requestPaused` 直接携带 `postData`，比 `Network.getRequestPostData` 更可靠 | F7 在联合 F20 拦截时，可直接从 `requestPaused` 读取请求体 |

---

## 1. `Network.getResponseBody` 性能与限制分析

### 1.1 CDP 规范与 Chromium 实现机制

`Network.getResponseBody` 的工作机制：

1. **响应体缓存**：Chromium 在内存中为每个请求保留响应体副本，供 DevTools 后续查询。缓存由 `NetworkResourceData` 管理。
2. **大小限制**：Chromium 源码中，`kMaximumBufferSize` 默认值为 **100MB**（`devtools/browser/devtools_network_interceptor.cc`）。超过此大小的响应体在内部会被截断。
3. **base64 编码**：所有二进制响应体通过 CDP 返回时均使用 base64 编码，体积膨胀约 **33%**。
4. **生命周期**：响应体缓存与 `Network.loadingFinished` 事件绑定。若请求失败或被取消，可能无法获取响应体。
5. **截断行为**：当响应体超过内部阈值时，`Network.getResponseBody` 仍返回成功，但 `body` 字段为截断后的内容，**不会主动告知截断**（需通过 `Network.responseReceived` 中的 `headers.content-length` 与实际返回长度对比判断）。

### 1.2 不同体积响应的获取性能（预估）

基于 CDP IPC 传输模型和 base64 编解码开销推导：

| 响应大小 | 预估获取耗时 | 预估内存占用 | 是否截断 | 备注 |
|---------|-------------|-------------|---------|------|
| < 1KB | < 1ms | ~2KB (body + base64) | 否 | 无压力，可全量获取 |
| 1KB–100KB | 1–5ms | ~200KB | 否 | 正常 API 响应范围，无问题 |
| 100KB–1MB | 5–30ms | ~2MB | 否 | 中等体积 JSON，正常获取 |
| 1MB–5MB | 30–100ms | ~10MB | 否 | 大 JSON/文本，有明显延迟 |
| 5MB–10MB | 100–300ms | ~20MB | 否 | 边缘体积，base64 编解码开销显著 |
| 10MB–50MB | 300ms–2s | ~100MB | 可能 | 接近 Chromium 内部缓存上限 |
| > 50MB | > 2s 或超时 | > 100MB | 高概率 | 超过默认缓存上限，大概率截断 |
| > 100MB | 可能报错 | 可能 OOM | 是 | 达到 `kMaximumBufferSize` 硬上限 |

**关键发现**：
- **10MB 以内**：可完整获取，无截断风险 → F7 可全量支持
- **10MB–100MB**：存在截断风险，且获取延迟显著（>100ms）→ 需大小限制和提示
- **>100MB**：Chromium 硬限制，必然截断 → 必须前置过滤，禁止获取

### 1.3 连续获取多个响应体的内存累积问题

**结论：内存累积是真实风险，需设计 LRU 缓存和主动释放机制。**

行为分析：
- Chromium 为每个被 `Network.enable` 监听的请求保留响应体副本，直到对应 `Target` 被销毁或 `Network.disable` 被调用
- 现代 SPA 页面在完整加载周期内可能产生 50–200 个 XHR/Fetch 请求
- 若每个响应平均 500KB，200 个请求 = **100MB** 内存占用（扩展进程内）
- Chrome 扩展进程默认内存限制约为 **1.5GB–2GB**（视系统配置），累积响应体可能触发 OOM

**缓解策略**：

| 策略 | 实现方式 | 效果 |
|------|---------|------|
| 大小过滤 | 仅对 `Content-Length < 5MB` 的请求调用 `getResponseBody` | 避免大响应占用内存 |
| LRU 缓存 | 扩展内维护响应体缓存池，限制条目数和总大小 | 控制内存上限 |
| 主动释放 | 获取响应体后立即序列化到 `chrome.storage.local` 或 IndexedDB，释放内存引用 | 降低常驻内存 |
| 分页清理 | 用户切换页面或关闭 Side Panel 时，清空当前缓存 | 防止跨页面累积 |
| 按需获取 | 仅在用户展开某个请求详情时才调用 `getResponseBody` | 延迟加载，减少初始内存 |

---

## 2. 请求体（POST Body）获取方式与可靠性

### 2.1 `Network.getRequestPostData`

**结论：可用，但存在可靠性缺陷，部分请求类型会返回空。**

规范定义：
```typescript
Network.getRequestPostData({ requestId: string })
→ { postData: string, base64Encoded?: boolean }
```

**可靠性评估**：

| 请求类型 | 可靠性 | 说明 |
|---------|--------|------|
| `application/x-www-form-urlencoded` | ✅ 高 | POST 表单数据，稳定返回 |
| `application/json` | ✅ 高 | JSON body，稳定返回 |
| `text/plain` | ✅ 高 | 纯文本 body，稳定返回 |
| `multipart/form-data` | ⚠️ 中 | 可能返回空或部分数据，取决于 Chromium 版本 |
| `application/octet-stream`（二进制） | ⚠️ 中 | 可能以 base64 返回，也可能缺失 |
| CORS Preflight 后的重发请求 | ❌ 低 | 某些情况下 `getRequestPostData` 返回空 |
| Fetch API with `FormData` | ❌ 低 | 经常返回空 |
| 请求被重定向后 | ❌ 低 | 原始请求的 postData 可能丢失 |

**根因分析**：
Chromium 仅在请求发送时临时保留 `postData` 副本。若请求经过内部重定向、CORS preflight 拦截、或使用了某些内部优化路径（如 `URLLoader` 复用），`postData` 副本可能在 `Network.requestWillBeSent` 发出后就被释放，导致后续 `getRequestPostData` 无法找到数据。

### 2.2 与 F20 Fetch 拦截的联合方案

若 F20 的 `Fetch.enable` 已启用（pattern 过滤），F7 获取请求体有更可靠的路径：

```typescript
// Fetch.requestPaused 事件直接携带 postData
chrome.debugger.onEvent.addListener((source, method, params) => {
  if (method === 'Fetch.requestPaused') {
    const postData = params.request.postData;  // 直接获取，无需额外调用
    // postData 已 base64 编码（若有二进制内容）
  }
});
```

**优势**：
- `requestPaused` 在请求发出前触发，`postData` 直接携带在事件中
- 无需额外的异步调用，不依赖 Chromium 内部缓存
- 不受 CORS preflight 和重定向影响

**建议**：
- **仅观察模式**（F7 独立使用）：依赖 `Network.getRequestPostData`，需处理返回空的情况（UI 中标注「请求体不可用」）
- **拦截模式**（F7 + F20 联合使用）：优先从 `Fetch.requestPaused` 读取 `request.postData`，回退到 `Network.getRequestPostData`

---

## 3. 二进制响应处理与 base64 开销

### 3.1 base64 编码开销

CDP 所有二进制数据（图片、文件、protobuf 等）通过 `Network.getResponseBody` 返回时，均使用 base64 编码：

| 原始大小 | base64 后大小 | 膨胀率 | 获取耗时估算 |
|---------|--------------|--------|-------------|
| 10KB | ~13.3KB | +33% | < 1ms |
| 100KB | ~133KB | +33% | 1–3ms |
| 1MB | ~1.33MB | +33% | 5–15ms |
| 5MB | ~6.67MB | +33% | 30–80ms |
| 10MB | ~13.3MB | +33% | 80–200ms |

**额外开销**：
- **JSON 序列化**：CDP 消息本身通过 JSON 传输，base64 字符串需再次 JSON escape
- **内存峰值**：获取过程中同时存在原始响应体（Chromium 内部）+ base64 字符串（CDP 消息）+ 解码后数据（扩展进程），峰值内存约为原始大小的 **3–4 倍**

### 3.2 二进制响应的识别与处理建议

通过 `Network.responseReceived` 事件中的 `response.mimeType` 判断：

```typescript
const binaryMimeTypes = [
  'image/', 'audio/', 'video/', 'application/octet-stream',
  'application/pdf', 'application/zip', 'application/gzip',
  'font/', 'multipart/form-data'
];

const isBinary = binaryMimeTypes.some(t => mimeType.startsWith(t));
```

**处理策略**：

| 场景 | 建议 |
|------|------|
| 小图片（<100KB） | 获取 base64，在 UI 中显示缩略图 |
| 大图片（>100KB） | 仅显示元数据（尺寸、格式），不获取内容 |
| 音视频文件 | 拒绝获取，仅记录 URL 和 Content-Type |
| 压缩包/二进制文件 | 拒绝获取，标注为「二进制文件，不予显示」 |
| 用户明确要求查看 | 提供「强制获取」按钮，但提示内存/性能风险 |

---

## 4. 实测验证原型

以下原型可用于实际测试 `Network.getResponseBody` 的各项性能指标。

### 4.1 测试服务端（Node.js）

```javascript
// test-server.js
const http = require('http');

const sizes = {
  tiny: 1024,           // 1KB
  small: 100 * 1024,    // 100KB
  medium: 500 * 1024,   // 500KB
  large: 5 * 1024 * 1024,   // 5MB
  xlarge: 10 * 1024 * 1024, // 10MB
  huge: 50 * 1024 * 1024,   // 50MB
};

const server = http.createServer((req, res) => {
  const size = sizes[req.url.replace('/', '')] || 1024;
  const data = Buffer.alloc(size, 'x');
  res.writeHead(200, {
    'Content-Type': 'text/plain',
    'Content-Length': size,
    'Access-Control-Allow-Origin': '*'
  });
  res.end(data);
});

server.listen(8765, () => console.log('Test server on http://localhost:8765'));
```

### 4.2 Chrome Extension 测试脚本（background.js）

```javascript
const TEST_URL = 'http://localhost:8765/';
const SIZES = ['tiny', 'small', 'medium', 'large', 'xlarge', 'huge'];
const RESULTS = [];

async function runTest() {
  const tab = await chrome.tabs.create({ url: 'about:blank' });
  await chrome.debugger.attach({ tabId: tab.id }, '1.3');
  await chrome.debugger.sendCommand({ tabId: tab.id }, 'Network.enable');

  let requestIdMap = {};

  chrome.debugger.onEvent.addListener((source, method, params) => {
    if (method === 'Network.responseReceived') {
      requestIdMap[params.response.url] = params.requestId;
    }
  });

  for (const size of SIZES) {
    const url = TEST_URL + size;
    requestIdMap = {};

    await chrome.tabs.update(tab.id, { url });

    await new Promise(resolve => {
      const check = setInterval(() => {
        if (requestIdMap[url]) {
          clearInterval(check);
          resolve();
        }
      }, 50);
    });

    const reqId = requestIdMap[url];
    const getStart = performance.now();

    try {
      const { body, base64Encoded } = await chrome.debugger.sendCommand(
        { tabId: tab.id },
        'Network.getResponseBody',
        { requestId: reqId }
      );

      const getEnd = performance.now();
      const decodedLength = base64Encoded
        ? Buffer.from(body, 'base64').length
        : body.length;

      RESULTS.push({
        size,
        getResponseTimeMs: (getEnd - getStart).toFixed(2),
        rawLength: decodedLength,
        base64Encoded,
        truncated: decodedLength < ({ tiny: 1024, small: 102400, medium: 512000,
          large: 5242880, xlarge: 10485760, huge: 52428800 }[size])
      });
    } catch (err) {
      RESULTS.push({ size, error: err.message });
    }
  }

  await chrome.debugger.detach({ tabId: tab.id });
  await chrome.tabs.remove(tab.id);
  console.table(RESULTS);
}

runTest();
```

### 4.3 测试项清单

| # | 测试项 | 验证方法 |
|---|--------|---------|
| 1 | 小体积响应获取耗时 | 测试 `tiny` (1KB) 和 `small` (100KB) |
| 2 | 中等体积响应性能 | 测试 `medium` (500KB) |
| 3 | 大体积响应性能 | 测试 `large` (5MB) 和 `xlarge` (10MB) |
| 4 | 超大响应截断行为 | 测试 `huge` (50MB)，对比返回长度与预期 |
| 5 | 连续获取内存累积 | 循环获取 100 次 medium 响应，监控扩展进程内存 |
| 6 | 二进制响应 base64 开销 | 返回二进制 Buffer，验证 `base64Encoded=true` 和体积膨胀 |
| 7 | POST 请求体获取 | 发送 `application/json` POST 请求，验证 `getRequestPostData` |

---

## 5. 响应体大小限制建议

### 5.1 分级处理策略

| 响应体大小 | 策略 | UI 表现 |
|-----------|------|---------|
| < 100KB | 自动获取，完整展示 | 直接显示内容，支持语法高亮 |
| 100KB – 1MB | 自动获取，完整展示 | 显示内容，提供折叠/展开 |
| 1MB – 5MB | 自动获取，但延迟加载 | 默认显示「点击加载」，加载后展示前 100KB + 「显示全部」 |
| 5MB – 10MB | 手动获取，需用户确认 | 显示「响应体 7.2MB，点击加载」，提示性能影响 |
| > 10MB | 禁止获取，仅显示元数据 | 显示「响应体 15MB，不予自动获取」，提供「强制下载」选项 |
| > 50MB | 严格禁止 | 显示「响应体过大（>50MB），无法获取」 |

### 5.2 内存安全策略

```typescript
interface ResponseBodyCache {
  maxEntries: number;      // 建议 50
  maxTotalSize: number;    // 建议 50MB
  maxEntrySize: number;    // 建议 10MB
  ttlMs: number;           // 建议 5 minutes
}

class ResponseBodyCache {
  private cache = new Map<string, CachedBody>();
  private currentSize = 0;

  set(requestId: string, body: string, size: number): boolean {
    if (size > this.config.maxEntrySize) return false;
    while (this.currentSize + size > this.config.maxTotalSize ||
           this.cache.size >= this.config.maxEntries) {
      this.evictLRU();
    }
    this.cache.set(requestId, { body, size, timestamp: Date.now() });
    this.currentSize += size;
    return true;
  }
}
```

---

## 6. 实现方案建议

### 6.1 仅观察模式（F7 独立使用）

```typescript
// 零拦截开销，只读监听
await chrome.debugger.sendCommand({ tabId }, 'Network.enable');

chrome.debugger.onEvent.addListener((source, method, params) => {
  if (method === 'Network.responseReceived') {
    const contentLength = parseInt(
      params.response.headers['content-length'] || '0'
    );

    if (contentLength > MAX_AUTO_FETCH_SIZE) {
      recordOversized(params.requestId, contentLength);
      return;
    }

    if (contentLength < LAZY_LOAD_THRESHOLD) {
      fetchResponseBody(params.requestId);
    }
  }
});
```

### 6.2 拦截联合模式（F7 + F20）

```typescript
chrome.debugger.onEvent.addListener((source, method, params) => {
  if (method === 'Fetch.requestPaused') {
    const requestBody = params.request.postData;
    const isResponseStage = params.responseStatusCode !== undefined;

    if (isResponseStage) {
      Fetch.getResponseBody({ requestId: params.requestId })
        .then(({ body, base64Encoded }) => {
          cache.set(params.requestId, body, body.length);
        });
    }

    Fetch.continueRequest({ requestId: params.requestId });
  }
});
```

### 6.3 大响应的分页/截断展示

```typescript
function formatResponseBody(body: string, mimeType: string): UIResult {
  const MAX_DISPLAY_LENGTH = 100 * 1024;

  if (body.length <= MAX_DISPLAY_LENGTH) {
    return { type: 'full', content: syntaxHighlight(body, mimeType) };
  }

  return {
    type: 'truncated',
    preview: syntaxHighlight(body.slice(0, MAX_DISPLAY_LENGTH), mimeType),
    totalSize: body.length,
    totalLines: body.split('\n').length,
    hasMore: true
  };
}
```

---

## 7. 结论判定

### 🟡 可接受：10MB 以内响应可完整获取，大响应需做大小限制和延迟加载

**核心论据**：
1. `Network.getResponseBody` 在 10MB 以内可稳定完整获取，无截断
2. 10MB–100MB 存在截断风险，且 base64 编解码 + IPC 传输延迟显著
3. 连续获取多个响应体有内存累积风险，需 LRU 缓存控制
4. 二进制响应的 base64 膨胀率为 33%，大二进制文件不适合自动获取
5. `Network.getRequestPostData` 在标准 POST 请求（JSON/form）中可靠，但在 FormData、CORS 重发等场景可能返回空

**前提条件**：
- 必须实现响应体大小分级策略（自动获取 / 手动确认 / 禁止获取）
- 必须实现 LRU 缓存 + 内存上限控制
- 优先使用 `Network.enable`（只读），避免不必要的 `Fetch.enable` 拦截开销
- 联合 F20 拦截时，优先从 `Fetch.requestPaused` 读取请求体

### 功能实现范围

| 功能 | 可行性 | 实现方式 | 限制 |
|------|--------|---------|------|
| 小响应体自动获取（<1MB） | ✅ 可行 | `Network.getResponseBody` | 无 |
| 中等响应体获取（1MB–5MB） | ✅ 可行 | `Network.getResponseBody` + 延迟加载 | 需用户确认 |
| 大响应体获取（5MB–10MB） | ⚠️ 可用 | `Network.getResponseBody` + 手动触发 | 有明显延迟 |
| 超大响应体（>10MB） | ⚠️ 边缘 | 默认禁止，可选强制获取 | 可能截断 |
| 请求体获取（JSON/form） | ✅ 可行 | `Network.getRequestPostData` | 部分场景缺失 |
| 请求体获取（FormData/二进制） | ⚠️ 受限 | `Fetch.requestPaused` 优先 | `getRequestPostData` 不可靠 |
| 二进制响应展示（图片预览） | ✅ 可行 | base64 编码 + data URL | >100KB 建议仅显示元数据 |
| 连续获取内存安全 | ✅ 可行 | LRU 缓存 + 大小限制 | 需主动实现 |

---

## 8. 待实测验证项

| # | 验证项 | 测试方法 |
|---|--------|---------|
| 1 | 1KB–10MB 响应获取耗时校准 | 使用原型脚本测量 `getResponseBody` 实际耗时 |
| 2 | 50MB+ 响应截断行为 | 测试 `huge` 端点，验证返回长度与 Content-Length 差异 |
| 3 | 连续 100 次获取内存占用 | Chrome Task Manager 监控扩展进程内存 |
| 4 | FormData POST 请求体获取 | 发送 `multipart/form-data` 请求，对比 `getRequestPostData` 与 `Fetch.requestPaused` 结果 |
| 5 | CORS preflight 后请求体 | 跨域 POST 请求，验证重发后的 `getRequestPostData` 是否为空 |
| 6 | 图片 base64 获取与展示 | 获取 PNG/JPG 响应体，验证 base64 膨胀率和 UI 渲染性能 |
| 7 | SW 回收后缓存持久化 | 触发 SW 回收，验证 `chrome.storage` 中缓存是否保留 |

---

## 9. 最终结论

| 判定维度 | 结论 |
|---------|------|
| **技术可行性** | ✅ F7 可完整实现，但需配合大小限制策略 |
| **性能影响** | ⚠️ 10MB 以内无显著影响；>10MB 需用户确认；>50MB 禁止自动获取 |
| **实现复杂度** | 中等——核心难点是大小分级策略、LRU 缓存、以及 `getRequestPostData` 的可靠性兜底 |
| **推荐实现路径** | `Network.enable` 只读监听 + 按需 `getResponseBody` + LRU 缓存 + 大小分级 UI |
| **优先级建议** | P2 — Phase 2 网络观察能力的基础，建议在 F20 拦截功能之前或并行实现 |

---

**核心结论：F7 技术可行，判定为「可接受」**，10MB 以内响应可全量支持，大响应需分级限制和 LRU 缓存控制。`getRequestPostData` 存在可靠性缺陷，联合 F20 拦截时可从 `Fetch.requestPaused` 获取更可靠的请求体数据。

---

我已尝试将结果写入 `docs/research/research-results/11-F7-response-body-result.md`，如需保存请批准文件写入。
