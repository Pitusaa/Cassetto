## Summary

<!-- Briefly describe what this PR adds or fixes. -->

## Tool Checklist (if adding or modifying a tool)

- [ ] Tool conforms to `CassettoTool` in its block module without importing `SwiftUI` or `CassettoMCP`
- [ ] Registered in `ToolRegistry.makeDefault()`
- [ ] Unit tests cover happy path, edge cases, and error handling
- [ ] Verified via CLI (`cassetto run`) and MCP (`tools/list` / `tools/call`)
- [ ] UI verified (dedicated SwiftUI view or `GenericToolView`)
- [ ] Updated `docs/roadmap.md` / `README.md` if needed

## Verification

```bash
swift build
swift test
```
