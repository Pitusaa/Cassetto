import AppKit
import CassettoCore
import PDFKit
import SwiftUI
import UniformTypeIdentifiers

struct PDFSource: Identifiable, Equatable, Sendable {
    let id = UUID()
    let url: URL
    let pages: Int
    let size: Int

    static func read(_ urls: [URL]) async throws -> [PDFSource] {
        try urls.map { url in
            try Task.checkCancellation()
            guard url.pathExtension.lowercased() == "pdf", let pdf = PDFDocument(url: url),
                !pdf.isLocked, pdf.pageCount > 0
            else { throw ToolError.invalidInput("Cannot open PDF: \(url.lastPathComponent)") }
            let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
            return PDFSource(url: url, pages: pdf.pageCount, size: size)
        }
    }

    func details(in language: AppLanguage) -> String {
        let bytes = ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file)
        return "\(pages) \(language.pick("pages", "pág.")) · \(bytes)"
    }
}

struct PDFSourcePicker: View {
    @Environment(\.officina) private var theme
    @Environment(\.appLanguage) private var language
    @Environment(\.isEnabled) private var enabled
    @State private var targeted = false
    @Binding var loading: Bool
    @Binding var error: String?
    var multiple = false
    var source: PDFSource?
    let receive: ([PDFSource]) -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: source == nil ? "tray.and.arrow.down" : "doc.text")
                .font(.title2).foregroundStyle(theme.accent)
            VStack(alignment: .leading, spacing: 4) {
                Text(
                    source?.url.lastPathComponent
                        ?? (multiple
                            ? language.pick("Drop two or more PDFs here", "Arrastra aquí dos o más PDF")
                            : language.pick("Drop a PDF here", "Arrastra aquí un PDF"))
                )
                .font(.headline).lineLimit(1).truncationMode(.middle)
                Text(
                    loading
                        ? language.pick("Reading files…", "Leyendo archivos…")
                        : source?.details(in: language)
                            ?? (multiple
                                ? language.pick(
                                    "You can reorder files before merging.",
                                    "Puedes cambiar el orden antes de unirlos."
                                )
                                : language.pick(
                                    "Text recognition runs locally on this Mac.",
                                    "El reconocimiento se realiza en este Mac."
                                ))
                )
                .font(OfficinaTheme.caption).foregroundStyle(theme.muted)
            }
            Spacer()
            Button(
                multiple
                    ? language.pick("Add PDFs…", "Añadir PDFs…")
                    : language.pick("Choose PDF…", "Elegir PDF…")
            ) {
                let panel = NSOpenPanel()
                panel.allowedContentTypes = [.pdf]
                panel.allowsMultipleSelection = multiple
                if panel.runModal() == .OK { load { panel.urls } }
            }.buttonStyle(OfficinaButton()).background(theme.surface, in: RoundedRectangle(cornerRadius: 7))
        }
        .padding(18).recessed(theme)
        .overlay {
            if targeted { RoundedRectangle(cornerRadius: 12).strokeBorder(theme.accent) }
        }
        .onDrop(of: [.fileURL], isTargeted: $targeted) { providers in
            guard enabled, !loading, !providers.isEmpty, multiple || providers.count == 1 else {
                return false
            }
            let drops = providers.map { $0.droppedFileURL() }
            load {
                var urls: [URL] = []
                for drop in drops {
                    guard let url = await drop.first(where: { @Sendable _ in true }) else {
                        throw ToolError.invalidInput("File does not exist.")
                    }
                    urls.append(url)
                }
                return urls
            }
            return true
        }
    }

    private func load(_ urls: @escaping @MainActor () async throws -> [URL]) {
        loading = true
        error = nil
        Task {
            defer { loading = false }
            do { receive(try await PDFSource.read(urls())) } catch {
                self.error = AppCopy.errorMessage(error, in: language)
            }
        }
    }
}

struct PDFDestination: View {
    @Environment(\.officina) private var theme
    @Environment(\.appLanguage) private var language
    let type: UTType
    let suggestion: String
    @Binding var url: URL?
    @Binding var overwrite: Bool

    var body: some View {
        HStack {
            Button {
                let panel = NSSavePanel()
                panel.allowedContentTypes = [type]
                panel.nameFieldStringValue = url?.lastPathComponent ?? suggestion
                if let url { panel.directoryURL = url.deletingLastPathComponent() }
                if panel.runModal() == .OK, let chosen = panel.url {
                    url = chosen
                    // The save panel already asked before accepting an existing file.
                    overwrite = FileManager.default.fileExists(atPath: chosen.path)
                }
            } label: {
                Label(
                    type == .pdf
                        ? language.pick("Destination…", "Destino…")
                        : language.pick("Save TXT…", "Guardar TXT…"),
                    systemImage: "folder"
                )
            }
            Text(
                url?.path
                    ?? (type == .pdf
                        ? language.pick("Choose output PDF", "Elige el PDF de salida")
                        : language.pick("Optional", "Opcional"))
            )
            .lineLimit(1).truncationMode(.middle).foregroundStyle(theme.muted)
            .help(url?.path ?? "")
            if type != .pdf, url != nil {
                Button(language.pick("Clear destination", "Quitar destino"), systemImage: "xmark.circle") {
                    url = nil
                    overwrite = false
                }.labelStyle(.iconOnly)
            }
            Spacer()
            if type == .pdf || url != nil {
                OfficinaToggle(language.pick("Overwrite", "Sobrescribir"), isOn: $overwrite)
            }
        }.buttonStyle(OfficinaButton())
    }
}

@MainActor @Observable
final class PDFJob<Output: ToolOutput> {
    private var task: Task<Void, Never>?
    private var runID = UUID()
    private(set) var progress = 0.0
    private(set) var output: Output?
    var error: String?
    var running: Bool { task != nil }

    func reset() {
        output = nil
        error = nil
    }

    func start(_ operation: @escaping @Sendable (ToolContext) async throws -> Output) {
        guard !running else { return }
        reset()
        progress = 0
        let id = UUID()
        runID = id
        let context = ToolContext(progressHandler: { [weak self] update in
            Task { @MainActor in
                guard let self, self.running, self.runID == id else { return }
                self.progress = max(self.progress, update.fraction ?? 0)
            }
        })
        task = Task {
            defer { task = nil }
            do { output = try await operation(context) } catch ToolError.cancelled { reset() } catch {
                if case ToolError.invalidInput(let message) = error {
                    self.error = message
                } else {
                    self.error = error.localizedDescription
                }
            }
        }
    }

    func cancel() { task?.cancel() }
}

struct PDFRunBar<Output: ToolOutput>: View {
    @Environment(\.officina) private var theme
    @Environment(\.appLanguage) private var language
    let job: PDFJob<Output>
    let title: String
    let ready: Bool
    let execute: () -> Void

    var body: some View {
        if job.running {
            HStack {
                ProgressView(value: job.progress).progressViewStyle(.linear).tint(theme.accent)
                Text(job.progress, format: .percent.precision(.fractionLength(0))).monospacedDigit()
                Button(language.pick("Cancel", "Cancelar"), action: job.cancel).buttonStyle(OfficinaButton())
            }
        } else {
            Button(title, action: execute).buttonStyle(OfficinaButton(primary: true)).disabled(!ready)
            if let error = job.error {
                Label(AppCopy.translated(error, in: language), systemImage: "exclamationmark.circle")
                    .foregroundStyle(theme.error)
                    .textSelection(.enabled)
            }
        }
    }
}

struct PDFRevealButton: View {
    @Environment(\.appLanguage) private var language
    let path: String

    var body: some View {
        Button(language.pick("Show in Finder", "Mostrar en Finder"), systemImage: "folder") {
            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
        }.buttonStyle(OfficinaButton())
    }
}
