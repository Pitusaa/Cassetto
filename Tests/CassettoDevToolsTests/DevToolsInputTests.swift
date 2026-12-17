import CassettoCore
import Foundation
import Testing

@testable import CassettoDevTools

/// Inputs people actually paste: wrapped, quoted, incomplete, or simply wrong.
@Suite("Developer tools with pasted input")
struct DevToolsInputTests {
    private let context = ToolContext()

    private func encoded(_ text: String) -> String {
        Data(text.utf8).base64EncodedString().replacingOccurrences(of: "=", with: "")
    }

    @Test(arguments: ["aG9sYQ==\n", " aG9s\r\nYQ== ", "aG9sYQ"])
    func base64IgnoresWhitespace(input: String) async throws {
        let output = try await Base64Tool().run(.init(input: input, action: "decode"), context: context)
        #expect(output.result == "hola")
    }

    @Test func base64DecodesURLAlphabetWithoutOption() async throws {
        let output = try await Base64Tool().run(.init(input: "4L-_", action: "decode"), context: context)
        #expect(output.result == "\u{0FFF}")
    }

    @Test(arguments: ["1e300", "-1e30", "100000000000000000", "1900000000000"])
    func jwtRejectsImpossibleDates(expiration: String) async {
        let token = "\(encoded("{}")).\(encoded("{\"exp\":\(expiration)}"))."
        await #expect(throws: ToolError.self) {
            try await JWTTool().run(.init(token: token), context: context)
        }
    }

    @Test func jwtKeepsOrderAndLongNumbers() async throws {
        let token = "\(encoded("{}")).\(encoded(#"{"z":12345678901234567890,"a":1.10}"#))."
        let output = try await JWTTool().run(.init(token: token), context: context)
        #expect(output.payloadText == "{\n  \"z\": 12345678901234567890,\n  \"a\": 1.10\n}")
    }

    @Test(arguments: ["\"%@\"", "Authorization: Bearer %@", " bearer  %@\n"])
    func jwtIgnoresWhatSurroundsTheToken(format: String) async throws {
        let token = "\(encoded("{}")).\n\(encoded(#"{"sub":"me"}"#))."
        let input = format.replacingOccurrences(of: "%@", with: token)
        let output = try await JWTTool().run(.init(token: input), context: context)
        #expect(output.subject == "me")
    }

    @Test(arguments: [
        ("2024-01-15 10:30:00", "2024-01-15T09:30:00Z"),
        ("2024-07-15T10:30", "2024-07-15T08:30:00Z"),
        ("2024-01-15 10:30:00.5+02:00", "2024-01-15T08:30:00.500Z"),
        ("2024-01-15 10:30:00 UTC", "2024-01-15T10:30:00Z"),
        ("15 Jan 24 10:30:00 +0000", "2024-01-15T10:30:00Z"),
    ])
    func timestampReadsCommonDates(input: String, expected: String) async throws {
        let output = try await TimestampTool().run(
            .init(input: input, timezone: "Europe/Madrid"), context: context)
        #expect(output.iso8601UTC == expected)
    }

    @Test(arguments: ["2023-02-29", "2024-04-31T10:00:00Z", "2024-01-15T24:00:00Z"])
    func timestampRejectsDatesThatDoNotExist(input: String) async {
        await #expect(throws: ToolError.self) {
            try await TimestampTool().run(.init(input: input), context: context)
        }
    }

    @Test func uuidVersion7BatchIsSorted() async throws {
        let output = try await UUIDTool().run(.init(version: "v7", count: 100), context: context)
        #expect(output.uuids == output.uuids.sorted())
    }
}
