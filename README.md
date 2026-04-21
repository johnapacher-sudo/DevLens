# DevLens

<!-- README-I18N:START -->

**English** | [中文](./README.zh.md)

<!-- README-I18N:END -->

**AI-powered Chrome extension that inspects, analyzes, and modifies web pages in real-time — like DevTools with a brain.**

DevLens gives you full programmatic access to a web page's resources — HTML, CSS, JavaScript, network requests — and connects them to an AI that can understand, navigate, and modify anything on the page through natural language. It is everything you do in Chrome DevTools, but driven by AI instead of manual clicking.

## Features

- **Source Code Understanding** — Recover original source via source maps, or fall back to AST-based de-minification. Navigate large bundled files with intelligent chunking and semantic search.
- **Framework Detection** — Automatically detect React, Vue, Angular, and Svelte at runtime. Traverse component trees, inspect props/state, and trace from a DOM element to the component that owns it.
- **Event Handler Tracing** — Select any element and instantly see every event listener attached to it, the handler source, and the original file location via CDP `DOMDebugger.getEventListeners`.
- **Network Interception** — Capture, inspect, and modify HTTP requests and responses in flight using the CDP `Fetch` domain. Mock API responses, inject headers, or simulate error states.
- **Live DOM & CSS Editing** — Describe changes in natural language and let AI generate and apply DOM mutations or CSS overrides. All modifications are snapshot-backed and instantly reversible.
- **AI-Driven Analysis** — Ask open-ended questions like *"How does the login flow work?"* or *"Why does this button not respond to clicks?"* and get answers grounded in the actual running code.

## How It Works

DevLens is structured in three layers:

```mermaid
graph LR
    subgraph collection [Resource Collection]
        HTML[HTML / DOM]
        CSS[Stylesheets]
        JS[JS Sources]
        Net[Network]
        Runtime[Runtime State]
    end

    subgraph ai [AI Processing]
        Context[Context Builder]
        LLM[LLM Router]
        Planner[Action Planner]
    end

    subgraph execution [Action Execution]
        DOMmod[DOM Modifier]
        CSSmod[CSS Modifier]
        JSinject[JS Injector]
        NetMod[Request Modifier]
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

1. **Resource Collection** — Content Scripts and the Chrome DevTools Protocol gather page resources: DOM tree, stylesheets, JS sources (with source map resolution), network traffic, and runtime state.
2. **AI Processing** — A context builder assembles only the relevant slices of page data (using AST indexing and semantic search), then routes them to an LLM for analysis or action planning.
3. **Action Execution** — The AI's plan is translated into concrete browser operations: DOM mutations, CSS overrides, JS injection, or request modification — all snapshot-backed for instant rollback.

## Use Cases

### Locate and understand JS logic

> *"Find the function that handles form submission on this page and explain what validation it performs."*

DevLens traces from the submit button's event listeners through source maps to the original handler code, then sends the relevant snippet to the AI for explanation.

### Modify page state on the fly

> *"Hide the paywall overlay and re-enable scrolling."*

The AI identifies the overlay element and scroll-lock styles, generates the minimal DOM/CSS changes, previews them, and applies on confirmation.

### Intercept and mock API responses

> *"Make the /api/user endpoint return a premium user so I can test the premium UI."*

DevLens sets up a CDP Fetch intercept, catches the matching request, and returns a modified response body — no proxy server needed.

### Debug framework components

> *"Show me the React state of the currently selected component and explain why it re-renders."*

DevLens reads the React fiber tree for the selected element, extracts props, state, and hooks, then asks the AI to analyze re-render triggers.

## Technical Capabilities

DevLens operates within the Chrome Extension sandbox, powered by CDP (Chrome DevTools Protocol). Here is what falls inside and outside its reach:

| | Capability | Mechanism |
|---|---|---|
| **Can do** | Full DOM/CSS read & write | Content Script |
| | Execute arbitrary JS in page context | `chrome.scripting` with `world: 'MAIN'` |
| | Read all JS source files | CDP `Debugger.getScriptSource` |
| | Intercept & modify requests/responses | CDP `Fetch` domain |
| | Set breakpoints, step through code | CDP `Debugger` domain |
| | Access cookies, localStorage, IndexedDB | CDP `Storage` / `Network` domains |
| | Capture screenshots | CDP `Page.captureScreenshot` |
| | Profile performance & memory | CDP `Performance` / `HeapProfiler` |
| **Cannot do** | Access `chrome://` internal pages | Browser security policy |
| | Bypass CORS for page-level JS | Same-origin policy enforced by browser |
| | Persist changes across page reload | Modifications are runtime-only (re-injection can simulate persistence) |
| | Inspect other extensions | Extension isolation |
| | Access system processes outside the browser | Browser sandbox |

## Comparison

| | DevLens | Chrome DevTools MCP | Claude Browser Use | GitHub Copilot |
|---|---|---|---|---|
| Runs inside the browser | Yes | No (external MCP server) | Yes (screenshot-based) | No (editor only) |
| Reads actual source code | Yes (source maps + AST) | Partial (CDP access) | No | Yes (local files) |
| Framework-aware | Yes (React, Vue, Angular, Svelte) | No | No | No |
| Modifies live pages | Yes (with rollback) | Yes (via CDP) | Yes (click/type) | No |
| Natural language interface | Yes | Yes (via MCP client) | Yes | Yes |
| No external server needed | Yes | No | No | No |

## Getting Started

> **Note**: DevLens is in early development. The instructions below describe the planned development setup.

### Prerequisites

- Node.js >= 18
- Chrome or Chromium-based browser
- An LLM API key (Claude, OpenAI, or compatible)

### Development

```bash
# Clone the repository
git clone https://github.com/user/DevLens.git
cd DevLens

# Install dependencies
npm install

# Build the extension
npm run build

# Load in Chrome:
# 1. Navigate to chrome://extensions
# 2. Enable "Developer mode"
# 3. Click "Load unpacked" and select the dist/ directory
```

## Roadmap

### Phase 1 — Resource Explorer (MVP)

- Collect and display all page resources (HTML, CSS, JS, network)
- Build AST-based file index for loaded scripts
- Source map detection and original source recovery
- Side panel UI for browsing the resource tree

### Phase 2 — AI DOM Operations

- Natural language to DOM/CSS modification
- Snapshot-based undo/redo
- Element picker with AI context
- Visual diff preview before applying changes

### Phase 3 — Deep Code Intelligence

- Framework component tree extraction (React, Vue)
- Event handler tracing with source map resolution
- Semantic code search across all page scripts
- Multi-turn conversation with persistent page context

### Phase 4 — Network & Runtime Control

- Request/response interception and modification
- API response mocking via natural language
- Runtime variable inspection and modification
- Performance profiling with AI-generated insights

## Contributing

Contributions are welcome. Please open an issue first to discuss what you would like to change.

## License

[MIT](LICENSE)
