# Cassetto Architecture

## High-Level Structure

Cassetto uses a single SwiftPM package (`Package.swift`) with strict separation between core contracts, tool implementations, and delivery surfaces:

```text
CassettoCore (protocols, JSONValue, ToolSchema, ToolRegistry, ToolContext)
   ▲
   ├── Tool Modules (Phase 1+: CassettoDevTools, CassettoPDFTools, ...)
   ├── CassettoMCP  (JSON-RPC 2.0 MCPServer + MCPTransport + StdioTransport)
   ├── CassettoCLI  (`cassetto`: list, run, mcp, mcp config)
   └── CassettoApp  (macOS SwiftUI app + GenericToolView + custom tool views)
```

## Tool Contract (`CassettoCore`)

Every tool conforms to `CassettoTool`:

- **`ToolDescriptor`**: canonical `id` (e.g. `pdf.merge`), `mcpName` (`pdf_merge`), `category`, `name`, `summary`, `keywords`, `inputSchema`, and optional `externalDependencies`.
- **`ToolInput` / `ToolOutput`**: `Codable` + `Sendable` types. `ToolInput.schema` describes every parameter once.
- **`ToolContext`**: provides cooperative cancellation (`checkCancellation()`), progress reporting (`reportProgress(_:message:)`), temporary directory access, and `ExternalToolLocator`.
- **`ToolRegistry`**: holds type-erased `AnyCassettoTool` instances sorted deterministically and exposed uniformly to CLI, MCP, and SwiftUI.

## MCP Server (`CassettoMCP`)

- `MCPServer` processes JSON-RPC 2.0 messages (`initialize`, `notifications/initialized`, `ping`, `tools/list`, `tools/call`) directly against `ToolRegistry`.
- `MCPTransport` decouples wire transport from protocol logic:
  - Phase 0 ships `StdioTransport` (line-delimited JSON over `stdin`/`stdout`, launched via `cassetto mcp`).
  - Future Streamable HTTP transport can be added without modifying `MCPServer` or any tool.

## Packaging

- `scripts/build-app.sh` compiles `CassettoApp` and `cassetto` in release mode and assembles `dist/Cassetto.app` with `Contents/MacOS/CassettoApp` and the embedded CLI binary `Contents/MacOS/cassetto`.
- Cassetto targets direct distribution (GitHub Releases and Homebrew) without App Sandbox so users can freely process local files and invoke locally installed optional binaries (`ffmpeg`, `yt-dlp`).
