import CassettoCore
import Foundation

public struct MCPServer: Sendable {
    public let registry: ToolRegistry
    private let serverName: String
    private let serverVersion: String

    public init(
        registry: ToolRegistry,
        serverName: String = CassettoInfo.cliName,
        serverVersion: String = CassettoInfo.version
    ) {
        self.registry = registry
        self.serverName = serverName
        self.serverVersion = serverVersion
    }

    public func run(transport: any MCPTransport) async throws {
        while let incoming = try await transport.receive() {
            if let outgoing = await handleMessage(incoming) {
                try await transport.send(outgoing)
            }
        }
    }

    public func handleMessage(_ data: Data) async -> Data? {
        let request: JSONRPCRequest
        do {
            request = try JSONDecoder().decode(JSONRPCRequest.self, from: data)
        } catch {
            let response = JSONRPCResponse(
                id: nil,
                error: JSONRPCError(
                    code: JSONRPCError.parseError,
                    message: "Parse error: \(error.localizedDescription)"
                )
            )
            return encode(response)
        }

        guard let response = await handleRequest(request) else {
            return nil
        }
        return encode(response)
    }

    public func handleRequest(_ request: JSONRPCRequest) async -> JSONRPCResponse? {
        guard request.jsonrpc == MCPProtocol.jsonRPCVersion else {
            return JSONRPCResponse(
                id: request.id,
                error: JSONRPCError(
                    code: JSONRPCError.invalidRequest,
                    message: "Unsupported JSON-RPC version: \(request.jsonrpc)"
                )
            )
        }

        // Notifications have no id and expect no response.
        if request.id == nil && request.method.hasPrefix("notifications/") {
            return nil
        }

        switch request.method {
        case "initialize":
            let result: JSONValue = .object([
                "protocolVersion": .string(MCPProtocol.protocolVersion),
                "capabilities": .object([
                    "tools": .object([:])
                ]),
                "serverInfo": .object([
                    "name": .string(serverName),
                    "version": .string(serverVersion),
                ]),
            ])
            return JSONRPCResponse(id: request.id, result: result)

        case "ping":
            return JSONRPCResponse(id: request.id, result: .object([:]))

        case "tools/list":
            let tools = registry.allTools().map { tool -> JSONValue in
                .object([
                    "name": .string(tool.descriptor.mcpName),
                    "description": .string(tool.descriptor.summary),
                    "inputSchema": tool.descriptor.inputSchema.toJSONSchema(),
                ])
            }
            return JSONRPCResponse(
                id: request.id,
                result: .object(["tools": .array(tools)])
            )

        case "tools/call":
            return await handleToolCall(request)

        default:
            guard request.id != nil else { return nil }
            return JSONRPCResponse(
                id: request.id,
                error: JSONRPCError(
                    code: JSONRPCError.methodNotFound,
                    message: "Method not found: \(request.method)"
                )
            )
        }
    }

    private func handleToolCall(_ request: JSONRPCRequest) async -> JSONRPCResponse {
        guard let params = request.params?.objectValue,
            let name = params["name"]?.stringValue,
            !name.isEmpty
        else {
            return JSONRPCResponse(
                id: request.id,
                error: JSONRPCError(
                    code: JSONRPCError.invalidParams,
                    message: "Missing required 'name' parameter."
                )
            )
        }

        guard let tool = registry.tool(mcpName: name) ?? registry.tool(id: name) else {
            return JSONRPCResponse(
                id: request.id,
                error: JSONRPCError(
                    code: JSONRPCError.invalidParams,
                    message: "Unknown tool: \(name)"
                )
            )
        }

        let arguments = params["arguments"] ?? .object([:])

        do {
            let execution = try await tool.execute(arguments: arguments)
            let serializedPayload =
                (try? execution.payload.toJSONString(prettyPrinted: true)) ?? execution.summary
            let textContent =
                execution.summary.isEmpty ? serializedPayload : "\(execution.summary)\n\n\(serializedPayload)"

            return JSONRPCResponse(
                id: request.id,
                result: .object([
                    "content": .array([
                        .object([
                            "type": .string("text"),
                            "text": .string(textContent),
                        ])
                    ]),
                    "structuredContent": execution.payload,
                    "isError": .bool(false),
                ])
            )
        } catch {
            return JSONRPCResponse(
                id: request.id,
                result: .object([
                    "content": .array([
                        .object([
                            "type": .string("text"),
                            "text": .string(error.localizedDescription),
                        ])
                    ]),
                    "isError": .bool(true),
                ])
            )
        }
    }

    private func encode(_ response: JSONRPCResponse) -> Data? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try? encoder.encode(response)
    }
}
