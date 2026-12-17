import CassettoCore
import Foundation

public struct UUIDTool: CassettoTool {
    public struct Input: ToolInput {
        public let version: String?
        public let count: Int?
        public let uppercase: Bool?

        public init(version: String? = nil, count: Int? = nil, uppercase: Bool? = nil) {
            self.version = version
            self.count = count
            self.uppercase = uppercase
        }

        public static let schema = ToolSchema(parameters: [
            ToolParameter(
                name: "version", description: "UUID version.", kind: .choice(["v4", "v7"]), isRequired: false,
                defaultValue: .string("v4")),
            ToolParameter(
                name: "count", description: "Number of UUIDs (1–100).", kind: .integer, isRequired: false,
                defaultValue: .integer(1)),
            ToolParameter(
                name: "uppercase", description: "Use uppercase characters.", kind: .boolean,
                isRequired: false, defaultValue: .bool(false)),
        ])
    }

    public struct Output: ToolOutput {
        public let uuids: [String]
        public let version: String
        public let count: Int
        public var summary: String { uuids.joined(separator: "\n") }
    }

    public init() {}
    public static let descriptor = ToolDescriptor(
        id: "dev.uuid", category: .developer, name: "UUID", summary: "Generate UUIDs.",
        inputSchema: Input.schema)

    public func run(_ input: Input, context: ToolContext) async throws -> Output {
        let version = input.version ?? "v4"
        let count = input.count ?? 1
        guard ["v4", "v7"].contains(version) else { throw ToolError.invalidInput("Unknown UUID version.") }
        guard (1...100).contains(count) else {
            throw ToolError.invalidInput("Count must be between 1 and 100.")
        }
        var uuids: [String] = []
        for _ in 0..<count {
            try context.checkCancellation()
            var value = UUID().uuidString
            if version == "v7" {
                var bytes = withUnsafeBytes(of: UUID().uuid) { Array($0) }
                let milliseconds = UInt64(Date().timeIntervalSince1970 * 1000)
                for index in 0..<6 {
                    bytes[index] = UInt8(truncatingIfNeeded: milliseconds >> (8 * (5 - index)))
                }
                bytes[6] = (bytes[6] & 0x0f) | 0x70
                bytes[8] = (bytes[8] & 0x3f) | 0x80
                let hex = bytes.map { String(format: "%02x", $0) }.joined()
                let chars = Array(hex)
                value =
                    "\(String(chars[0..<8]))-\(String(chars[8..<12]))-\(String(chars[12..<16]))-\(String(chars[16..<20]))-\(String(chars[20..<32]))"
            }
            uuids.append(input.uppercase == true ? value.uppercased() : value.lowercased())
        }
        // Version 7 promises creation order, but one batch usually shares the same millisecond.
        if version == "v7" { uuids.sort() }
        return Output(uuids: uuids, version: version, count: count)
    }
}
