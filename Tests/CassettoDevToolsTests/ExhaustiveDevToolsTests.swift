import CassettoCore
import Foundation
import Testing

@testable import CassettoDevTools

// MARK: - Helpers

private func expectInvalidInput(
    containing fragment: String? = nil,
    sourceLocation: SourceLocation = #_sourceLocation,
    _ body: () async throws -> Void
) async {
    do {
        try await body()
        Issue.record("Expected ToolError.invalidInput to be thrown", sourceLocation: sourceLocation)
    } catch let ToolError.invalidInput(message) {
        if let fragment {
            #expect(message.contains(fragment), "message: \(message)", sourceLocation: sourceLocation)
        }
    } catch {
        Issue.record("Unexpected error: \(error)", sourceLocation: sourceLocation)
    }
}

private func base64URL(_ text: String) -> String {
    Data(text.utf8).base64EncodedString()
        .replacingOccurrences(of: "+", with: "-")
        .replacingOccurrences(of: "/", with: "_")
        .replacingOccurrences(of: "=", with: "")
}

private func makeJWT(header: String = #"{"alg":"HS256","typ":"JWT"}"#, payload: String) -> String {
    "\(base64URL(header)).\(base64URL(payload)).c2lnbmF0dXJl"
}

private let fixedNow = Date(timeIntervalSince1970: 1_700_000_000)  // 2023-11-14T22:13:20Z

// MARK: - JSONTool

@Suite("JSONTool")
struct JSONToolTests {
    let tool = JSONTool()

    func run(_ input: JSONToolInput) async throws -> JSONToolOutput {
        try await tool.run(input, context: ToolContext())
    }

    @Test("Descriptor metadata")
    func descriptor() {
        #expect(JSONTool.descriptor.id == "dev.json")
        #expect(JSONTool.descriptor.category == .developer)
        let names = JSONTool.descriptor.inputSchema.parameters.map(\.name)
        #expect(names == ["input", "action", "indent", "sortKeys"])
    }

    @Test("Formats with default 2-space indent and preserves key order")
    func formatDefault() async throws {
        let result = try await run(JSONToolInput(input: #"{"b":1,"a":[true,null,"x"],"c":{}}"#))
        #expect(result.valid)
        #expect(result.action == "format")
        #expect(
            result.output == """
                {
                  "b": 1,
                  "a": [
                    true,
                    null,
                    "x"
                  ],
                  "c": {}
                }
                """)
    }

    @Test("Formats with 4-space indent and sorted keys, recursively")
    func formatIndentSorted() async throws {
        let result = try await run(
            JSONToolInput(input: #"{"z":{"y":1,"x":2},"a":[]}"#, indent: 4, sortKeys: true))
        #expect(
            result.output == """
                {
                    "a": [],
                    "z": {
                        "x": 2,
                        "y": 1
                    }
                }
                """)
    }

    @Test("Minifies whitespace and keeps forward slashes and Unicode unescaped")
    func minify() async throws {
        let input = """
            {
              "url" : "https://example.com/a\\/b",
              "emoji": "caf\\u00e9 🎉",
              "esc": "line\\nbreak\\t\\"q\\"\\u0001"
            }
            """
        let result = try await run(JSONToolInput(input: input, action: "minify"))
        let expected =
            #"{"url":"https://example.com/a/b","emoji":"café 🎉","#
            + #""esc":"line\nbreak\t\"q\"\u0001"}"#
        #expect(result.output == expected)
    }

    @Test("Preserves numeric literals exactly")
    func numbersPreserved() async throws {
        let input = "[1.0, -0, 12345678901234567890123, 1e10, 2.5E-3]"
        let result = try await run(JSONToolInput(input: input, action: "minify"))
        #expect(result.output == "[1.0,-0,12345678901234567890123,1e10,2.5E-3]")
    }

    @Test("Handles scalar roots, BOM, and surrogate pairs")
    func scalarsAndSurrogates() async throws {
        let scalar = try await run(JSONToolInput(input: "  \"hi\"  "))
        #expect(scalar.output == "\"hi\"")
        let bom = try await run(JSONToolInput(input: "\u{FEFF}null", action: "minify"))
        #expect(bom.output == "null")
        let pair = try await run(JSONToolInput(input: #"["\ud83d\ude00"]"#, action: "minify"))
        #expect(pair.output == "[\"😀\"]")
    }

    @Test("Sorting keeps duplicate keys")
    func duplicateKeys() async throws {
        let result = try await run(
            JSONToolInput(input: #"{"b":1,"a":2,"b":3}"#, action: "minify", sortKeys: true))
        #expect(result.output == #"{"a":2,"b":1,"b":3}"#)
    }

    @Test("Validate reports valid JSON without output")
    func validateValid() async throws {
        let result = try await run(JSONToolInput(input: #"{"a": [1, 2]}"#, action: "validate"))
        #expect(result == JSONToolOutput(action: "validate", valid: true))
        #expect(result.summary == "Valid JSON.")
    }

    @Test(
        "Validate returns line and column diagnostics",
        arguments: [
            ("{\n  \"a\": 1,\n  \"b\": tru\n}", 3, 8),  // bad literal
            ("{\n  \"a\": 1,\n}", 3, 1),  // trailing comma in object
            ("[1, 2,]", 1, 7),  // trailing comma in array
            ("{\"a\" 1}", 1, 6),  // missing colon
            ("{'a': 1}", 1, 2),  // single quotes
            ("", 1, 1),  // empty
            ("[1, 2", 1, 6),  // unexpected EOF
            ("{\"a\": 01}", 1, 8),  // leading zero
            ("{\"a\": 1} x", 1, 10),  // trailing content
            ("\"abc", 1, 1),  // unterminated string
            ("{\"é\": x}", 1, 7),  // column counts scalars, not bytes
            ("[1,\r\n 2,\r\n x]", 3, 2),  // CRLF line endings
            ("[\"bad \\q\"]", 1, 7),  // invalid escape
            ("[\"\\ud800\"]", 1, 3),  // lone surrogate
            ("[1.]", 1, 4),  // missing fraction digits
            ("[-]", 1, 3),  // lone minus
        ] as [(String, Int, Int)]
    )
    func validateDiagnostics(input: String, line: Int, column: Int) async throws {
        let result = try await run(JSONToolInput(input: input, action: "validate"))
        #expect(!result.valid)
        #expect(result.output == nil)
        #expect(result.errorMessage?.isEmpty == false)
        #expect(result.line == line)
        #expect(result.column == column)
    }

    @Test("Raw control character in string is rejected")
    func controlCharacter() async throws {
        let result = try await run(JSONToolInput(input: "[\"a\tb\"]", action: "validate"))
        #expect(!result.valid)
        #expect(result.column == 4)
    }

    @Test("Format and minify throw invalidInput with position")
    func formatThrows() async {
        await expectInvalidInput(containing: "line 2, column 8") {
            _ = try await run(JSONToolInput(input: "{\n  \"a\": }"))
        }
        await expectInvalidInput(containing: "line 1, column 5") {
            _ = try await run(JSONToolInput(input: "[1, ", action: "minify"))
        }
    }

    @Test("Handles nesting up to the limit and rejects deeper input without crashing")
    func deepNesting() async throws {
        func nested(_ depth: Int) -> String {
            String(repeating: "[", count: depth) + String(repeating: "]", count: depth)
        }
        let limit = JSONDocumentParser.maximumDepth
        #expect(limit == 512)

        let ok = try await run(JSONToolInput(input: nested(limit), action: "minify"))
        #expect(ok.output == nested(limit))
        let formatted = try await run(JSONToolInput(input: nested(limit)))
        #expect(formatted.valid)

        for depth in [limit + 1, 10_000] {
            let result = try await run(
                JSONToolInput(input: nested(depth), action: "validate"))
            #expect(!result.valid)
            #expect(result.errorMessage?.contains("nesting") == true)
        }

        // Same path as CLI/MCP: through the type-erased wrapper.
        let erased = try await AnyCassettoTool(tool).execute(
            arguments: .object(["input": .string(nested(limit)), "action": .string("minify")]))
        #expect(erased.payload.objectValue?["output"] == .string(nested(limit)))
    }

    @Test("Invalid parameters are rejected", arguments: [0, 9, -1])
    func invalidIndent(indent: Int) async {
        await expectInvalidInput(containing: "indent") {
            _ = try await run(JSONToolInput(input: "{}", indent: indent))
        }
    }

    @Test("Unknown action is rejected; action is case-insensitive")
    func actions() async throws {
        await expectInvalidInput(containing: "Unknown action") {
            _ = try await run(JSONToolInput(input: "{}", action: "prettify"))
        }
        let upper = try await run(JSONToolInput(input: "[ 1 ]", action: "MINIFY"))
        #expect(upper.output == "[1]")
    }

    @Test("Executes through AnyCassettoTool with JSON arguments")
    func anyToolExecution() async throws {
        let result = try await AnyCassettoTool(tool).execute(
            arguments: .object(["input": .string(#"{"a":1}"#), "action": .string("minify")]))
        #expect(result.payload.objectValue?["output"] == .string(#"{"a":1}"#))
        #expect(result.payload.objectValue?["valid"] == .bool(true))
    }
}

// MARK: - JWTTool

@Suite("JWTTool")
struct JWTToolTests {
    let tool = JWTTool(now: { fixedNow })

    func run(_ input: JWTToolInput) async throws -> JWTToolOutput {
        try await tool.run(input, context: ToolContext())
    }

    @Test("Descriptor metadata")
    func descriptor() {
        #expect(JWTTool.descriptor.id == "dev.jwt")
        #expect(JWTTool.descriptor.category == .developer)
    }

    @Test("Decodes the canonical jwt.io token with Bearer prefix and whitespace")
    func decodesCanonical() async throws {
        let token =
            "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9"
            + ".eyJzdWIiOiIxMjM0NTY3ODkwIiwibmFtZSI6IkpvaG4gRG9lIiwiaWF0IjoxNTE2MjM5MDIyfQ"
            + ".SflKxwRJSMeKKF2QT4fwpMeJf36POk6yJV_adQssw5c"
        let result = try await run(JWTToolInput(token: "  Bearer \(token)\n"))
        #expect(result.algorithm == "HS256")
        #expect(result.type == "JWT")
        #expect(result.subject == "1234567890")
        #expect(result.payload.objectValue?["name"] == .string("John Doe"))
        #expect(result.issuedAt == "2018-01-18T01:30:22Z")
        #expect(result.issuedAtUnix == 1_516_239_022)
        #expect(result.expiresAt == nil)
        #expect(result.status == "no_expiration")
        #expect(result.signatureVerified == false)
        #expect(result.note.contains("not performed"))
        #expect(result.signature == "SflKxwRJSMeKKF2QT4fwpMeJf36POk6yJV_adQssw5c")
        #expect(result.summary.contains("NOT verified"))
    }

    @Test("Extracts all standard claims, with string audience")
    func standardClaims() async throws {
        let payload =
            #"{"iss":"https://issuer.example","sub":"user-1","aud":"api","jti":"abc","#
            + #""iat":1699990000,"nbf":1699990000,"exp":1700003600}"#
        let result = try await run(JWTToolInput(token: makeJWT(payload: payload)))
        #expect(result.issuer == "https://issuer.example")
        #expect(result.audience == ["api"])
        #expect(result.jwtID == "abc")
        #expect(result.notBefore == "2023-11-14T19:26:40Z")
        #expect(result.expiresAt == "2023-11-14T23:13:20Z")
        #expect(result.expiresAtUnix == 1_700_003_600)
        #expect(result.status == "valid")
    }

    @Test("Array audience")
    func arrayAudience() async throws {
        let result = try await run(
            JWTToolInput(token: makeJWT(payload: #"{"aud":["a","b"],"exp":1800000000}"#)))
        #expect(result.audience == ["a", "b"])
    }

    @Test(
        "Computes status against the injected clock",
        arguments: [
            (#"{"exp":1699999999}"#, "expired"),
            (#"{"exp":1700000000}"#, "expired"),  // exp is exclusive
            (#"{"exp":1700000001}"#, "valid"),
            (#"{"nbf":1700000100,"exp":1800000000}"#, "not_yet_valid"),
            (#"{"nbf":1700000000}"#, "no_expiration"),
            (#"{"sub":"x"}"#, "no_expiration"),
            (#"{"exp":1700000000.5}"#, "valid"),  // fractional NumericDate
        ] as [(String, String)]
    )
    func status(payload: String, expected: String) async throws {
        let result = try await run(JWTToolInput(token: makeJWT(payload: payload)))
        #expect(result.status == expected)
    }

    @Test("Accepts unsigned tokens (alg none, empty signature) and padded segments")
    func unsignedAndPadded() async throws {
        let unsigned = "\(base64URL(#"{"alg":"none"}"#)).\(base64URL(#"{"a":1}"#))."
        let result = try await run(JWTToolInput(token: unsigned))
        #expect(result.algorithm == "none")
        #expect(result.signature.isEmpty)

        let padded = Data(#"{"alg":"none"}"#.utf8).base64EncodedString()
        #expect(padded.hasSuffix("="))
        let paddedResult = try await run(
            JWTToolInput(token: "\(padded).\(base64URL("{}")).c2ln"))
        #expect(paddedResult.algorithm == "none")
    }

    @Test(
        "Rejects malformed tokens",
        arguments: [
            ("", "empty"),
            ("Bearer   ", "empty"),
            ("abc", "3 dot-separated"),
            ("a.b", "3 dot-separated"),
            ("a.b.c.d.e", "JWE"),
            (".\(base64URL("{}")).sig", "header segment is empty"),
            ("\(base64URL("{}"))..sig", "payload segment is empty"),
            ("!!!.\(base64URL("{}")).sig", "Base64URL"),
            ("\(base64URL("not json")).\(base64URL("{}")).sig", "header is not valid JSON"),
            ("\(base64URL("{}")).\(base64URL("[1,2]")).sig", "payload must be a JSON object"),
            ("\(base64URL("{}")).\(base64URL("{}")).s*g", "signature"),
            ("\(base64URL("{}")).\(base64URL(#"{"exp":"tomorrow"}"#)).sig", "exp"),
            ("\(base64URL("{}")).abcde.sig", "Base64URL"),  // length % 4 == 1
        ] as [(String, String)]
    )
    func malformed(token: String, fragment: String) async {
        await expectInvalidInput(containing: fragment) {
            _ = try await run(JWTToolInput(token: token))
        }
    }
}

// MARK: - TimestampTool

@Suite("TimestampTool")
struct TimestampToolTests {
    let tool = TimestampTool(now: { fixedNow }, localTimeZone: { TimeZone(identifier: "America/New_York")! })

    func run(_ input: TimestampToolInput) async throws -> TimestampToolOutput {
        try await tool.run(input, context: ToolContext())
    }

    @Test("Descriptor metadata")
    func descriptor() {
        #expect(TimestampTool.descriptor.id == "dev.timestamp")
        #expect(TimestampTool.descriptor.category == .developer)
    }

    @Test("Defaults to now in UTC")
    func defaultsToNow() async throws {
        let result = try await run(TimestampToolInput())
        #expect(result.inputFormat == "now")
        #expect(result.unixSeconds == 1_700_000_000)
        #expect(result.unixMilliseconds == 1_700_000_000_000)
        #expect(result.iso8601UTC == "2023-11-14T22:13:20Z")
        #expect(result.formattedInTimezone == "2023-11-14T22:13:20Z")
        #expect(result.timezone == "UTC")
        #expect(result.relativeToNow == "just now")

        let explicit = try await run(TimestampToolInput(input: " NOW "))
        #expect(explicit.unixSeconds == 1_700_000_000)
    }

    @Test("Parses Unix seconds and milliseconds")
    func unixInputs() async throws {
        let seconds = try await run(TimestampToolInput(input: "1700003600"))
        #expect(seconds.inputFormat == "unixSeconds")
        #expect(seconds.unixMilliseconds == 1_700_003_600_000)
        #expect(seconds.relativeToNow == "in 1 hour")

        let millis = try await run(TimestampToolInput(input: "1699999999123"))
        #expect(millis.inputFormat == "unixMilliseconds")
        #expect(millis.unixSeconds == 1_699_999_999)
        #expect(millis.unixMilliseconds == 1_699_999_999_123)
        #expect(millis.iso8601UTC == "2023-11-14T22:13:19.123Z")
        #expect(millis.relativeToNow == "just now")

        let zero = try await run(TimestampToolInput(input: "0"))
        #expect(zero.iso8601UTC == "1970-01-01T00:00:00Z")
        #expect(zero.relativeToNow == "53 years ago")

        let fractional = try await run(TimestampToolInput(input: "1700000000.5"))
        #expect(fractional.unixMilliseconds == 1_700_000_000_500)
    }

    @Test("Negative timestamps floor toward the past")
    func negative() async throws {
        let result = try await run(TimestampToolInput(input: "-1500000000000"))
        #expect(result.inputFormat == "unixMilliseconds")
        #expect(result.unixSeconds == -1_500_000_000)
        let pre = try await run(TimestampToolInput(input: "-0.5"))
        #expect(pre.unixMilliseconds == -500)
        #expect(pre.unixSeconds == -1)
        #expect(pre.iso8601UTC == "1969-12-31T23:59:59.500Z")
    }

    @Test(
        "Parses ISO-8601 and RFC 2822 inputs",
        arguments: [
            ("2023-11-14T22:13:20Z", "iso8601", Int64(1_700_000_000_000)),
            ("2023-11-14T23:13:20+01:00", "iso8601", 1_700_000_000_000),
            ("2023-11-14T22:13:20.250Z", "iso8601", 1_700_000_000_250),
            ("2023-11-14", "iso8601", 1_699_920_000_000),
            ("Tue, 14 Nov 2023 22:13:20 +0000", "rfc2822", 1_700_000_000_000),
            ("Tue, 14 Nov 2023 17:13:20 -0500", "rfc2822", 1_700_000_000_000),
            ("14 Nov 2023 22:13:20 GMT", "rfc2822", 1_700_000_000_000),
            ("Tue,  14 Nov 2023   22:13 +0000", "rfc2822", 1_699_999_980_000),
        ] as [(String, String, Int64)]
    )
    func textualInputs(input: String, format: String, millis: Int64) async throws {
        let result = try await run(TimestampToolInput(input: input))
        #expect(result.inputFormat == format)
        #expect(result.unixMilliseconds == millis)
    }

    @Test("Formats in IANA and local time zones, case-insensitively")
    func timeZones() async throws {
        let madrid = try await run(
            TimestampToolInput(input: "1700000000", timezone: "Europe/Madrid"))
        #expect(madrid.timezone == "Europe/Madrid")
        #expect(madrid.formattedInTimezone == "2023-11-14T23:13:20+01:00")
        #expect(madrid.iso8601UTC == "2023-11-14T22:13:20Z")

        let summer = try await run(
            TimestampToolInput(input: "2024-07-01T12:00:00Z", timezone: "europe/madrid"))
        #expect(summer.timezone == "Europe/Madrid")
        #expect(summer.formattedInTimezone == "2024-07-01T14:00:00+02:00")

        let local = try await run(TimestampToolInput(input: "1700000000", timezone: "local"))
        #expect(local.timezone == "America/New_York")
        #expect(local.formattedInTimezone == "2023-11-14T17:13:20-05:00")
    }

    @Test("Relative descriptions")
    func relative() {
        func describe(_ offset: TimeInterval) -> String {
            TimestampTool.relativeDescription(from: fixedNow, to: fixedNow.addingTimeInterval(offset))
        }
        #expect(describe(0.4) == "just now")
        #expect(describe(1) == "in 1 second")
        #expect(describe(-45) == "45 seconds ago")
        #expect(describe(-120) == "2 minutes ago")
        #expect(describe(3 * 86_400) == "in 3 days")
        #expect(describe(-14 * 86_400) == "2 weeks ago")
        #expect(describe(60 * 86_400) == "in 2 months")
        #expect(describe(-400 * 86_400) == "1 year ago")
    }

    @Test(
        "Rejects unparseable input",
        arguments: [
            "yesterday", "2023-13-45T00:00:00Z", "12:00", "1.2.3", "-", "abc123", "99999999999999999999",
            "2023-11-14junk", "2023-11-14T22:13:20",
        ]
    )
    func invalidInput(input: String) async {
        await expectInvalidInput {
            _ = try await run(TimestampToolInput(input: input))
        }
    }

    @Test("Rejects timestamps outside years 0001-9999")
    func outOfRange() async {
        await expectInvalidInput(containing: "range") {
            _ = try await run(TimestampToolInput(input: "253402300800000"))
        }
    }

    @Test("Rejects unknown time zones")
    func unknownTimeZone() async {
        await expectInvalidInput(containing: "Unknown time zone") {
            _ = try await run(TimestampToolInput(timezone: "Mars/Olympus"))
        }
    }

    @Test("Executes through AnyCassettoTool with omitted optional arguments")
    func anyToolExecution() async throws {
        let result = try await AnyCassettoTool(tool).execute(arguments: .object([:]))
        #expect(result.payload.objectValue?["unixSeconds"] == .integer(1_700_000_000))
        #expect(result.payload.objectValue?["timezone"] == .string("UTC"))
    }
}
