import CassettoCore
import Foundation

// MARK: - Input / Output

public struct JWTToolInput: ToolInput {
    public let token: String

    public init(token: String) {
        self.token = token
    }

    public static let schema = ToolSchema(parameters: [
        ToolParameter(
            name: "token",
            title: "Token",
            description:
                "JSON Web Token (JWS compact serialization). An optional 'Bearer ' prefix is ignored.",
            kind: .string,
            isRequired: true
        )
    ])
}

public struct JWTToolOutput: ToolOutput, Equatable {
    public let header: JSONValue
    public let payload: JSONValue
    /// The header and payload as written in the token: same field order, and long numbers kept exact.
    public let headerText: String
    public let payloadText: String
    public let signature: String
    public let algorithm: String?
    public let type: String?
    public let issuer: String?
    public let subject: String?
    public let audience: [String]?
    public let jwtID: String?
    public let issuedAt: String?
    public let notBefore: String?
    public let expiresAt: String?
    public let issuedAtUnix: Int64?
    public let notBeforeUnix: Int64?
    public let expiresAtUnix: Int64?
    public let status: String
    public let signatureVerified: Bool
    public let note: String

    public var summary: String {
        var parts = ["JWT decoded", "alg=\(algorithm ?? "unknown")", "status=\(status)"]
        if let expiresAt {
            parts.append("exp=\(expiresAt)")
        }
        return parts.joined(separator: ", ") + ". Signature NOT verified."
    }
}

// MARK: - Tool

public struct JWTTool: CassettoTool {
    public enum Status: String, Sendable {
        case valid
        case expired
        case notYetValid = "not_yet_valid"
        case noExpiration = "no_expiration"
    }

    public static let signatureNote =
        "Signature verification is not performed: this tool only decodes the header and payload. "
        + "Do not trust the claims without verifying the signature with the issuer's key."

    public static let descriptor = ToolDescriptor(
        id: "dev.jwt",
        category: .developer,
        name: "JWT Decoder",
        summary:
            "Decode a JSON Web Token's header and claims and check its time validity (no signature check).",
        keywords: ["jwt", "token", "jws", "decode", "claims", "bearer", "auth"],
        inputSchema: JWTToolInput.schema
    )

    private let now: @Sendable () -> Date

    /// - Parameter now: Clock used to evaluate `exp`/`nbf`. Injectable for deterministic tests.
    public init(now: @escaping @Sendable () -> Date = { Date() }) {
        self.now = now
    }

    public func run(_ input: JWTToolInput, context: ToolContext) async throws -> JWTToolOutput {
        try context.checkCancellation()

        let token = Self.normalizeToken(input.token)
        guard !token.isEmpty else {
            throw ToolError.invalidInput("Token is empty.")
        }

        let segments = token.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
        guard segments.count == 3 else {
            if segments.count == 5 {
                throw ToolError.invalidInput(
                    "Token has 5 segments (JWE, encrypted). "
                        + "Only signed JWTs (JWS, 3 segments) can be decoded.")
            }
            throw ToolError.invalidInput(
                "Malformed JWT: expected 3 dot-separated segments (header.payload.signature), "
                    + "found \(segments.count)."
            )
        }

        let header = try Self.decodeJSONSegment(segments[0], name: "header")
        let payload = try Self.decodeJSONSegment(segments[1], name: "payload")
        let signature = segments[2]
        if !signature.isEmpty {
            guard Self.base64URLDecode(signature) != nil else {
                throw ToolError.invalidInput("Malformed JWT: signature segment is not valid Base64URL.")
            }
        }

        guard case .object(let headerFields) = header else {
            throw ToolError.invalidInput("Malformed JWT: header must be a JSON object.")
        }
        guard case .object(let claims) = payload else {
            throw ToolError.invalidInput("Malformed JWT: payload must be a JSON object.")
        }

        let issuedAt = try Self.numericDate(claims["iat"], claim: "iat")
        let notBefore = try Self.numericDate(claims["nbf"], claim: "nbf")
        let expiresAt = try Self.numericDate(claims["exp"], claim: "exp")

        let currentTime = now()
        let status: Status
        if let notBefore, currentTime < notBefore {
            status = .notYetValid
        } else if let expiresAt {
            status = currentTime >= expiresAt ? .expired : .valid
        } else {
            status = .noExpiration
        }

        return JWTToolOutput(
            header: header,
            payload: payload,
            headerText: await Self.formatted(segments[0]),
            payloadText: await Self.formatted(segments[1]),
            signature: signature,
            algorithm: headerFields["alg"]?.stringValue,
            type: headerFields["typ"]?.stringValue,
            issuer: claims["iss"]?.stringValue,
            subject: claims["sub"]?.stringValue,
            audience: Self.audience(claims["aud"]),
            jwtID: claims["jti"]?.stringValue,
            issuedAt: issuedAt.map(Self.iso8601),
            notBefore: notBefore.map(Self.iso8601),
            expiresAt: expiresAt.map(Self.iso8601),
            issuedAtUnix: issuedAt.map(Self.unixSeconds),
            notBeforeUnix: notBefore.map(Self.unixSeconds),
            expiresAtUnix: expiresAt.map(Self.unixSeconds),
            status: status.rawValue,
            signatureVerified: false,
            note: Self.signatureNote
        )
    }

    // MARK: Helpers

    public static func normalizeToken(_ raw: String) -> String {
        var token = raw.trimmingCharacters(in: .whitespacesAndNewlines.union(.init(charactersIn: "\"'")))
        let field = "authorization:"
        if token.lowercased().hasPrefix(field) {
            token = token.dropFirst(field.count).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let scheme = "bearer"
        guard token.lowercased().hasPrefix(scheme) else { return joined(token) }
        let rest = token.dropFirst(scheme.count)
        // Only strip the scheme when it is a separate word ("Bearer <token>" or a bare "Bearer").
        guard rest.isEmpty || rest.first?.isWhitespace == true else { return joined(token) }
        return joined(rest)
    }

    /// Terminals and emails often break long tokens into several lines.
    private static func joined(_ token: some StringProtocol) -> String {
        String(token.filter { !$0.isWhitespace })
    }

    private static func formatted(_ segment: String) async -> String {
        let text = base64URLDecode(segment).map { String(decoding: $0, as: UTF8.self) } ?? ""
        return await JSONTool.onLargeStack {
            guard let node = try? JSONDocumentParser.parse(text) else { return text }
            return JSONNodeSerializer.serialize(node, indent: 2, sortKeys: false)
        }
    }

    static func base64URLDecode(_ segment: String) -> Data? {
        var base64 = segment
        // Tolerate padding even though JWS omits it.
        while base64.hasSuffix("=") {
            base64.removeLast()
        }
        let allowed = CharacterSet(
            charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_")
        guard base64.unicodeScalars.allSatisfy({ allowed.contains($0) }) else {
            return nil
        }
        base64 = base64.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        switch base64.count % 4 {
        case 0: break
        case 2: base64 += "=="
        case 3: base64 += "="
        default: return nil
        }
        return Data(base64Encoded: base64)
    }

    private static func decodeJSONSegment(_ segment: String, name: String) throws -> JSONValue {
        guard !segment.isEmpty else {
            throw ToolError.invalidInput("Malformed JWT: \(name) segment is empty.")
        }
        guard let data = base64URLDecode(segment) else {
            throw ToolError.invalidInput("Malformed JWT: \(name) segment is not valid Base64URL.")
        }
        guard let text = String(data: data, encoding: .utf8) else {
            throw ToolError.invalidInput("Malformed JWT: \(name) is not valid UTF-8.")
        }
        do {
            return try JSONValue.parse(text)
        } catch {
            throw ToolError.invalidInput("Malformed JWT: \(name) is not valid JSON.")
        }
    }

    private static func numericDate(_ value: JSONValue?, claim: String) throws -> Date? {
        guard let value, value != .null else { return nil }
        guard let seconds = value.doubleValue, seconds.isFinite else {
            throw ToolError.invalidInput("Claim '\(claim)' must be a NumericDate (seconds since epoch).")
        }
        // Also keeps the conversion to `Int64` safe.
        let supported = Double(TimestampTool.minimumUnixSeconds)...Double(TimestampTool.maximumUnixSeconds)
        guard supported.contains(seconds) else {
            let hint = supported.contains(seconds / 1000) ? " It looks like milliseconds." : ""
            throw ToolError.invalidInput("Claim '\(claim)' is not a valid date in seconds.\(hint)")
        }
        return Date(timeIntervalSince1970: seconds)
    }

    private static func audience(_ value: JSONValue?) -> [String]? {
        switch value {
        case .string(let single):
            return [single]
        case .array(let values):
            let strings = values.compactMap(\.stringValue)
            return strings.isEmpty ? nil : strings
        default:
            return nil
        }
    }

    private static func unixSeconds(_ date: Date) -> Int64 {
        Int64(date.timeIntervalSince1970.rounded(.down))
    }

    private static func iso8601(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.string(from: date)
    }
}
