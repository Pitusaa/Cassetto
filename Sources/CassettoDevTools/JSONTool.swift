import CassettoCore
import Foundation

// MARK: - Input / Output

public struct JSONToolInput: ToolInput {
    public let input: String
    public let action: String?
    public let indent: Int?
    public let sortKeys: Bool?

    public init(input: String, action: String? = nil, indent: Int? = nil, sortKeys: Bool? = nil) {
        self.input = input
        self.action = action
        self.indent = indent
        self.sortKeys = sortKeys
    }

    public static let schema = ToolSchema(parameters: [
        ToolParameter(
            name: "input",
            title: "JSON",
            description: "JSON text to format, minify, or validate.",
            kind: .multilineString,
            isRequired: true
        ),
        ToolParameter(
            name: "action",
            title: "Action",
            description: "Operation to perform: format (pretty-print), minify, or validate.",
            kind: .choice(JSONTool.Action.allCases.map(\.rawValue)),
            isRequired: false,
            defaultValue: .string(JSONTool.Action.format.rawValue)
        ),
        ToolParameter(
            name: "indent",
            title: "Indent",
            description: "Spaces per indentation level when formatting (1-8).",
            kind: .integer,
            isRequired: false,
            defaultValue: .integer(2)
        ),
        ToolParameter(
            name: "sortKeys",
            title: "Sort Keys",
            description: "Sort object keys alphabetically. When false, the original key order is preserved.",
            kind: .boolean,
            isRequired: false,
            defaultValue: .bool(false)
        ),
    ])
}

public struct JSONToolOutput: ToolOutput, Equatable {
    public let action: String
    public let valid: Bool
    public let output: String?
    public let errorMessage: String?
    public let line: Int?
    public let column: Int?

    public init(
        action: String,
        valid: Bool,
        output: String? = nil,
        errorMessage: String? = nil,
        line: Int? = nil,
        column: Int? = nil
    ) {
        self.action = action
        self.valid = valid
        self.output = output
        self.errorMessage = errorMessage
        self.line = line
        self.column = column
    }

    public var summary: String {
        guard valid else {
            if let line, let column {
                return "Invalid JSON at line \(line), column \(column): \(errorMessage ?? "unknown error")"
            }
            return "Invalid JSON: \(errorMessage ?? "unknown error")"
        }
        switch action {
        case JSONTool.Action.validate.rawValue:
            return "Valid JSON."
        case JSONTool.Action.minify.rawValue:
            return "Minified JSON (\(output?.utf8.count ?? 0) bytes)."
        default:
            return "Formatted JSON (\(output?.utf8.count ?? 0) bytes)."
        }
    }
}

// MARK: - Tool

public struct JSONTool: CassettoTool {
    public enum Action: String, CaseIterable, Sendable {
        case format
        case minify
        case validate
    }

    public static let indentRange = 1...8

    public static let descriptor = ToolDescriptor(
        id: "dev.json",
        category: .developer,
        name: "JSON Formatter",
        summary: "Format, minify, and validate JSON with line/column diagnostics.",
        keywords: ["json", "format", "pretty", "minify", "validate", "lint", "beautify"],
        inputSchema: JSONToolInput.schema
    )

    public init() {}

    public func run(_ input: JSONToolInput, context: ToolContext) async throws -> JSONToolOutput {
        try context.checkCancellation()

        let actionName = input.action?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let action: Action
        if let actionName, !actionName.isEmpty {
            guard let parsed = Action(rawValue: actionName) else {
                let allowed = Action.allCases.map(\.rawValue).joined(separator: ", ")
                throw ToolError.invalidInput(
                    "Unknown action '\(input.action ?? "")'. Expected one of: \(allowed).")
            }
            action = parsed
        } else {
            action = .format
        }

        let indent = input.indent ?? 2
        guard Self.indentRange.contains(indent) else {
            throw ToolError.invalidInput(
                "indent must be between \(Self.indentRange.lowerBound) and "
                    + "\(Self.indentRange.upperBound), got \(indent)."
            )
        }
        let sortKeys = input.sortKeys ?? false

        let text = input.input
        let serializationIndent: Int? = action == .minify ? nil : indent
        let produceOutput = action != .validate
        // Parsing and serialization are recursive. Run them on a dedicated thread with a large stack so
        // deeply nested documents (up to `JSONDocumentParser.maximumDepth`) never overflow the caller's
        // stack (Swift concurrency threads have small stacks). The tree is created and destroyed there too.
        let result: Result<String?, JSONSyntaxError> = await Self.onLargeStack {
            do throws(JSONSyntaxError) {
                let document = try JSONDocumentParser.parse(text)
                guard produceOutput else { return .success(nil) }
                return .success(
                    JSONNodeSerializer.serialize(document, indent: serializationIndent, sortKeys: sortKeys))
            } catch {
                return .failure(error)
            }
        }

        try context.checkCancellation()

        switch result {
        case .success(let output):
            return JSONToolOutput(action: action.rawValue, valid: true, output: output)
        case .failure(let error):
            if action == .validate {
                return JSONToolOutput(
                    action: action.rawValue,
                    valid: false,
                    errorMessage: error.message,
                    line: error.line,
                    column: error.column
                )
            }
            throw ToolError.invalidInput(error.description)
        }
    }

    private static let workerStackSize = 16 << 20  // 16 MiB, a multiple of 4 KiB.

    static func onLargeStack<T: Sendable>(_ body: @escaping @Sendable () -> T) async -> T {
        await withCheckedContinuation { continuation in
            let thread = Thread { continuation.resume(returning: body()) }
            thread.stackSize = workerStackSize
            thread.start()
        }
    }
}

// MARK: - Order-preserving JSON model

/// Internal JSON tree that preserves object key order and the exact textual form of numbers.
indirect enum JSONNode: Sendable, Equatable {
    case null
    case bool(Bool)
    case number(String)
    case string(String)
    case array([JSONNode])
    case object([(key: String, value: JSONNode)])

    static func == (lhs: JSONNode, rhs: JSONNode) -> Bool {
        switch (lhs, rhs) {
        case (.null, .null): true
        case (.bool(let a), .bool(let b)): a == b
        case (.number(let a), .number(let b)): a == b
        case (.string(let a), .string(let b)): a == b
        case (.array(let a), .array(let b)): a == b
        case (.object(let a), .object(let b)):
            a.count == b.count && zip(a, b).allSatisfy { $0.key == $1.key && $0.value == $1.value }
        default: false
        }
    }
}

struct JSONSyntaxError: Error, Sendable, Equatable, CustomStringConvertible {
    let message: String
    let line: Int
    let column: Int
    let offset: Int

    var description: String {
        "Invalid JSON at line \(line), column \(column): \(message)"
    }
}

// MARK: - Parser

/// Strict RFC 8259 recursive-descent parser that reports 1-based line and column positions.
struct JSONDocumentParser {
    static let maximumDepth = 512

    private let bytes: [UInt8]
    private var index: Int = 0
    private var depth: Int = 0

    private init(bytes: [UInt8]) {
        self.bytes = bytes
    }

    static func parse(_ text: String) throws(JSONSyntaxError) -> JSONNode {
        var bytes = Array(text.utf8)
        // Tolerate a leading UTF-8 byte order mark.
        if bytes.starts(with: [0xEF, 0xBB, 0xBF]) {
            bytes.removeFirst(3)
        }
        var parser = JSONDocumentParser(bytes: bytes)
        parser.skipWhitespace()
        if parser.index >= parser.bytes.count {
            throw parser.error("Empty input; expected a JSON value.")
        }
        let value = try parser.parseValue()
        parser.skipWhitespace()
        if parser.index < parser.bytes.count {
            throw parser.error("Unexpected content after the end of the JSON value.")
        }
        return value
    }

    // MARK: Position helpers

    private func error(_ message: String, at offset: Int? = nil) -> JSONSyntaxError {
        let target = min(offset ?? index, bytes.count)
        var line = 1
        var column = 1
        var position = 0
        while position < target {
            let byte = bytes[position]
            if byte == UInt8(ascii: "\n") {
                line += 1
                column = 1
            } else if byte == UInt8(ascii: "\r") {
                // Treat CRLF as one line break and a lone CR as a line break.
                if position + 1 < target, bytes[position + 1] == UInt8(ascii: "\n") {
                    position += 1
                }
                line += 1
                column = 1
            } else if byte & 0xC0 != 0x80 {
                // Count Unicode scalars, not UTF-8 continuation bytes.
                column += 1
            }
            position += 1
        }
        return JSONSyntaxError(message: message, line: line, column: column, offset: target)
    }

    private func describeCurrent() -> String {
        guard index < bytes.count else { return "end of input" }
        return Self.describe(scalar(at: index))
    }

    private func scalar(at position: Int) -> Unicode.Scalar {
        String(decoding: bytes[position..<min(position + 4, bytes.count)], as: UTF8.self)
            .unicodeScalars.first ?? "\u{FFFD}"
    }

    private static func describe(_ scalar: Unicode.Scalar) -> String {
        switch scalar {
        case "\u{201C}", "\u{201D}", "\u{2018}", "\u{2019}":
            return "the curly quote '\(scalar)' (use straight quotes)"
        default:
            let visible = !scalar.properties.isWhitespace && scalar.properties.generalCategory != .control
            return visible || scalar == " "
                ? "'\(scalar)'" : String(format: "the invisible character U+%04X", scalar.value)
        }
    }

    private mutating func skipWhitespace() {
        while index < bytes.count {
            switch bytes[index] {
            case 0x20, 0x09, 0x0A, 0x0D:
                index += 1
            default:
                return
            }
        }
    }

    // MARK: Values

    private mutating func parseValue() throws(JSONSyntaxError) -> JSONNode {
        guard index < bytes.count else {
            throw error("Unexpected end of input; expected a JSON value.")
        }
        switch bytes[index] {
        case UInt8(ascii: "{"):
            return try parseObject()
        case UInt8(ascii: "["):
            return try parseArray()
        case UInt8(ascii: "\""):
            return .string(try parseString())
        case UInt8(ascii: "t"):
            try expectLiteral("true")
            return .bool(true)
        case UInt8(ascii: "f"):
            try expectLiteral("false")
            return .bool(false)
        case UInt8(ascii: "n"):
            try expectLiteral("null")
            return .null
        case UInt8(ascii: "-"), UInt8(ascii: "0")...UInt8(ascii: "9"):
            return .number(try parseNumber())
        case UInt8(ascii: "'"):
            throw error("Strings must use double quotes, not single quotes.")
        case UInt8(ascii: "}"), UInt8(ascii: "]"):
            throw error("Unexpected \(describeCurrent()); expected a JSON value.")
        default:
            throw error("Unexpected \(describeCurrent()); expected a JSON value.")
        }
    }

    private mutating func expectLiteral(_ literal: String) throws(JSONSyntaxError) {
        let start = index
        for expected in literal.utf8 {
            guard index < bytes.count, bytes[index] == expected else {
                throw error("Invalid literal; expected '\(literal)'.", at: start)
            }
            index += 1
        }
    }

    private mutating func enterContainer() throws(JSONSyntaxError) {
        depth += 1
        if depth > Self.maximumDepth {
            throw error("Maximum nesting depth of \(Self.maximumDepth) exceeded.")
        }
    }

    private mutating func parseObject() throws(JSONSyntaxError) -> JSONNode {
        try enterContainer()
        defer { depth -= 1 }
        index += 1  // consume '{'
        var members: [(key: String, value: JSONNode)] = []
        skipWhitespace()
        if index < bytes.count, bytes[index] == UInt8(ascii: "}") {
            index += 1
            return .object(members)
        }
        while true {
            skipWhitespace()
            guard index < bytes.count else {
                throw error("Unexpected end of input; expected a property name or '}'.")
            }
            if bytes[index] == UInt8(ascii: "}") {
                throw error("Trailing comma before '}' is not allowed.")
            }
            guard bytes[index] == UInt8(ascii: "\"") else {
                throw error("Expected a double-quoted property name but found \(describeCurrent()).")
            }
            let key = try parseString()
            skipWhitespace()
            guard index < bytes.count, bytes[index] == UInt8(ascii: ":") else {
                throw error("Expected ':' after property name but found \(describeCurrent()).")
            }
            index += 1
            skipWhitespace()
            let value = try parseValue()
            members.append((key: key, value: value))
            skipWhitespace()
            guard index < bytes.count else {
                throw error("Unexpected end of input; expected ',' or '}'.")
            }
            switch bytes[index] {
            case UInt8(ascii: ","):
                index += 1
            case UInt8(ascii: "}"):
                index += 1
                return .object(members)
            default:
                throw error("Expected ',' or '}' but found \(describeCurrent()).")
            }
        }
    }

    private mutating func parseArray() throws(JSONSyntaxError) -> JSONNode {
        try enterContainer()
        defer { depth -= 1 }
        index += 1  // consume '['
        var elements: [JSONNode] = []
        skipWhitespace()
        if index < bytes.count, bytes[index] == UInt8(ascii: "]") {
            index += 1
            return .array(elements)
        }
        while true {
            skipWhitespace()
            if index < bytes.count, bytes[index] == UInt8(ascii: "]") {
                throw error("Trailing comma before ']' is not allowed.")
            }
            elements.append(try parseValue())
            skipWhitespace()
            guard index < bytes.count else {
                throw error("Unexpected end of input; expected ',' or ']'.")
            }
            switch bytes[index] {
            case UInt8(ascii: ","):
                index += 1
            case UInt8(ascii: "]"):
                index += 1
                return .array(elements)
            default:
                throw error("Expected ',' or ']' but found \(describeCurrent()).")
            }
        }
    }

    private mutating func parseNumber() throws(JSONSyntaxError) -> String {
        let start = index
        if bytes[index] == UInt8(ascii: "-") {
            index += 1
        }
        guard index < bytes.count, isDigit(bytes[index]) else {
            throw error("Invalid number; expected a digit.")
        }
        if bytes[index] == UInt8(ascii: "0") {
            index += 1
            if index < bytes.count, isDigit(bytes[index]) {
                throw error("Leading zeros are not allowed in numbers.")
            }
        } else {
            consumeDigits()
        }
        if index < bytes.count, bytes[index] == UInt8(ascii: ".") {
            index += 1
            guard index < bytes.count, isDigit(bytes[index]) else {
                throw error("Invalid number; expected a digit after the decimal point.")
            }
            consumeDigits()
        }
        if index < bytes.count, bytes[index] == UInt8(ascii: "e") || bytes[index] == UInt8(ascii: "E") {
            index += 1
            if index < bytes.count, bytes[index] == UInt8(ascii: "+") || bytes[index] == UInt8(ascii: "-") {
                index += 1
            }
            guard index < bytes.count, isDigit(bytes[index]) else {
                throw error("Invalid number; expected a digit in the exponent.")
            }
            consumeDigits()
        }
        return String(decoding: bytes[start..<index], as: UTF8.self)
    }

    private func isDigit(_ byte: UInt8) -> Bool {
        byte >= UInt8(ascii: "0") && byte <= UInt8(ascii: "9")
    }

    private mutating func consumeDigits() {
        while index < bytes.count, isDigit(bytes[index]) {
            index += 1
        }
    }

    private mutating func parseString() throws(JSONSyntaxError) -> String {
        let start = index
        index += 1  // consume opening quote
        var buffer: [UInt8] = []
        while true {
            guard index < bytes.count else {
                throw error("Unterminated string.", at: start)
            }
            let byte = bytes[index]
            switch byte {
            case UInt8(ascii: "\""):
                index += 1
                return String(decoding: buffer, as: UTF8.self)
            case UInt8(ascii: "\\"):
                index += 1
                try parseEscape(into: &buffer)
            case 0x00..<0x20:
                throw error("Unescaped control character in string; use an escape sequence such as \\n.")
            default:
                buffer.append(byte)
                index += 1
            }
        }
    }

    private mutating func parseEscape(into buffer: inout [UInt8]) throws(JSONSyntaxError) {
        guard index < bytes.count else {
            throw error("Unterminated escape sequence.")
        }
        let escapeStart = index - 1
        let byte = bytes[index]
        index += 1
        switch byte {
        case UInt8(ascii: "\""): buffer.append(UInt8(ascii: "\""))
        case UInt8(ascii: "\\"): buffer.append(UInt8(ascii: "\\"))
        case UInt8(ascii: "/"): buffer.append(UInt8(ascii: "/"))
        case UInt8(ascii: "b"): buffer.append(0x08)
        case UInt8(ascii: "f"): buffer.append(0x0C)
        case UInt8(ascii: "n"): buffer.append(0x0A)
        case UInt8(ascii: "r"): buffer.append(0x0D)
        case UInt8(ascii: "t"): buffer.append(0x09)
        case UInt8(ascii: "u"):
            let first = try parseHex4(escapeStart: escapeStart)
            var scalarValue = UInt32(first)
            if (0xD800...0xDBFF).contains(first) {
                // High surrogate: must be followed by an escaped low surrogate.
                guard index + 1 < bytes.count,
                    bytes[index] == UInt8(ascii: "\\"),
                    bytes[index + 1] == UInt8(ascii: "u")
                else {
                    throw error("Unpaired UTF-16 high surrogate in \\u escape.", at: escapeStart)
                }
                index += 2
                let second = try parseHex4(escapeStart: escapeStart)
                guard (0xDC00...0xDFFF).contains(second) else {
                    throw error("Invalid UTF-16 low surrogate in \\u escape.", at: escapeStart)
                }
                scalarValue = 0x10000 + ((UInt32(first) - 0xD800) << 10) + (UInt32(second) - 0xDC00)
            } else if (0xDC00...0xDFFF).contains(first) {
                throw error("Unpaired UTF-16 low surrogate in \\u escape.", at: escapeStart)
            }
            guard let scalar = Unicode.Scalar(scalarValue) else {
                throw error("Invalid Unicode code point in \\u escape.", at: escapeStart)
            }
            buffer.append(contentsOf: Array(String(Character(scalar)).utf8))
        default:
            throw error("Invalid escape sequence '\\\(scalar(at: index - 1))'.", at: escapeStart)
        }
    }

    private mutating func parseHex4(escapeStart: Int) throws(JSONSyntaxError) -> UInt16 {
        var value: UInt16 = 0
        for _ in 0..<4 {
            guard index < bytes.count else {
                throw error("Incomplete \\u escape; expected 4 hexadecimal digits.", at: escapeStart)
            }
            let byte = bytes[index]
            let digit: UInt16
            switch byte {
            case UInt8(ascii: "0")...UInt8(ascii: "9"): digit = UInt16(byte - UInt8(ascii: "0"))
            case UInt8(ascii: "a")...UInt8(ascii: "f"): digit = UInt16(byte - UInt8(ascii: "a") + 10)
            case UInt8(ascii: "A")...UInt8(ascii: "F"): digit = UInt16(byte - UInt8(ascii: "A") + 10)
            default:
                throw error("Invalid \\u escape; expected 4 hexadecimal digits.", at: escapeStart)
            }
            value = value << 4 | digit
            index += 1
        }
        return value
    }
}

// MARK: - Serializer

enum JSONNodeSerializer {
    /// Serializes a node. `indent == nil` produces minified output.
    static func serialize(_ node: JSONNode, indent: Int?, sortKeys: Bool) -> String {
        var output = ""
        write(node, into: &output, indent: indent, level: 0, sortKeys: sortKeys)
        return output
    }

    private static func write(
        _ node: JSONNode,
        into output: inout String,
        indent: Int?,
        level: Int,
        sortKeys: Bool
    ) {
        switch node {
        case .null:
            output += "null"
        case .bool(let value):
            output += value ? "true" : "false"
        case .number(let raw):
            output += raw
        case .string(let value):
            writeString(value, into: &output)
        case .array(let elements):
            guard !elements.isEmpty else {
                output += "[]"
                return
            }
            output += "["
            for (offset, element) in elements.enumerated() {
                if offset > 0 { output += "," }
                newline(into: &output, indent: indent, level: level + 1)
                write(element, into: &output, indent: indent, level: level + 1, sortKeys: sortKeys)
            }
            newline(into: &output, indent: indent, level: level)
            output += "]"
        case .object(let members):
            guard !members.isEmpty else {
                output += "{}"
                return
            }
            let ordered = sortKeys ? members.sorted { $0.key < $1.key } : members
            output += "{"
            for (offset, member) in ordered.enumerated() {
                if offset > 0 { output += "," }
                newline(into: &output, indent: indent, level: level + 1)
                writeString(member.key, into: &output)
                output += indent == nil ? ":" : ": "
                write(member.value, into: &output, indent: indent, level: level + 1, sortKeys: sortKeys)
            }
            newline(into: &output, indent: indent, level: level)
            output += "}"
        }
    }

    private static func newline(into output: inout String, indent: Int?, level: Int) {
        guard let indent else { return }
        output += "\n"
        output += String(repeating: " ", count: indent * level)
    }

    /// Writes a JSON string literal using minimal escaping (forward slashes and non-ASCII are kept as-is).
    static func writeString(_ value: String, into output: inout String) {
        output += "\""
        for scalar in value.unicodeScalars {
            switch scalar {
            case "\"": output += "\\\""
            case "\\": output += "\\\\"
            case "\n": output += "\\n"
            case "\r": output += "\\r"
            case "\t": output += "\\t"
            case "\u{08}": output += "\\b"
            case "\u{0C}": output += "\\f"
            default:
                if scalar.value < 0x20 {
                    output += String(format: "\\u%04x", scalar.value)
                } else {
                    output.unicodeScalars.append(scalar)
                }
            }
        }
        output += "\""
    }
}
