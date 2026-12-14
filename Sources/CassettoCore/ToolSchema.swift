import Foundation

public enum ToolParameterKind: Codable, Sendable, Equatable, Hashable {
    case string
    case multilineString
    case integer
    case number
    case boolean
    case filePath
    case directoryPath
    case stringArray
    case filePathArray
    case choice([String])
}

public struct ToolParameter: Codable, Sendable, Equatable, Hashable, Identifiable {
    public var id: String { name }
    public let name: String
    public let title: String
    public let description: String
    public let kind: ToolParameterKind
    public let isRequired: Bool
    public let defaultValue: JSONValue?

    public init(
        name: String,
        title: String? = nil,
        description: String,
        kind: ToolParameterKind,
        isRequired: Bool = true,
        defaultValue: JSONValue? = nil
    ) {
        self.name = name
        self.title = title ?? name
        self.description = description
        self.kind = kind
        self.isRequired = isRequired
        self.defaultValue = defaultValue
    }

    public func toJSONSchemaProperty() -> JSONValue {
        var property: [String: JSONValue] = [
            "description": .string(description)
        ]

        switch kind {
        case .string, .multilineString, .filePath, .directoryPath:
            property["type"] = .string("string")
        case .integer:
            property["type"] = .string("integer")
        case .number:
            property["type"] = .string("number")
        case .boolean:
            property["type"] = .string("boolean")
        case .stringArray, .filePathArray:
            property["type"] = .string("array")
            property["items"] = .object(["type": .string("string")])
        case .choice(let options):
            property["type"] = .string("string")
            property["enum"] = .array(options.map(JSONValue.string))
        }

        if let defaultValue {
            property["default"] = defaultValue
        }

        return .object(property)
    }
}

public struct ToolSchema: Codable, Sendable, Equatable, Hashable {
    public let parameters: [ToolParameter]

    public init(parameters: [ToolParameter] = []) {
        self.parameters = parameters
    }

    public static let empty = ToolSchema(parameters: [])

    public func toJSONSchema() -> JSONValue {
        var properties: [String: JSONValue] = [:]
        var required: [JSONValue] = []

        for parameter in parameters {
            properties[parameter.name] = parameter.toJSONSchemaProperty()
            if parameter.isRequired {
                required.append(.string(parameter.name))
            }
        }

        var schema: [String: JSONValue] = [
            "type": .string("object"),
            "properties": .object(properties),
            "additionalProperties": .bool(false),
        ]

        if !required.isEmpty {
            schema["required"] = .array(required)
        }

        return .object(schema)
    }
}
