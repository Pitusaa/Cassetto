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
                !pdf.isLocked, !pdf.isEncrypted, pdf.pageCount > 0
            else { throw ToolError.invalidInput("No se puede leer \(url.lastPathComponent).") }
            let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
            return PDFSource(url: url, pages: pdf.pageCount, size: size)
        }
    }

    var details: String {
        let bytes = ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file)
        return "\(pages) pág. · \(bytes)"
    }
}

struct PDFSourcePicker: View {
    @Environment(\.officina) private var theme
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
                        ?? (multiple ? "Arrastra aquí dos o más PDF" : "Arrastra aquí un PDF")
                )
                .font(.headline).lineLimit(1).truncationMode(.middle)
                Text(
                    loading
                        ? "Leyendo archivos…"
                        : source?.details
                            ?? (multiple
                                ? "Puedes cambiar el orden antes de unirlos."
                                : "El reconocimiento se realiza en este Mac.")
                )
                .font(OfficinaTheme.caption).foregroundStyle(theme.muted)
            }
            Spacer()
            Button(multiple ? "Añadir PDFs…" : "Elegir PDF…") {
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
                        throw ToolError.invalidInput("No se pudo leer el archivo.")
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
            do { receive(try await PDFSource.read(urls())) } catch { self.error = error.localizedDescription }
        }
    }
}

struct PDFDestination: View {
    @Environment(\.officina) private var theme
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
                    overwrite = false
                }
            } label: {
                Label(type == .pdf ? "Destino…" : "Guardar TXT…", systemImage: "folder")
            }
            Text(url?.path ?? (type == .pdf ? "Elige el PDF de salida" : "Opcional"))
                .lineLimit(1).truncationMode(.middle).foregroundStyle(theme.muted)
                .help(url?.path ?? "")
            if type != .pdf, url != nil {
                Button("Quitar destino", systemImage: "xmark.circle") {
                    url = nil
                    overwrite = false
                }.labelStyle(.iconOnly)
            }
            Spacer()
            if type == .pdf || url != nil {
                OfficinaToggle("Sobrescribir", isOn: $overwrite)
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
                self.error = error.localizedDescription
            }
        }
    }

    func cancel() { task?.cancel() }
}

struct PDFRunBar<Output: ToolOutput>: View {
    @Environment(\.officina) private var theme
    let job: PDFJob<Output>
    let title: String
    let ready: Bool
    let execute: () -> Void

    var body: some View {
        if job.running {
            HStack {
                ProgressView(value: job.progress).progressViewStyle(.linear).tint(theme.accent)
                Text(job.progress, format: .percent.precision(.fractionLength(0))).monospacedDigit()
                Button("Cancelar", action: job.cancel).buttonStyle(OfficinaButton())
            }
        } else {
            Button(title, action: execute).buttonStyle(OfficinaButton(primary: true)).disabled(!ready)
            if let error = job.error {
                Label(error, systemImage: "exclamationmark.circle").foregroundStyle(theme.error)
                    .textSelection(.enabled)
            }
        }
    }
}

struct PDFRevealButton: View {
    let path: String

    var body: some View {
        Button("Mostrar en Finder", systemImage: "folder") {
            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
        }.buttonStyle(OfficinaButton())
    }
}
