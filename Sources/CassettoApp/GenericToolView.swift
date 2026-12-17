import AppKit
import CassettoCore
import SwiftUI
import UniformTypeIdentifiers

struct GenericToolView: View {
    @Environment(\.officina) private var theme
    @Environment(\.appLanguage) private var language
    let tool: AnyCassettoTool

    @State private var stringValues: [String: String] = [:]
    @State private var boolValues: [String: Bool] = [:]
    @State private var isRunning = false
    @State private var executionResult: ToolExecutionResult?
    @State private var errorMessage: String?
    @State private var currentTask: Task<Void, Never>?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                theme.line.frame(height: 1)
                parametersForm
                actionBar
                resultSection
            }
            .padding(OfficinaTheme.inset)
        }
        .onAppear(perform: initializeDefaults)
        .onDisappear { currentTask?.cancel() }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(tool.displayTitle(in: language))
                .font(.title2.weight(.semibold))
            Text(tool.friendlySummary(in: language))
                .foregroundStyle(theme.muted)
        }
    }

    @ViewBuilder
    private var parametersForm: some View {
        if tool.descriptor.inputSchema.parameters.isEmpty {
            Text(
                language.pick(
                    "This tool does not require any parameters.",
                    "Esta herramienta no requiere parámetros."
                )
            )
            .foregroundStyle(theme.muted)
        } else {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(tool.descriptor.inputSchema.parameters) { parameter in
                    parameterField(parameter)
                }
            }
        }
    }

    @ViewBuilder
    private func parameterField(_ parameter: ToolParameter) -> some View {
        let value = Binding(
            get: { stringValues[parameter.name] ?? "" },
            set: { stringValues[parameter.name] = $0 }
        )
        let title = AppCopy.parameterTitle(toolID: tool.id, parameter: parameter, in: language)
        let description = AppCopy.parameterDescription(toolID: tool.id, parameter: parameter, in: language)
        VStack(alignment: .leading, spacing: 6) {
            switch parameter.kind {
            case .boolean:
                OfficinaToggle(
                    title,
                    isOn: Binding(
                        get: { boolValues[parameter.name] ?? false },
                        set: { boolValues[parameter.name] = $0 }
                    )
                )
            case .choice(let options):
                let selection = Binding(
                    get: { stringValues[parameter.name] ?? options.first ?? "" },
                    set: { stringValues[parameter.name] = $0 }
                )
                Text(title).font(.headline)
                if options.count <= 4 {
                    Segments(options: options, selection: selection) {
                        AppCopy.choiceLabel(
                            toolID: tool.id, parameterName: parameter.name, value: $0, in: language
                        )
                    }
                } else {
                    OfficinaSelect(options: options, selection: selection) {
                        AppCopy.choiceLabel(
                            toolID: tool.id, parameterName: parameter.name, value: $0, in: language
                        )
                    }
                }
            case .multilineString:
                Text(title).font(.headline)
                TextEditor(text: value)
                    .font(OfficinaTheme.code)
                    .scrollContentBackground(.hidden)
                    .padding(10).frame(minHeight: 100).recessed(theme)
            default:
                Text(title).font(.headline)
                HStack {
                    let field = TextField(description, text: value)
                        .textFieldStyle(.plain).padding(10).recessed(theme)
                    if parameter.kind == .filePath || parameter.kind == .directoryPath {
                        field.onDrop(of: [.fileURL], isTargeted: nil) { providers in
                            guard providers.count == 1, let provider = providers.first else { return false }
                            let drop = provider.droppedFileURL()
                            Task {
                                guard let url = await drop.first(where: { @Sendable _ in true }),
                                    let info = try? url.resourceValues(forKeys: [
                                        .isDirectoryKey, .isRegularFileKey,
                                    ]),
                                    parameter.kind == .directoryPath
                                        ? info.isDirectory == true : info.isRegularFile == true
                                else {
                                    errorMessage =
                                        parameter.kind == .directoryPath
                                        ? language.pick("Drop a folder.", "Arrastra una carpeta.")
                                        : language.pick("Drop a file.", "Arrastra un archivo.")
                                    return
                                }
                                errorMessage = nil
                                value.wrappedValue = url.path
                            }
                            return true
                        }
                        Button {
                            choosePath(parameter)
                        } label: {
                            Label(language.pick("Choose…", "Elegir…"), systemImage: "folder")
                        }.buttonStyle(OfficinaButton())
                    } else {
                        field
                    }
                }
            }

            Text(description)
                .font(.caption)
                .foregroundStyle(theme.muted)
        }
    }

    private var actionBar: some View {
        HStack {
            Button(action: execute) {
                Label(
                    isRunning
                        ? language.pick("Running…", "Ejecutando…")
                        : language.pick("Run", "Ejecutar"),
                    systemImage: "play.fill"
                )
            }
            .buttonStyle(OfficinaButton(primary: true))
            .disabled(isRunning)

            if isRunning {
                Button(language.pick("Cancel", "Cancelar"), role: .destructive) {
                    currentTask?.cancel()
                }
                .buttonStyle(OfficinaButton())
                ProgressView()
                    .controlSize(.small)
            }
        }
    }

    private func choosePath(_ parameter: ToolParameter) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = parameter.kind == .directoryPath
        panel.canChooseFiles = parameter.kind == .filePath
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            stringValues[parameter.name] = url.path
        }
    }

    @ViewBuilder
    private var resultSection: some View {
        if let errorMessage {
            Label(errorMessage, systemImage: "exclamationmark.circle")
                .foregroundStyle(theme.error).textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading).padding(16).recessed(theme)
        } else if let executionResult {
            let fields = executionResult.payload.objectValue ?? [:]
            let outputPaths = fields["outputPaths"]?.arrayValue?.compactMap(\.stringValue) ?? []
            let copyable = primaryCopyText(from: executionResult)

            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Label(language.pick("Result", "Resultado"), systemImage: "checkmark.circle")
                        .font(.headline)
                        .foregroundStyle(theme.success)
                    Spacer()
                    if let firstPath = outputPaths.first {
                        PDFRevealButton(path: firstPath)
                    }
                    if !copyable.isEmpty {
                        CopyButton(text: copyable)
                    }
                }

                if !outputPaths.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(
                            outputPaths.count == 1
                                ? language.pick("1 file saved", "1 archivo guardado")
                                : language.pick(
                                    "\(outputPaths.count) files saved",
                                    "\(outputPaths.count) archivos guardados"
                                )
                        )
                        .foregroundStyle(theme.muted)
                        ForEach(outputPaths, id: \.self) { path in
                            HStack(spacing: 10) {
                                Image(systemName: "doc")
                                    .foregroundStyle(theme.accent)
                                Text(URL(fileURLWithPath: path).lastPathComponent)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                    .help(path)
                                Spacer()
                                PDFRevealButton(path: path)
                            }
                        }
                    }
                } else if !fields.isEmpty {
                    let orderedKeys = fields.keys.sorted()
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(orderedKeys, id: \.self) { key in
                            if let value = fields[key], value != .null {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(AppCopy.fieldLabel(key, in: language))
                                        .font(OfficinaTheme.caption)
                                        .foregroundStyle(theme.muted)
                                    Text(AppCopy.formattedValue(key: key, value: value, in: language))
                                        .font(OfficinaTheme.code)
                                        .textSelection(.enabled)
                                }
                            }
                        }
                    }
                } else {
                    Text(executionResult.summary).textSelection(.enabled)
                }
            }
            .padding(16)
            .recessed(theme)
        }
    }

    private func primaryCopyText(from result: ToolExecutionResult) -> String {
        guard let object = result.payload.objectValue else { return result.summary }
        if let direct = object["result"]?.stringValue ?? object["digest"]?.stringValue {
            return direct
        }
        if let uuids = object["uuids"]?.arrayValue?.compactMap(\.stringValue), !uuids.isEmpty {
            return uuids.joined(separator: "\n")
        }
        if let formatted = object["formattedInTimezone"]?.stringValue {
            return formatted
        }
        if let paths = object["outputPaths"]?.arrayValue?.compactMap(\.stringValue), !paths.isEmpty {
            return paths.joined(separator: "\n")
        }
        return (try? result.payload.toJSONString(prettyPrinted: true)) ?? result.summary
    }

    private func initializeDefaults() {
        for parameter in tool.descriptor.inputSchema.parameters {
            guard let defaultValue = parameter.defaultValue else { continue }
            switch parameter.kind {
            case .boolean:
                if let boolValue = defaultValue.boolValue {
                    boolValues[parameter.name] = boolValue
                }
            default:
                if let stringValue = defaultValue.stringValue {
                    stringValues[parameter.name] = stringValue
                } else if let intValue = defaultValue.intValue {
                    stringValues[parameter.name] = String(intValue)
                } else if let doubleValue = defaultValue.doubleValue {
                    stringValues[parameter.name] = String(doubleValue)
                }
            }
        }
    }

    private func buildArguments() throws -> JSONValue {
        var object: [String: JSONValue] = [:]

        for parameter in tool.descriptor.inputSchema.parameters {
            switch parameter.kind {
            case .boolean:
                object[parameter.name] = .bool(boolValues[parameter.name] ?? false)
            case .integer:
                let raw = (stringValues[parameter.name] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                if raw.isEmpty {
                    if parameter.isRequired {
                        throw ToolError.invalidInput(
                            "Missing required integer parameter '\(parameter.name)'.")
                    }
                    continue
                }
                guard let value = Int64(raw) else {
                    throw ToolError.invalidInput("Parameter '\(parameter.name)' must be an integer.")
                }
                object[parameter.name] = .integer(value)
            case .number:
                let raw = (stringValues[parameter.name] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                if raw.isEmpty {
                    if parameter.isRequired {
                        throw ToolError.invalidInput("Missing required number parameter '\(parameter.name)'.")
                    }
                    continue
                }
                guard let value = Double(raw) else {
                    throw ToolError.invalidInput("Parameter '\(parameter.name)' must be a number.")
                }
                object[parameter.name] = .number(value)
            case .stringArray, .filePathArray:
                let lines = (stringValues[parameter.name] ?? "")
                    .split(whereSeparator: \.isNewline)
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
                if lines.isEmpty && parameter.isRequired {
                    throw ToolError.invalidInput("Missing required list parameter '\(parameter.name)'.")
                }
                object[parameter.name] = .array(lines.map(JSONValue.string))
            default:
                let raw = stringValues[parameter.name] ?? ""
                if raw.isEmpty && !parameter.isRequired {
                    continue
                }
                object[parameter.name] = .string(raw)
            }
        }

        return .object(object)
    }

    private func execute() {
        errorMessage = nil
        executionResult = nil
        isRunning = true

        currentTask = Task {
            defer { isRunning = false }
            do {
                let arguments = try buildArguments()
                executionResult = try await tool.execute(arguments: arguments)
            } catch {
                errorMessage = AppCopy.errorMessage(error, in: language)
            }
        }
    }
}

extension NSItemProvider {
    // Begin loading while the drop callback still has access to the provider.
    func droppedFileURL() -> AsyncStream<URL> {
        AsyncStream { continuation in
            loadDataRepresentation(forTypeIdentifier: UTType.fileURL.identifier) { data, _ in
                defer { continuation.finish() }
                guard let data, let url = URL(dataRepresentation: data, relativeTo: nil), url.isFileURL else {
                    return
                }
                continuation.yield(url)
            }
        }
    }
}
