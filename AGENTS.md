# AGENTS.md — Cassetto Repository Guidelines

This document defines the architecture boundaries, workflow, and verification rules for contributors and AI coding agents working on **Cassetto**.

## Project Overview

- **Platform:** macOS 15+ (Swift 6, SwiftPM).
- **Distribution:** Direct (GitHub Releases and Homebrew), no App Sandbox.
- **License:** MIT.
- **Surfaces:** Native SwiftUI app (`CassettoApp`), CLI (`cassetto`), and local MCP server (`CassettoMCP`).

## Architecture Boundaries (Hard Rules)

1. **Single source of truth for tools:** Every tool conforms to `CassettoTool` in `CassettoCore` with typed `ToolInput` (including `ToolSchema`) and `ToolOutput`.
2. **Strict module isolation:**
   - Tool modules (`CassettoDevTools`, `CassettoPDFTools`, `CassettoImageTools`, `CassettoMediaTools`, `CassettoTextTools`, `CassettoFileTools`) may ONLY depend on `CassettoCore` and Apple system frameworks.
   - Tool modules MUST NOT import `SwiftUI`, `AppKit` UI views, or `CassettoMCP`.
3. **Transport-agnostic MCP:** `MCPServer` handles JSON-RPC 2.0 independently of `MCPTransport`. Keep `stdio` (`StdioTransport`) clean (never write logs to `stdout`; use `stderr`).
4. **No hidden cloud calls or telemetry:** All tools must run locally. Optional external binaries (`ffmpeg`, `yt-dlp`) must be resolved via `ExternalToolLocator` and fail with `ToolError.missingExternalDependency` when absent.
5. **Accessible, bilingual UI (English default, Spanish selectable):** All user-facing copy in `CassettoApp` MUST support both English (default) and Spanish via `AppLanguage` / `AppCopy.swift`, using clear, natural language accessible to non-technical users. Never mix English and Spanish in the UI, avoid exposing raw technical tool IDs or raw JSON output in end-user screens, and never use native `Picker`, `Toggle`, `Menu`, or `.popover` where custom Officina v4 controls exist.

## Git Workflow

- **Branching:** GitHub Flow. `main` must always build and pass tests.
- **Branch naming:** `feat/<block>-<tool>`, `fix/<scope>`, `chore/<scope>`, `docs/<scope>`, `refactor/<scope>`.
- **Commits:** Conventional Commits in English (e.g., `feat(dev): add json format tool`, `fix(mcp): handle missing arguments`).
- **PR granularity:** 1 new tool = 1 focused PR.

## Definition of Done for a New Tool

1. Tool implemented in its block module conforming to `CassettoTool`.
2. Registered in `ToolRegistry.makeDefault()`.
3. Unit tests covering normal execution, edge cases, and invalid inputs.
4. Verified via `swift test`, CLI (`cassetto run <id> --json ...`), and MCP (`tools/list` + `tools/call`).
5. Dedicated SwiftUI view added when rich interaction is needed (otherwise verified with `GenericToolView`).
6. Updated in `docs/roadmap.md` / `README.md`.

## Useful Commands

```bash
swift build
swift test
swift format lint --recursive --configuration .swift-format Sources Tests
./scripts/build-app.sh
```
