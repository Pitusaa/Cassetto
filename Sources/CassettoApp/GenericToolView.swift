import CassettoCore
import SwiftUI

struct GenericToolView: View {
    let tool: AnyCassettoTool

    @State private var stringValues: [String: String] = [:]
    @State private var boolValues: [String: Bool] = [:]
    @State private var isRunning = false
    @State private var outputText = ""
    @State private var errorMessage: String?
    @State private var currentTask: Task<Void, Never>?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                Divider()
                parametersForm
                actionBar
                resultSection
            }
            .padding(24)
        }
        .onAppear(perform: initializeDefaults)
        .onDisappear { currentTask?.cancel() }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(tool.descriptor.name)
                    .font(.title2.weight(.semibold))
                Spacer()
                Text(tool.descriptor.id)
                    .font(.caption.monospaced())
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(.quaternary, in: Capsule())
            }
            Text(tool.descriptor.summary)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var parametersForm: some View {
        if tool.descriptor.inputSchema.parameters.isEmpty {
            Text("This tool takes no input parameters.")
                .foregroundStyle(.secondary)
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
        VStack(alignment: .leading, spacing: 4) {
            switch parameter.kind {
            case .boolean:
                Toggle(
                    parameter.title,
                    isOn: Binding(
                        get: { boolValues[parameter.name] ?? false },
                        set: { boolValues[parameter.name] = $0 }
                    )
                )
            case .choice(let options):
                Picker(
                    parameter.title,
                    selection: Binding(
                        get: { stringValues[parameter.name] ?? options.first ?? "" },
                        set: { stringValues[parameter.name] = $0 }
                    )
                ) {
                    ForEach(options, id: \.self) { option in
                        Text(option).tag(option)
                    }
                }
            case .multilineString:
                Text(parameter.title).font(.headline)
                TextEditor(
                    text: Binding(
                        get: { stringValues[parameter.name] ?? "" },
                        set: { stringValues[parameter.name] = $0 }
                    )
                )
                .font(.body.monospaced())
                .frame(minHeight: 100)
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(.separator, lineWidth: 1)
                )
            default:
                Text(parameter.title).font(.headline)
                TextField(
                    parameter.description,
                    text: Binding(
                        get: { stringValues[parameter.name] ?? "" },
                        set: { stringValues[parameter.name] = $0 }
                    )
                )
                .textFieldStyle(.roundedBorder)
            }

            Text(parameter.description)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var actionBar: some View {
        HStack {
            Button(action: execute) {
                Label(isRunning ? "Running..." : "Run Tool", systemImage: "play.fill")
            }
            .buttonStyle(.borderedProminent)
            .disabled(isRunning)

            if isRunning {
                Button("Cancel", role: .destructive) {
                    currentTask?.cancel()
                }
                ProgressView()
                    .controlSize(.small)
            }
        }
    }

    @ViewBuilder
    private var resultSection: some View {
        if let errorMessage {
            GroupBox("Error") {
                Text(errorMessage)
                    .foregroundStyle(.red)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
            }
        }

        if !outputText.isEmpty {
            GroupBox("Output") {
                Text(outputText)
                    .font(.body.monospaced())
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
            }
        }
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
        outputText = ""
        isRunning = true

        currentTask = Task {
            defer { isRunning = false }
            do {
                let arguments = try buildArguments()
                let result = try await tool.execute(arguments: arguments)
                outputText = try result.payload.toJSONString(prettyPrinted: true)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}
