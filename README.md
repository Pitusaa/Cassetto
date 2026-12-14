# Cassetto

**Cassetto** is an open-source, native macOS utility suite (Swift / SwiftUI) with a built-in CLI (`cassetto`) and local MCP server. Everything runs locally on your Mac: no accounts, no telemetry, and no cloud uploads.

## Key Principles

- **Local & private:** files and inputs never leave your machine.
- **Modular architecture:** every tool is defined once in `CassettoCore` and exposed automatically through the macOS app, the `cassetto` CLI, and the local MCP server.
- **Native macOS first:** built on Swift 6, SwiftUI, and Apple frameworks (`PDFKit`, `Vision`, `CoreImage`, `AVFoundation`), with optional local adapters for `ffmpeg` and `yt-dlp`.

## Requirements

- macOS 15 Sequoia or later
- Swift 6.0+ / Xcode 16+

## Quick Start

```bash
# Build all targets
swift build

# Run tests
swift test

# Inspect CLI commands
swift run cassetto --help
swift run cassetto list
swift run cassetto mcp config

# Build Cassetto.app bundle into dist/Cassetto.app
./scripts/build-app.sh
```

## Local MCP Integration

Run `cassetto mcp config` to print the JSON snippet for Claude Desktop, Claude Code, Cursor, Codex, VS Code, or any stdio-compatible MCP client:

```json
{
  "mcpServers": {
    "cassetto": {
      "args": [
        "mcp"
      ],
      "command": "cassetto"
    }
  }
}
```

## Documentation

- [Architecture](docs/architecture.md)
- [Roadmap](docs/roadmap.md)
- [Contributing](CONTRIBUTING.md)
- [Agent Guidelines](AGENTS.md)

## License

MIT — see [LICENSE](LICENSE).
