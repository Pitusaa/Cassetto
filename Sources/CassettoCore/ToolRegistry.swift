import Foundation

public struct ToolRegistry: Sendable {
    private var toolsByID: [String: AnyCassettoTool]
    private var toolsByMCPName: [String: AnyCassettoTool]

    public init(tools: [AnyCassettoTool] = []) {
        self.toolsByID = [:]
        self.toolsByMCPName = [:]
        for tool in tools {
            register(tool)
        }
    }

    public mutating func register(_ tool: AnyCassettoTool) {
        toolsByID[tool.descriptor.id] = tool
        toolsByMCPName[tool.descriptor.mcpName] = tool
    }

    public mutating func register<T: CassettoTool>(_ tool: T) {
        register(AnyCassettoTool(tool))
    }

    public func tool(id: String) -> AnyCassettoTool? {
        toolsByID[id]
    }

    public func tool(mcpName: String) -> AnyCassettoTool? {
        toolsByMCPName[mcpName] ?? toolsByID[mcpName]
    }

    public func allTools() -> [AnyCassettoTool] {
        toolsByID.values.sorted { lhs, rhs in
            if lhs.descriptor.category.rawValue != rhs.descriptor.category.rawValue {
                return lhs.descriptor.category.rawValue < rhs.descriptor.category.rawValue
            }
            return lhs.descriptor.id < rhs.descriptor.id
        }
    }

    public func tools(in category: ToolCategory) -> [AnyCassettoTool] {
        allTools().filter { $0.descriptor.category == category }
    }

    public func search(_ query: String) -> [AnyCassettoTool] {
        let normalized = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !normalized.isEmpty else { return allTools() }

        return allTools().filter { tool in
            let descriptor = tool.descriptor
            if descriptor.id.lowercased().contains(normalized)
                || descriptor.name.lowercased().contains(normalized)
                || descriptor.summary.lowercased().contains(normalized)
                || descriptor.category.displayName.lowercased().contains(normalized)
            {
                return true
            }
            return descriptor.keywords.contains { $0.lowercased().contains(normalized) }
        }
    }

    public func execute(
        toolID: String,
        arguments: JSONValue,
        context: ToolContext = ToolContext()
    ) async throws -> ToolExecutionResult {
        guard let tool = tool(id: toolID) ?? tool(mcpName: toolID) else {
            throw ToolError.toolNotFound(toolID)
        }
        return try await tool.execute(arguments: arguments, context: context)
    }

    /// Default registry assembled from all built-in tool modules.
    /// Phase 0 starts empty; Phase 1+ registers built-in tool modules here.
    public static func makeDefault() -> ToolRegistry {
        ToolRegistry()
    }
}
