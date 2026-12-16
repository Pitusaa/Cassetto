import CassettoCore
import CassettoMCP
import Foundation
import Testing

private struct ReverseInput: ToolInput {
    let value: String

    static let schema = ToolSchema(parameters: [
        ToolParameter(
            name: "value",
            description: "String to reverse.",
            kind: .string,
            isRequired: true
        )
    ])
}

private struct ReverseOutput: ToolOutput {
    let reversed: String
    var summary: String { "Reversed string." }
}

private struct ReverseTool: CassettoTool {
    static let descriptor = ToolDescriptor(
        id: "dev.reverse",
        category: .developer,
        name: "Reverse",
        summary: "Reverses a string.",
        inputSchema: ReverseInput.schema
    )

    func run(_ input: ReverseInput, context: ToolContext) async throws -> ReverseOutput {
        ReverseOutput(reversed: String(input.value.reversed()))
    }
}

@Suite("CassettoMCP Server")
struct MCPServerTests {
    @Test("Handles initialize, notifications/initialized, tools/list, and tools/call")
    func fullMCPLifecycle() async throws {
        var registry = ToolRegistry()
        registry.register(ReverseTool())
        let server = MCPServer(registry: registry)

        let initResponse = await server.handleRequest(
            JSONRPCRequest(id: .integer(1), method: "initialize")
        )
        #expect(initResponse?.error == nil)
        #expect(
            initResponse?.result?.objectValue?["protocolVersion"]
                == .string(MCPProtocol.protocolVersion)
        )

        let notificationResponse = await server.handleRequest(
            JSONRPCRequest(id: nil, method: "notifications/initialized")
        )
        #expect(notificationResponse == nil)

        let listResponse = await server.handleRequest(
            JSONRPCRequest(id: .integer(2), method: "tools/list")
        )
        let listedTools = listResponse?.result?.objectValue?["tools"]?.arrayValue
        #expect(listedTools?.count == 1)
        #expect(listedTools?.first?.objectValue?["name"] == .string("dev_reverse"))

        let callResponse = await server.handleRequest(
            JSONRPCRequest(
                id: .integer(3),
                method: "tools/call",
                params: .object([
                    "name": .string("dev_reverse"),
                    "arguments": .object(["value": .string("cassetto")]),
                ])
            )
        )
        let resultObject = callResponse?.result?.objectValue
        #expect(resultObject?["isError"] == .bool(false))
        #expect(
            resultObject?["structuredContent"]
                == .object(["reversed": .string("ottessac")])
        )
    }

    @Test("Returns tool-level error when arguments are invalid")
    func toolCallInvalidArguments() async {
        var registry = ToolRegistry()
        registry.register(ReverseTool())
        let server = MCPServer(registry: registry)

        let response = await server.handleRequest(
            JSONRPCRequest(
                id: .string("req-1"),
                method: "tools/call",
                params: .object([
                    "name": .string("dev_reverse"),
                    "arguments": .object([:]),
                ])
            )
        )

        #expect(response?.error == nil)
        #expect(response?.result?.objectValue?["isError"] == .bool(true))
    }

    @Test("Returns methodNotFound for unknown methods")
    func unknownMethod() async {
        let server = MCPServer(registry: ToolRegistry())
        let response = await server.handleRequest(
            JSONRPCRequest(id: .integer(99), method: "unknown/method")
        )
        #expect(response?.error?.code == JSONRPCError.methodNotFound)
    }

    @Test("StdioTransport responds immediately while stdin remains open")
    func interactiveStdioRespondsWithoutEOF() async throws {
        let clientToServer = Pipe()
        let serverToClient = Pipe()

        var registry = ToolRegistry()
        registry.register(ReverseTool())
        let server = MCPServer(registry: registry)
        let transport = StdioTransport(
            input: clientToServer.fileHandleForReading,
            output: serverToClient.fileHandleForWriting
        )

        let serverTask = Task {
            try await server.run(transport: transport)
        }

        let responseTransport = StdioTransport(
            input: serverToClient.fileHandleForReading,
            output: FileHandle.nullDevice
        )

        // Send initialize WITHOUT closing stdin
        let initRequest = Data(#"{"jsonrpc":"2.0","id":1,"method":"initialize"}"#.utf8) + Data([0x0A])
        try clientToServer.fileHandleForWriting.write(contentsOf: initRequest)

        let initReplyData = try await responseTransport.receive()
        let initReply = try #require(initReplyData)
        let initResponse = try JSONDecoder().decode(JSONRPCResponse.self, from: initReply)
        #expect(initResponse.id == .integer(1))
        #expect(
            initResponse.result?.objectValue?["protocolVersion"]
                == .string(MCPProtocol.protocolVersion)
        )

        // Send a second request on the same open stream
        let pingRequest = Data(#"{"jsonrpc":"2.0","id":2,"method":"ping"}"#.utf8) + Data([0x0A])
        try clientToServer.fileHandleForWriting.write(contentsOf: pingRequest)

        let pingReplyData = try await responseTransport.receive()
        let pingReply = try #require(pingReplyData)
        let pingResponse = try JSONDecoder().decode(JSONRPCResponse.self, from: pingReply)
        #expect(pingResponse.id == .integer(2))
        #expect(pingResponse.error == nil)

        try clientToServer.fileHandleForWriting.close()
        try await serverTask.value
    }
}
