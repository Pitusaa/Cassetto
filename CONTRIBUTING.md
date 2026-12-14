# Contributing to Cassetto

Thanks for your interest in contributing to **Cassetto**.

## Development Setup

- macOS 15+ with Swift 6+ (`swift --version`).
- Clone the repository and run:

```bash
swift build
swift test
```

## Workflow

1. Create a short-lived branch from `main`:
   - `feat/<block>-<tool>` (e.g. `feat/pdf-merge`)
   - `fix/<scope>`
   - `docs/<scope>` / `chore/<scope>`
2. Follow **Conventional Commits** in English (`feat(pdf): add merge tool`).
3. Keep PRs focused: **1 tool = 1 PR**.
4. Make sure `swift build`, `swift test`, and `swift format lint` pass before opening a PR.

## Adding a New Tool

Read [AGENTS.md](AGENTS.md) and [docs/architecture.md](docs/architecture.md) first:
- Implement `CassettoTool` in the corresponding module without importing `SwiftUI` or `CassettoMCP`.
- Register it in `ToolRegistry.makeDefault()`.
- Add unit tests for valid inputs, edge cases, and error paths.
- Update documentation if the user-facing catalog changes.
