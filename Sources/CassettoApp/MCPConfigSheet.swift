import AppKit
import CassettoMCP
import SwiftUI

struct MCPConfigSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var copied = false

    private var snippet: String {
        (try? MCPClientConfig.snippet()) ?? "{}"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Local MCP Server Configuration")
                .font(.title3.weight(.semibold))

            Text(
                "Add this block to your MCP client configuration (Claude Desktop, Claude Code, Cursor, Codex, or VS Code):"
            )
            .foregroundStyle(.secondary)

            ScrollView {
                Text(snippet)
                    .font(.body.monospaced())
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
                    .padding(12)
            }
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
            .frame(height: 180)

            HStack {
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(snippet, forType: .string)
                    copied = true
                } label: {
                    Label(copied ? "Copied" : "Copy JSON", systemImage: copied ? "checkmark" : "doc.on.doc")
                }
                .buttonStyle(.borderedProminent)

                Spacer()

                Button("Close") {
                    dismiss()
                }
            }
        }
        .padding(20)
        .frame(width: 520)
    }
}
