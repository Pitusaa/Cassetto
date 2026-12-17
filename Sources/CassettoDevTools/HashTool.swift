import CassettoCore
import CryptoKit
import Foundation

public struct HashTool: CassettoTool {
    public struct Input: ToolInput {
        public let algorithm: String?
        public let text: String?
        public let filePath: String?
        public let uppercase: Bool?

        public init(
            algorithm: String? = nil, text: String? = nil, filePath: String? = nil, uppercase: Bool? = nil
        ) {
            self.algorithm = algorithm
            self.text = text
            self.filePath = filePath
            self.uppercase = uppercase
        }

        public static let schema = ToolSchema(parameters: [
            ToolParameter(
                name: "algorithm", description: "Hash algorithm.",
                kind: .choice(["sha256", "sha512", "md5"]), isRequired: false, defaultValue: .string("sha256")
            ),
            ToolParameter(
                name: "text", description: "Text to hash.", kind: .multilineString, isRequired: false),
            ToolParameter(name: "filePath", description: "File to hash.", kind: .filePath, isRequired: false),
            ToolParameter(
                name: "uppercase", description: "Use uppercase hexadecimal.", kind: .boolean,
                isRequired: false, defaultValue: .bool(false)),
        ])
    }

    public struct Output: ToolOutput {
        public let digest: String
        public let algorithm: String
        public let byteCount: Int
        public var summary: String { digest }
    }

    public init() {}
    public static let descriptor = ToolDescriptor(
        id: "dev.hash", category: .developer, name: "Hash", summary: "Hash text or a file.",
        inputSchema: Input.schema)

    public func run(_ input: Input, context: ToolContext) async throws -> Output {
        guard (input.text != nil) != (input.filePath != nil) else {
            throw ToolError.invalidInput("Provide exactly one of text or filePath.")
        }
        let algorithm = input.algorithm ?? "sha256"
        guard ["sha256", "sha512", "md5"].contains(algorithm) else {
            throw ToolError.invalidInput("Unknown hash algorithm.")
        }
        var sha256 = SHA256()
        var sha512 = SHA512()
        var md5 = Insecure.MD5()
        var byteCount = 0
        func update(_ data: Data) {
            byteCount += data.count
            switch algorithm {
            case "sha256": sha256.update(data: data)
            case "sha512": sha512.update(data: data)
            default: md5.update(data: data)
            }
        }
        if let text = input.text {
            try context.checkCancellation()
            update(Data(text.utf8))
        } else if let path = input.filePath {
            let path = NSString(string: path).expandingTildeInPath
            var isDirectory: ObjCBool = false
            guard FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) else {
                throw ToolError.invalidInput("File does not exist.")
            }
            guard !isDirectory.boolValue else {
                throw ToolError.invalidInput("Choose a file, not a folder.")
            }
            let handle = try FileHandle(forReadingFrom: URL(fileURLWithPath: path))
            defer { try? handle.close() }
            while true {
                try context.checkCancellation()
                guard let chunk = try handle.read(upToCount: 65_536), !chunk.isEmpty else { break }
                update(chunk)
            }
        }
        let bytes: [UInt8]
        switch algorithm {
        case "sha256": bytes = Array(sha256.finalize())
        case "sha512": bytes = Array(sha512.finalize())
        default: bytes = Array(md5.finalize())
        }
        var digest = bytes.map { String(format: "%02x", $0) }.joined()
        if input.uppercase == true { digest = digest.uppercased() }
        return Output(digest: digest, algorithm: algorithm, byteCount: byteCount)
    }
}
