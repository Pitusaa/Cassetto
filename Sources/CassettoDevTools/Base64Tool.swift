import CassettoCore
import Foundation

public struct Base64Tool: CassettoTool {
    public struct Input: ToolInput {
        public let input: String
        public let action: String?
        public let urlSafe: Bool?
        public let omitPadding: Bool?

        public init(input: String, action: String? = nil, urlSafe: Bool? = nil, omitPadding: Bool? = nil) {
            self.input = input
            self.action = action
            self.urlSafe = urlSafe
            self.omitPadding = omitPadding
        }

        public static let schema = ToolSchema(parameters: [
            ToolParameter(name: "input", description: "Text to encode or decode.", kind: .multilineString),
            ToolParameter(
                name: "action", description: "Encode or decode.", kind: .choice(["encode", "decode"]),
                isRequired: false, defaultValue: .string("encode")),
            ToolParameter(
                name: "urlSafe", description: "Use the URL-safe alphabet.", kind: .boolean, isRequired: false,
                defaultValue: .bool(false)),
            ToolParameter(
                name: "omitPadding", description: "Omit padding when encoding.", kind: .boolean,
                isRequired: false, defaultValue: .bool(false)),
        ])
    }

    public struct Output: ToolOutput {
        public let result: String
        public var summary: String { result }
    }

    public init() {}
    public static let descriptor = ToolDescriptor(
        id: "dev.base64", category: .developer, name: "Base64", summary: "Encode or decode Base64 text.",
        inputSchema: Input.schema)

    public func run(_ input: Input, context: ToolContext) async throws -> Output {
        try context.checkCancellation()
        switch input.action ?? "encode" {
        case "encode":
            var result = Data(input.input.utf8).base64EncodedString()
            if input.urlSafe == true {
                result = result.replacingOccurrences(of: "+", with: "-").replacingOccurrences(
                    of: "/", with: "_")
            }
            if input.omitPadding == true { result = result.replacingOccurrences(of: "=", with: "") }
            return Output(result: result)
        case "decode":
            // Copied Base64 often has line breaks, and either alphabet is unambiguous when decoding.
            var encoded = input.input.filter { !$0.isWhitespace }
            if input.urlSafe == true, encoded.contains("+") || encoded.contains("/") {
                throw ToolError.invalidInput("Invalid Base64URL alphabet.")
            }
            encoded = encoded.replacingOccurrences(of: "-", with: "+").replacingOccurrences(
                of: "_", with: "/")
            let unpadded = encoded.trimmingCharacters(in: CharacterSet(charactersIn: "="))
            let padding = encoded.count - unpadded.count
            guard !unpadded.contains("="), !encoded.hasPrefix("="), padding <= 2,
                unpadded.utf8.count % 4 != 1,
                padding == 0 || (encoded.utf8.count % 4 == 0 && padding == (4 - unpadded.utf8.count % 4) % 4)
            else { throw ToolError.invalidInput("Invalid Base64 padding.") }
            encoded = unpadded + String(repeating: "=", count: (4 - unpadded.utf8.count % 4) % 4)
            guard let data = Data(base64Encoded: encoded) else {
                throw ToolError.invalidInput("The input contains characters that are not Base64.")
            }
            guard let result = String(data: data, encoding: .utf8) else {
                throw ToolError.invalidInput("The Base64 is valid, but it does not contain UTF-8 text.")
            }
            return Output(result: result)
        default:
            throw ToolError.invalidInput("Unknown Base64 action.")
        }
    }
}
