import CassettoCore
import Foundation
import Testing

private struct EchoInput: ToolInput {
    let text: String
    let uppercase: Bool?

    static let schema = ToolSchema(parameters: [
        ToolParameter(
            name: "text",
            title: "Text",
            description: "Text to echo back.",
            kind: .string,
            isRequired: true
        ),
        ToolParameter(
            name: "uppercase",
            title: "Uppercase",
            description: "Convert text to uppercase.",
            kind: .boolean,
            isRequired: false,
            defaultValue: .bool(false)
        ),
    ])
}

private struct EchoOutput: ToolOutput {
    let echoed: String
    var summary: String { "Echoed \(echoed.count) characters." }
}

private struct EchoTool: CassettoTool {
    static let descriptor = ToolDescriptor(
        id: "dev.echo",
        category: .developer,
        name: "Echo",
        summary: "Returns the provided text.",
        keywords: ["sample", "test"],
        inputSchema: EchoInput.schema
    )

    func run(_ input: EchoInput, context: ToolContext) async throws -> EchoOutput {
        try context.checkCancellation()
        let result = (input.uppercase ?? false) ? input.text.uppercased() : input.text
        return EchoOutput(echoed: result)
    }
}

@Suite("CassettoCore ToolRegistry and Schema")
struct ToolRegistryTests {
    @Test("Registers, searches, and executes a typed tool")
    func registerAndExecuteTool() async throws {
        var registry = ToolRegistry()
        registry.register(EchoTool())

        #expect(registry.allTools().count == 1)
        #expect(registry.tool(id: "dev.echo") != nil)
        #expect(registry.tool(mcpName: "dev_echo") != nil)
        #expect(registry.search("sample").count == 1)
        #expect(registry.search("nonexistent").isEmpty)

        let result = try await registry.execute(
            toolID: "dev.echo",
            arguments: .object([
                "text": .string("hello"),
                "uppercase": .bool(true),
            ])
        )

        #expect(result.summary == "Echoed 5 characters.")
        #expect(result.payload == .object(["echoed": .string("HELLO")]))
    }

    @Test("Generates JSON Schema with required fields and defaults")
    func jsonSchemaGeneration() {
        let schema = EchoInput.schema.toJSONSchema()
        let object = schema.objectValue

        #expect(object?["type"] == .string("object"))
        #expect(object?["additionalProperties"] == .bool(false))
        #expect(object?["required"] == .array([.string("text")]))

        let properties = object?["properties"]?.objectValue
        #expect(properties?["text"]?.objectValue?["type"] == .string("string"))
        #expect(properties?["uppercase"]?.objectValue?["default"] == .bool(false))
    }

    @Test("Returns invalidInput on missing required field")
    func invalidInputError() async {
        var registry = ToolRegistry()
        registry.register(EchoTool())

        do {
            _ = try await registry.execute(toolID: "dev.echo", arguments: .object([:]))
            Issue.record("Expected ToolError.invalidInput")
        } catch let error as ToolError {
            if case .invalidInput = error {
                // Expected
            } else {
                Issue.record("Unexpected ToolError: \(error)")
            }
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
    }
}
