import Foundation

/// Abstraction over MCP wire transports (stdio today, Streamable HTTP later).
public protocol MCPTransport: Sendable {
    func receive() async throws -> Data?
    func send(_ data: Data) async throws
}
