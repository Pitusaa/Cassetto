# Cassetto Roadmap

## MVP (`v0.1.0`)

### Phase 0 — Foundation (Current)
- [x] SwiftPM package structure (`CassettoCore`, `CassettoMCP`, `CassettoCLI`, `CassettoApp`)
- [x] `CassettoTool` contract, `ToolSchema` JSON Schema generator, `ToolRegistry`, `ToolContext`
- [x] Transport-agnostic `MCPServer` + `StdioTransport`
- [x] `cassetto` CLI (`list`, `run`, `mcp`, `mcp config`)
- [x] SwiftUI app shell (`NavigationSplitView`, search, `GenericToolView`, MCP config sheet)
- [x] MIT license, `AGENTS.md`, `CONTRIBUTING.md`, `scripts/build-app.sh`, GitHub Actions CI

### Phase 1 — Developer Tools (In-Memory Vertical Slice)
- [x] `dev.json` — format, minify, validate with error location
- [x] `dev.base64` — standard and URL-safe encode/decode
- [x] `dev.hash` — SHA-256, SHA-512, MD5 (text or file path)
- [x] `dev.uuid` — v4 / v7 generator (single or batch)
- [x] `dev.jwt` — decode header/payload and expiration check
- [x] `dev.timestamp` — Unix ↔ ISO-8601 ↔ local/UTC conversion
- [x] Dedicated SwiftUI views for `dev.json` and `dev.jwt` (Officina v4 — Nocturno & Porcelana, Layout A)

### Phase 2 — Documents & PDF (`PDFKit` + `Vision`)
- [x] `pdf.info` — page count, dimensions, metadata, encryption status
- [x] `pdf.merge` — merge multiple PDFs in custom order
- [x] `pdf.split` — extract page ranges or split per page
- [x] `pdf.ocr` — local text extraction with `Vision`
- [x] `pdf.export_images` — export pages to PNG/JPEG with configurable DPI
- [x] Content fidelity checks: export scale and annotations, OCR reading order, bookmarks, links, and forms
- [x] SwiftUI drag & drop, reorderable file list, and cancellable progress UI (Officina v4)

### Release `v0.1.0`
- [x] Release workflow on `v*` tags, as a draft release (`Cassetto.app` + `cassetto` binary + SHA-256 checksums)
- [x] CLI symlink install helper in `CassettoApp`
- [x] Initial Homebrew Formula (builds from source)
- [x] Publish the `v0.1.0` tag and release
- [ ] Developer ID signing and notarization (needs an Apple Developer Program certificate)

### Release `v0.1.1`
- [x] Publish the `v0.1.1` tag and release
- [x] App icon
- [x] Developer tools accept real pasted input (Base64 with line breaks, `Bearer` tokens, common date formats) and reject impossible dates
- [x] Cancel responds at once while macOS prepares text recognition
- [x] Errors and file panels follow the selected language

---

## Post-MVP Phases

- **Phase 3 — Images (`Vision` + `CoreImage` + `ImageIO`):** background removal, EXIF stripping, face blur, batch rotate/convert (PNG/JPEG/WebP/TIFF/HEIC), watermark.
- **Phase 4 — Files:** duplicate finder by hash, Zip/Unzip, QR generator, batch rename with preview.
- **Phase 5 — Text & Local Voice:** word/char counter, case converter, local TTS, offline translation, local transcription.
- **Phase 6 — Video & Audio (`AVFoundation` + optional `ffmpeg`/`yt-dlp`):** trim, merge, extract audio/frames, speed, convert, subtitles, media download.
- **Phase 7 — Advanced PDF/Dev & Streamable HTTP MCP:** sign, redact, compress, password protect, Markdown/Web to PDF; Diff, Regex, CSV↔JSON, Unicode, password generator; optional local HTTP MCP transport.
