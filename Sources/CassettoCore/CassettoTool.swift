import Foundation

public protocol ToolInput: Codable, Sendable {
    static var schema: ToolSchema { get }
}

public protocol ToolOutput: Codable, Sendable {
    var summary: String { get }
}

public protocol CassettoTool: Sendable {
    associatedtype Input: ToolInput
    associatedtype Output: ToolOutput

    static var descriptor: ToolDescriptor { get }
    func run(_ input: Input, context: ToolContext) async throws -> Output
}

public struct ToolExecutionResult: Codable, Sendable, Equatable {
    public let summary: String
    public let payload: JSONValue

    public init(summary: String, payload: JSONValue) {
        self.summary = summary
        self.payload = payload
    }
}

public struct AnyCassettoTool: Sendable, Identifiable {
    public var id: String { descriptor.id }
    public let descriptor: ToolDescriptor
    private let executor: @Sendable (JSONValue, ToolContext) async throws -> ToolExecutionResult

    public init<T: CassettoTool>(_ tool: T) {
        self.descriptor = T.descriptor
        self.executor = { arguments, context in
            let input: T.Input
            do {
                input = try arguments.decode(T.Input.self)
            } catch {
                throw ToolError.invalidInput(error.localizedDescription)
            }

            try context.checkCancellation()
            let output = try await tool.run(input, context: context)
            let payload = try JSONValue.from(output)
            return ToolExecutionResult(summary: output.summary, payload: payload)
        }
    }

    public func execute(
        arguments: JSONValue,
        context: ToolContext = ToolContext()
    ) async throws -> ToolExecutionResult {
        try await executor(arguments, context)
    }
}
