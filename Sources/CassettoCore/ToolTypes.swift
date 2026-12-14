import Foundation

public enum ToolCategory: String, CaseIterable, Codable, Sendable, Equatable, Hashable, Identifiable {
    case documents
    case media
    case images
    case text
    case developer
    case files

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .documents: "Documents & PDF"
        case .media: "Video & Audio"
        case .images: "Images"
        case .text: "Text & Voice"
        case .developer: "Developer"
        case .files: "Files"
        }
    }

    public var symbolName: String {
        switch self {
        case .documents: "doc.text"
        case .media: "film"
        case .images: "photo"
        case .text: "waveform"
        case .developer: "curlybraces"
        case .files: "folder"
        }
    }
}

public enum ExternalDependency: String, CaseIterable, Codable, Sendable, Equatable, Hashable {
    case ffmpeg
    case ytDlp = "yt-dlp"

    public var executableName: String { rawValue }
}

public struct ToolDescriptor: Codable, Sendable, Equatable, Hashable, Identifiable {
    public let id: String
    public let category: ToolCategory
    public let name: String
    public let summary: String
    public let keywords: [String]
    public let inputSchema: ToolSchema
    public let externalDependencies: [ExternalDependency]

    public init(
        id: String,
        category: ToolCategory,
        name: String,
        summary: String,
        keywords: [String] = [],
        inputSchema: ToolSchema = .empty,
        externalDependencies: [ExternalDependency] = []
    ) {
        self.id = id
        self.category = category
        self.name = name
        self.summary = summary
        self.keywords = keywords
        self.inputSchema = inputSchema
        self.externalDependencies = externalDependencies
    }

    /// MCP tool names allow `[A-Za-z0-9_-]`; dots in canonical tool IDs map to underscores.
    public var mcpName: String {
        id.replacingOccurrences(of: ".", with: "_")
    }
}

public enum ToolError: Error, LocalizedError, Sendable, Equatable {
    case toolNotFound(String)
    case invalidInput(String)
    case missingExternalDependency(ExternalDependency)
    case executionFailed(String)
    case cancelled

    public var errorDescription: String? {
        switch self {
        case .toolNotFound(let id):
            "Tool not found: \(id)"
        case .invalidInput(let message):
            "Invalid input: \(message)"
        case .missingExternalDependency(let dependency):
            "Missing required external binary '\(dependency.executableName)'. Install it locally (e.g. via Homebrew) and try again."
        case .executionFailed(let message):
            message
        case .cancelled:
            "Operation was cancelled."
        }
    }
}

public struct ToolProgress: Sendable, Equatable {
    public let fraction: Double?
    public let message: String

    public init(fraction: Double? = nil, message: String) {
        self.fraction = fraction.map { min(max($0, 0), 1) }
        self.message = message
    }
}

public struct ExternalToolLocator: Sendable {
    private let searchPaths: [String]

    public init(searchPaths: [String]? = nil) {
        if let searchPaths {
            self.searchPaths = searchPaths
        } else {
            let envPaths = (ProcessInfo.processInfo.environment["PATH"] ?? "")
                .split(separator: ":")
                .map(String.init)
            let defaults = ["/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin"]
            var merged: [String] = []
            for path in envPaths + defaults where !path.isEmpty && !merged.contains(path) {
                merged.append(path)
            }
            self.searchPaths = merged
        }
    }

    public func locate(_ dependency: ExternalDependency) -> URL? {
        let fileManager = FileManager.default
        for directory in searchPaths {
            let candidate = URL(fileURLWithPath: directory)
                .appendingPathComponent(dependency.executableName)
            if fileManager.isExecutableFile(atPath: candidate.path) {
                return candidate
            }
        }
        return nil
    }

    public func require(_ dependency: ExternalDependency) throws -> URL {
        guard let url = locate(dependency) else {
            throw ToolError.missingExternalDependency(dependency)
        }
        return url
    }
}

public struct ToolContext: Sendable {
    public let temporaryDirectoryURL: URL
    public let externalToolLocator: ExternalToolLocator
    private let progressHandler: (@Sendable (ToolProgress) -> Void)?

    public init(
        temporaryDirectoryURL: URL = FileManager.default.temporaryDirectory,
        externalToolLocator: ExternalToolLocator = ExternalToolLocator(),
        progressHandler: (@Sendable (ToolProgress) -> Void)? = nil
    ) {
        self.temporaryDirectoryURL = temporaryDirectoryURL
        self.externalToolLocator = externalToolLocator
        self.progressHandler = progressHandler
    }

    public func reportProgress(_ fraction: Double? = nil, message: String) {
        progressHandler?(ToolProgress(fraction: fraction, message: message))
    }

    public func checkCancellation() throws {
        if Task.isCancelled {
            throw ToolError.cancelled
        }
    }
}
