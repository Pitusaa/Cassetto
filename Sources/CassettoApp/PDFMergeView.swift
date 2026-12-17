import CassettoPDFTools
import SwiftUI

struct PDFMergeView: View {
    @Environment(\.officina) private var theme
    @Environment(\.appLanguage) private var language
    @State private var sources: [PDFSource] = []
    @State private var destination: URL?
    @State private var overwrite = false
    @State private var loading = false
    @State private var job = PDFJob<PDFMergeTool.Output>()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(language.pick("Merge PDFs", "Unir PDFs")).font(.title2.weight(.semibold))
                Group {
                    PDFSourcePicker(loading: $loading, error: $job.error, multiple: true) {
                        sources.append(contentsOf: $0)
                    }
                    if !sources.isEmpty {
                        VStack(spacing: 0) {
                            ForEach(Array(sources.enumerated()), id: \.element.id) { index, source in
                                if index > 0 { theme.line.frame(height: 1) }
                                row(source, at: index)
                            }
                        }.recessed(theme)
                    }
                    PDFDestination(
                        type: .pdf,
                        suggestion: language.pick("Merged.pdf", "Combinado.pdf"),
                        url: $destination,
                        overwrite: $overwrite
                    )
                }.disabled(job.running || loading)
                PDFRunBar(
                    job: job,
                    title: language.pick("Merge PDFs", "Unir PDFs"),
                    ready: !loading && sources.count >= 2 && destination != nil
                ) {
                    guard let destination else { return }
                    let input = PDFMergeTool.Input(
                        inputPaths: sources.map { $0.url.path }, outputPath: destination.path,
                        overwrite: overwrite)
                    job.start { try await PDFMergeTool().run(input, context: $0) }
                }
                if let result = job.output {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Label(
                                language.pick("PDF saved", "PDF guardado"),
                                systemImage: "checkmark.circle"
                            )
                            .foregroundStyle(theme.success)
                            Spacer()
                            PDFRevealButton(path: result.outputPath)
                        }
                        Text(result.outputPath).textSelection(.enabled)
                        Text(
                            "\(result.totalPageCount) \(language.pick("pages", "pág.")) · \(ByteCountFormatter.string(fromByteCount: Int64(result.byteCount), countStyle: .file))"
                        )
                        .foregroundStyle(theme.muted).monospacedDigit()
                        if result.inactiveFormCount > 0 {
                            Text(
                                language.pick(
                                    "Only the first form can still be filled in. The others keep their answers, but can no longer be edited.",
                                    "Solo se puede seguir rellenando el primer formulario. Los demás conservan sus respuestas, pero ya no se pueden editar."
                                )
                            )
                            .foregroundStyle(theme.muted)
                        }
                    }.padding(16).recessed(theme)
                }
            }.padding(OfficinaTheme.inset)
        }
        .onChange(of: sources) { job.reset() }
        .onChange(of: destination) { job.reset() }
        .onDisappear { job.cancel() }
    }

    private func row(_ source: PDFSource, at index: Int) -> some View {
        HStack(spacing: 8) {
            Text("\(index + 1)").monospacedDigit().foregroundStyle(theme.accent).frame(minWidth: 24)
            Text(source.url.lastPathComponent).lineLimit(1).truncationMode(.middle).help(source.url.path)
            Spacer()
            Text(source.details(in: language)).font(OfficinaTheme.caption).foregroundStyle(theme.muted)
            Button(language.pick("Move up", "Subir"), systemImage: "chevron.up") {
                sources.swapAt(index, index - 1)
            }
            .disabled(index == 0)
            Button(language.pick("Move down", "Bajar"), systemImage: "chevron.down") {
                sources.swapAt(index, index + 1)
            }
            .disabled(index == sources.count - 1)
            Button(language.pick("Remove", "Quitar"), systemImage: "xmark") { sources.remove(at: index) }
        }
        .buttonStyle(OfficinaButton()).labelStyle(.iconOnly)
        .padding(.horizontal, 12).padding(.vertical, 7)
    }
}
