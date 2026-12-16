import CassettoPDFTools
import SwiftUI

struct PDFOCRView: View {
    @Environment(\.officina) private var theme
    @Environment(\.appLanguage) private var language
    @State private var source: PDFSource?
    @State private var loading = false
    @State private var level = "accurate"
    @State private var dpi = 200
    @State private var pages = ""
    @State private var languages = "es-ES, en-US"
    @State private var destination: URL?
    @State private var overwrite = false
    @State private var job = PDFJob<PDFOCRTool.Output>()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(language.pick("Extract Text (OCR)", "Extraer texto (OCR)")).font(
                    .title2.weight(.semibold))
                Group {
                    PDFSourcePicker(loading: $loading, error: $job.error, source: source) {
                        source = $0.first
                        destination = nil
                        overwrite = false
                        pages = ""
                    }
                    options
                    PDFDestination(
                        type: .plainText,
                        suggestion: (source?.url.deletingPathExtension().lastPathComponent
                            ?? language.pick("Text", "Texto")) + ".txt",
                        url: $destination,
                        overwrite: $overwrite
                    )
                }.disabled(job.running || loading)
                PDFRunBar(
                    job: job,
                    title: language.pick("Extract text", "Reconocer texto"),
                    ready: !loading && source != nil,
                    execute: execute
                )
                if let result = job.output {
                    output(result)
                }
            }.padding(OfficinaTheme.inset)
        }
        .onChange(of: source) { job.reset() }
        .onChange(of: destination) { job.reset() }
        .onChange(of: pages) { job.reset() }
        .onChange(of: languages) { job.reset() }
        .onChange(of: level) { job.reset() }
        .onChange(of: dpi) { job.reset() }
        .onDisappear { job.cancel() }
    }

    private var options: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text(language.pick("Recognition", "Reconocimiento")).foregroundStyle(theme.muted)
                Segments(options: ["accurate", "fast"], selection: $level) {
                    $0 == "accurate"
                        ? language.pick("Accurate", "Preciso")
                        : language.pick("Fast", "Rápido")
                }
                Spacer()
                OfficinaSelect(
                    label: language.pick("Quality", "Calidad"),
                    options: [150, 200, 300, 400],
                    selection: $dpi
                ) {
                    switch $0 {
                    case 150: language.pick("Normal (150 DPI)", "Normal (150 DPI)")
                    case 200: language.pick("High (200 DPI)", "Alta (200 DPI)")
                    case 300: language.pick("Very high (300 DPI)", "Muy alta (300 DPI)")
                    default: language.pick("Maximum (\($0) DPI)", "Máxima (\($0) DPI)")
                    }
                }
            }.zIndex(1)
            HStack(spacing: 16) {
                field(
                    language.pick("Pages (empty for all)", "Páginas (vacío para todas)"),
                    hint: language.pick("e.g. 1-3, 5", "Ej. 1-3, 5"),
                    text: $pages
                )
                field(
                    language.pick("Document languages", "Idiomas del documento"),
                    hint: "en-US, es-ES",
                    text: $languages
                )
            }
        }.zIndex(1)
    }

    private func field(_ label: String, hint: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).foregroundStyle(theme.muted)
            TextField(hint, text: text).textFieldStyle(.plain).padding(10).recessed(theme)
                .accessibilityLabel(label)
        }
    }

    private func execute() {
        guard let source else { return }
        let codes = languages.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        let input = PDFOCRTool.Input(
            inputPath: source.url.path, pages: pages,
            languages: codes, recognitionLevel: level, dpi: dpi, outputTextPath: destination?.path,
            overwrite: overwrite)
        job.start { try await PDFOCRTool().run(input, context: $0) }
    }

    private func output(_ result: PDFOCRTool.Output) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(
                    "\(result.pageCount) \(language.pick("pages", "pág.")) · \(result.characterCount) \(language.pick("characters", "caracteres"))"
                )
                .foregroundStyle(theme.muted).monospacedDigit()
                Spacer()
                if let path = result.outputTextPath { PDFRevealButton(path: path) }
                CopyButton(text: result.fullText)
            }
            theme.line.frame(height: 1)
            if result.fullText.isEmpty {
                Text(language.pick("No text detected.", "No se ha detectado texto.")).foregroundStyle(
                    theme.muted)
            } else {
                Text(result.fullText).textSelection(.enabled)
            }
        }.padding(16).recessed(theme)
    }
}
