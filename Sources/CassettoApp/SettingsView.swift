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
    @State private var command = TerminalCommand.current()
    @State private var commandError: String?
    @State private var installing = false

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
        .frame(width: 540, height: 500)
        .background(theme.canvas)
        .environment(\.appLanguage, language)
    }

    private var generalSection: some View {
        VStack(alignment: .leading, spacing: 18) {
            settingRow(
                title: language.pick("Appearance", "Apariencia"),
                description: language.pick(
                    "Follow macOS appearance or choose Dark or Light mode.",
                    "Sigue el aspecto de macOS o elige modo Oscuro o Claro."
                )
            ) {
                Segments(options: Finish.allCases, selection: $finish) { $0.title(in: language) }
                    .font(OfficinaTheme.caption)
                    .fixedSize()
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

            settingRow(
                title: language.pick("Terminal command", "Comando de Terminal"),
                description: commandDescription
            ) {
                if command == .available {
                    Button(language.pick("Install…", "Instalar…"), action: installCommand)
                        .buttonStyle(OfficinaButton())
                        .disabled(installing)
                }
            }
        }
    }

    private var commandDescription: String {
        if let commandError { return commandError }
        return switch command {
        case .installed(let path):
            language.pick("Installed at \(path).", "Instalado en \(path).")
        case .available:
            language.pick(
                "Use Cassetto from Terminal by typing “cassetto”. Your Mac may ask for an administrator password.",
                "Usa Cassetto desde Terminal escribiendo «cassetto». Es posible que tu Mac pida una contraseña de administrador."
            )
        case .moveFirst:
            language.pick(
                "Move Cassetto to the Applications folder and open it again to install the command.",
                "Mueve Cassetto a la carpeta Aplicaciones y vuelve a abrirla para instalar el comando."
            )
        case .unavailable:
            language.pick(
                "Not included in this copy of Cassetto.",
                "No está incluido en esta copia de Cassetto."
            )
        }
    }

    private func installCommand() {
        installing = true
        commandError = nil
        Task {
            defer { installing = false }
            do {
                try await TerminalCommand.install()
            } catch TerminalCommand.InstallError.occupied {
                commandError = language.pick(
                    "Another “cassetto” already exists in /usr/local/bin. Remove it and try again.",
                    "Ya existe otro «cassetto» en /usr/local/bin. Quítalo e inténtalo de nuevo."
                )
            } catch {
                commandError = language.pick(
                    "The command was not installed. Please try again.",
                    "No se ha instalado el comando. Inténtalo de nuevo."
                )
            }
            command = TerminalCommand.current()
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

            switch Result(catching: { try MCPClientConfig.snippet(executablePath: TerminalCommand.path) }) {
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
