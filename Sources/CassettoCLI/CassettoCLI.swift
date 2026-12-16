import CassettoCore
import CassettoDevTools
import CassettoMCP
import CassettoPDFTools
import Foundation

@main
struct CassettoCLI {
    static func main() async {
        let exitCode = await run(arguments: Array(CommandLine.arguments.dropFirst()))
        exit(exitCode)
    }

    static func run(
        arguments: [String],
        registry: ToolRegistry = ToolRegistry(tools: DevToolsModule.allTools() + PDFToolsModule.allTools())
    ) async -> Int32 {
        guard let command = arguments.first else {
            printUsage()
            return 0
        }

        let rest = Array(arguments.dropFirst())

        switch command {
        case "-h", "--help", "help":
            printUsage()
            return 0

        case "-v", "--version", "version":
            print("\(CassettoInfo.cliName) \(CassettoInfo.version)")
            return 0

        case "list":
            return handleList(arguments: rest, registry: registry)

        case "run":
            return await handleRun(arguments: rest, registry: registry)

        case "mcp":
            return await handleMCP(arguments: rest, registry: registry)

        default:
            writeStderr("Unknown command: \(command)\n\n")
            printUsage()
            return 2
        }
    }

    private static func handleList(arguments: [String], registry: ToolRegistry) -> Int32 {
        let asJSON = arguments.contains("--json")
        let tools = registry.allTools()

        if asJSON {
            let items: [JSONValue] = tools.map { tool in
                .object([
                    "id": .string(tool.descriptor.id),
                    "mcpName": .string(tool.descriptor.mcpName),
                    "category": .string(tool.descriptor.category.rawValue),
                    "name": .string(tool.descriptor.name),
                    "summary": .string(tool.descriptor.summary),
                    "inputSchema": tool.descriptor.inputSchema.toJSONSchema(),
                ])
            }
            do {
                let output = try JSONValue.array(items).toJSONString(prettyPrinted: true)
                print(output)
                return 0
            } catch {
                writeStderr("Error: \(error.localizedDescription)\n")
                return 1
            }
        }

        if tools.isEmpty {
            print("No tools registered yet.")
            return 0
        }

        for tool in tools {
            print("\(tool.descriptor.id)\t[\(tool.descriptor.category.rawValue)]\t\(tool.descriptor.summary)")
        }
        return 0
    }

    private static func handleRun(arguments: [String], registry: ToolRegistry) async -> Int32 {
        guard let toolID = arguments.first, !toolID.hasPrefix("-") else {
            writeStderr("Usage: \(CassettoInfo.cliName) run <tool-id> [--json <json-object | ->]\n")
            return 2
        }

        var jsonPayload: JSONValue = .object([:])
        let options = Array(arguments.dropFirst())
        if let jsonFlagIndex = options.firstIndex(of: "--json") {
            let valueIndex = options.index(after: jsonFlagIndex)
            guard valueIndex < options.endIndex else {
                writeStderr("Missing value for --json\n")
                return 2
            }
            let raw = options[valueIndex]
            do {
                let rawString: String
                if raw == "-" {
                    let stdinData = FileHandle.standardInput.readDataToEndOfFile()
                    rawString = String(data: stdinData, encoding: .utf8) ?? ""
                } else {
                    rawString = raw
                }
                jsonPayload = try JSONValue.parse(rawString)
            } catch {
                writeStderr("Error: \(error.localizedDescription)\n")
                return 2
            }
        }

        do {
            let result = try await registry.execute(toolID: toolID, arguments: jsonPayload)
            let formatted = try result.payload.toJSONString(prettyPrinted: true)
            print(formatted)
            return 0
        } catch {
            writeStderr("Error: \(error.localizedDescription)\n")
            return 1
        }
    }

    private static func handleMCP(arguments: [String], registry: ToolRegistry) async -> Int32 {
        if let subcommand = arguments.first {
            if subcommand == "config" {
                var path = CassettoInfo.cliName
                if let pathFlagIndex = arguments.firstIndex(of: "--path") {
                    let valueIndex = arguments.index(after: pathFlagIndex)
                    if valueIndex < arguments.endIndex {
                        path = arguments[valueIndex]
                    }
                }
                do {
                    print(try MCPClientConfig.snippet(executablePath: path))
                    return 0
                } catch {
                    writeStderr("Error: \(error.localizedDescription)\n")
                    return 1
                }
            } else {
                writeStderr("Unknown mcp subcommand: \(subcommand)\n")
                return 2
            }
        }

        let server = MCPServer(registry: registry)
        let transport = StdioTransport()
        do {
            try await server.run(transport: transport)
            return 0
        } catch {
            writeStderr("MCP server error: \(error.localizedDescription)\n")
            return 1
        }
    }

    private static func printUsage() {
        print(
            """
            \(CassettoInfo.name) (\(CassettoInfo.version)) — Local macOS utility suite, CLI, and MCP server

            Usage:
              \(CassettoInfo.cliName) list [--json]                  List available tools
              \(CassettoInfo.cliName) run <tool-id> [--json <json>]  Execute a tool with JSON arguments
              \(CassettoInfo.cliName) mcp                            Start local MCP server over stdio
              \(CassettoInfo.cliName) mcp config [--path <bin>]      Print MCP client configuration JSON
              \(CassettoInfo.cliName) --version                      Show version
              \(CassettoInfo.cliName) --help                         Show this help
            """
        )
    }

    private static func writeStderr(_ message: String) {
        if let data = message.data(using: .utf8) {
            FileHandle.standardError.write(data)
        }
    }
}
