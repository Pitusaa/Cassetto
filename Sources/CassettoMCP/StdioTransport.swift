import Darwin
import Foundation

/// Line-delimited JSON-RPC transport over standard input/output.
public final class StdioTransport: MCPTransport, @unchecked Sendable {
    private let input: FileHandle
    private let output: FileHandle
    private var buffer = Data()

    public init(
        input: FileHandle = .standardInput,
        output: FileHandle = .standardOutput
    ) {
        self.input = input
        self.output = output
    }

    public func receive() async throws -> Data? {
        while true {
            if let newlineIndex = buffer.firstIndex(of: 0x0A) {
                let line = Data(buffer[..<newlineIndex])
                buffer.removeSubrange(...newlineIndex)

                let trimmed = trimWhitespace(line)
                if trimmed.isEmpty {
                    continue
                }
                return trimmed
            }

            let chunk = try readAvailableBytes()
            if chunk.isEmpty {
                if !buffer.isEmpty {
                    let remaining = trimWhitespace(buffer)
                    buffer.removeAll()
                    return remaining.isEmpty ? nil : remaining
                }
                return nil
            }
            buffer.append(chunk)
        }
    }

    public func send(_ data: Data) async throws {
        var payload = data
        payload.append(0x0A)
        try output.write(contentsOf: payload)
    }

    /// Reads whatever bytes are currently available from the file descriptor without waiting to fill 4096 bytes.
    private func readAvailableBytes() throws -> Data {
        var raw = [UInt8](repeating: 0, count: 4096)
        while true {
            let count = Darwin.read(input.fileDescriptor, &raw, raw.count)
            if count > 0 {
                return Data(raw[..<count])
            }
            if count == 0 {
                return Data()
            }
            if errno == EINTR {
                continue
            }
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
    }

    private func trimWhitespace(_ data: Data) -> Data {
        guard let string = String(data: data, encoding: .utf8) else {
            return data
        }
        return Data(string.trimmingCharacters(in: .whitespacesAndNewlines).utf8)
    }
}
