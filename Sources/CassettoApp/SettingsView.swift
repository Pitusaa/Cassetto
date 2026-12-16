import CassettoCore
import CassettoMCP
import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.officina) private var theme
    @Binding var finish: Finish
    @Binding var language: AppLanguage

    private enum SectionTab: CaseIterable {
        case general
        case ai

        func title(in language: AppLanguage) -> String {
            switch self {
            case .general: language.pick("General", "General")
            case .ai: language.pick("Connect AI", "Conectar IA")
            }
        }
    }

    @State private var activeTab: SectionTab = .general
    private let snippet = Result { try MCPClientConfig.snippet() }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                Label(
                    language.pick("Settings", "Configuración"),
                    systemImage: "gearshape"
                )
                .font(.title3.weight(.semibold))
                Spacer()
                Segments(options: SectionTab.allCases, selection: $activeTab) {
                    $0.title(in: language)
                }
                .font(OfficinaTheme.caption)
            }

            theme.line.frame(height: 1)

            Group {
                switch activeTab {
                case .general:
                    generalSection
                case .ai:
                    aiSection
                }
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)

            Spacer(minLength: 0)

            theme.line.frame(height: 1)

            HStack {
                Text(
                    "\(CassettoInfo.name) \(CassettoInfo.version) · \(language.pick("100% local on your Mac", "100 % local en tu Mac"))"
                )
                .font(OfficinaTheme.caption)
                .foregroundStyle(theme.muted)
                Spacer()
                Button(language.pick("Done", "Listo")) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                    .buttonStyle(OfficinaButton(primary: true))
            }
        }
        .foregroundStyle(theme.ink)
        .padding(24)
        .frame(width: 540, height: 420)
        .background(theme.canvas)
        .environment(\.appLanguage, language)
    }

    private var generalSection: some View {
        VStack(alignment: .leading, spacing: 18) {
            settingRow(
                title: language.pick("Appearance", "Apariencia"),
                description: language.pick(
                    "Follow macOS appearance or choose Nocturno (dark) or Porcelana (light).",
                    "Sigue el aspecto de macOS o elige Nocturno (oscuro) o Porcelana (claro)."
                )
            ) {
                Segments(options: Finish.allCases, selection: $finish) { $0.title(in: language) }
                    .font(OfficinaTheme.caption)
            }

            settingRow(
                title: language.pick("Language", "Idioma"),
                description: language.pick(
                    "Changes all labels, tool names, and descriptions immediately.",
                    "Cambia al instante todos los textos, nombres de herramientas y descripciones."
                )
            ) {
                Segments(options: AppLanguage.allCases, selection: $language) { $0.displayName }
                    .font(OfficinaTheme.caption)
            }
        }
    }

    private var aiSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(
                language.pick(
                    "Copy this configuration into Claude, Cursor, Codex, or VS Code so they can run Cassetto tools locally on your Mac without uploading files.",
                    "Copia esta configuración en Claude, Cursor, Codex o VS Code para que puedan usar las herramientas de Cassetto directamente en tu Mac (sin subir archivos a internet)."
                )
            )
            .foregroundStyle(theme.muted)

            switch snippet {
            case .success(let json):
                ScrollView {
                    Text(json)
                        .font(OfficinaTheme.code)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                        .padding(14)
                }
                .frame(height: 155)
                .recessed(theme)

                HStack {
                    CopyButton(text: json)
                    Spacer()
                    Text("MCP · stdio")
                        .font(OfficinaTheme.caption.monospaced())
                        .foregroundStyle(theme.muted)
                }
            case .failure(let error):
                Text(error.localizedDescription)
                    .foregroundStyle(theme.error)
                    .textSelection(.enabled)
            }
        }
    }

    private func settingRow<Control: View>(
        title: String,
        description: String,
        @ViewBuilder control: () -> Control
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 16) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.headline)
                    Text(description)
                        .font(OfficinaTheme.caption)
                        .foregroundStyle(theme.muted)
                }
                Spacer(minLength: 12)
                control()
            }
        }
        .padding(16)
        .recessed(theme)
    }
}
