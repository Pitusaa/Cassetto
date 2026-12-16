import CassettoMCP
import SwiftUI

struct MCPConfigSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.officina) private var theme
    private let snippet = Result { try MCPClientConfig.snippet() }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label("Conectar con asistentes de IA", systemImage: "sparkles").font(.title3.weight(.semibold))
            Text(
                "Copia esta configuración en Claude, Cursor, Codex o VS Code para que puedan usar las herramientas de Cassetto directamente en tu Mac (sin subir archivos a internet)."
            )
            .foregroundStyle(theme.muted)
            switch snippet {
            case .success(let json):
                ScrollView {
                    Text(json).font(OfficinaTheme.code)
                        .frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled).padding(16)
                }.frame(height: 180).recessed(theme)
                HStack {
                    CopyButton(text: json)
                    Spacer()
                    closeButton
                }
            case .failure(let error):
                Text(error.localizedDescription).foregroundStyle(theme.error).textSelection(.enabled)
                closeButton
            }
        }
        .foregroundStyle(theme.ink).padding(24).frame(width: 520).background(theme.canvas)
    }

    private var closeButton: some View {
        Button("Cerrar") { dismiss() }.keyboardShortcut(.cancelAction).buttonStyle(OfficinaButton())
    }
}
