import CassettoCore
import Foundation

public enum MCPClientConfig {
    /// Generates a standard `mcpServers` JSON snippet compatible with Claude Desktop, Cursor, and similar clients.
    public static func snippet(executablePath: String = CassettoInfo.cliName) throws -> String {
        let config: JSONValue = .object([
            "mcpServers": .object([
                CassettoInfo.cliName: .object([
                    "command": .string(executablePath),
                    "args": .array([.string("mcp")]),
                ])
            ])
        ])
        return try config.toJSONString(prettyPrinted: true)
    }
}
