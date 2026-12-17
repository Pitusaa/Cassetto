import CassettoCore
import Foundation
import PDFKit

func openPDF(_ path: String, unlocked: Bool = false) throws -> PDFDocument {
    guard !path.isEmpty, FileManager.default.isReadableFile(atPath: path),
        let document = PDFDocument(url: URL(fileURLWithPath: path))
    else { throw ToolError.invalidInput("Cannot read PDF: \(path)") }
    if unlocked && document.isLocked { throw ToolError.invalidInput("PDF is locked.") }
    return document
}

func pageRanges(_ text: String, count: Int) throws -> [[Int]] {
    guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
        throw ToolError.invalidInput("Enter the pages you want, for example 1-2, 4.")
    }
    let parts = text.split(separator: ",", omittingEmptySubsequences: false)
    return try parts.map { part in
        let bounds = part.trimmingCharacters(in: .whitespacesAndNewlines).split(
            separator: "-", omittingEmptySubsequences: false)
        func parse(_ s: Substring) -> Int? {
            let v = s.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !v.isEmpty, v.utf8.allSatisfy({ $0 >= 48 && $0 <= 57 }) else { return nil }
            return Int(v)
        }
        guard (1...2).contains(bounds.count), let start = parse(bounds[0]), let end = parse(bounds.last!),
            start >= 1, start <= end, end <= count
        else { throw ToolError.invalidInput("Invalid page range '\(part)'. Use pages 1 through \(count).") }
        return Array(start...end)
    }
}

func outputBase(_ prefix: String?, inputPath: String) throws -> String {
    let base = prefix ?? URL(fileURLWithPath: inputPath).deletingPathExtension().lastPathComponent
    guard !base.isEmpty, base != ".", base != "..", !base.contains("/"), !base.contains("\\") else {
        throw ToolError.invalidInput("Invalid output prefix.")
    }
    return base
}

func prepareOutputs(_ urls: [URL], directory: String, overwrite: Bool) throws {
    guard !directory.isEmpty else { throw ToolError.invalidInput("Output directory is required.") }
    guard Set(urls.map(\.path)).count == urls.count else {
        throw ToolError.invalidInput("Duplicate output paths.")
    }
    if !overwrite, let existing = urls.first(where: { FileManager.default.fileExists(atPath: $0.path) }) {
        throw ToolError.invalidInput("Output already exists: \(existing.path)")
    }
    try FileManager.default.createDirectory(
        at: URL(fileURLWithPath: directory), withIntermediateDirectories: true)
}

public struct PDFSplitTool: CassettoTool {
    public struct Input: ToolInput {
        public let inputPath: String
        public let outputDirectory: String
        public let mode: String?
        public let ranges: String?
        public let prefix: String?
        public let overwrite: Bool?
        public init(
            inputPath: String, outputDirectory: String, mode: String? = nil, ranges: String? = nil,
            prefix: String? = nil, overwrite: Bool? = nil
        ) {
            self.inputPath = inputPath
            self.outputDirectory = outputDirectory
            self.mode = mode
            self.ranges = ranges
            self.prefix = prefix
            self.overwrite = overwrite
        }
        public static let schema = ToolSchema(parameters: [
            ToolParameter(name: "inputPath", description: "PDF file path", kind: .filePath),
            ToolParameter(name: "outputDirectory", description: "Output directory", kind: .directoryPath),
            ToolParameter(
                name: "mode", description: "Split mode", kind: .choice(["ranges", "every_page"]),
                isRequired: false, defaultValue: .string("ranges")),
            ToolParameter(
                name: "ranges", description: "Page ranges, e.g. 1-2,4", kind: .string, isRequired: false),
            ToolParameter(
                name: "prefix", description: "Output filename prefix", kind: .string, isRequired: false),
            ToolParameter(
                name: "overwrite", description: "Overwrite existing files", kind: .boolean, isRequired: false,
                defaultValue: .bool(false)),
        ])
    }
    public struct Output: ToolOutput {
        public let outputPaths: [String]
        public let fileCount: Int
        public let totalPagesWritten: Int
        public var summary: String { "Created \(fileCount) PDF files" }
    }
    public init() {}
    public static let descriptor = ToolDescriptor(
        id: "pdf.split", category: .documents, name: "Split PDF", summary: "Split a PDF into files",
        inputSchema: Input.schema)
    public func run(_ input: Input, context: ToolContext) async throws -> Output {
        let doc = try openPDF(input.inputPath, unlocked: true)
        let groups: [[Int]]
        switch input.mode ?? "ranges" {
        case "ranges": groups = try pageRanges(input.ranges ?? "", count: doc.pageCount)
        case "every_page": groups = (1...max(doc.pageCount, 1)).prefix(doc.pageCount).map { [$0] }
        default: throw ToolError.invalidInput("Invalid split mode.")
        }
        let base = try outputBase(input.prefix, inputPath: input.inputPath)
        let dir = URL(fileURLWithPath: input.outputDirectory)
        let urls = groups.enumerated().map { dir.appendingPathComponent("\(base)_\($0.offset + 1).pdf") }
        try prepareOutputs(urls, directory: input.outputDirectory, overwrite: input.overwrite ?? false)
        for (index, group) in groups.enumerated() {
            try context.checkCancellation()
            try autoreleasepool {
                // Assembly edits forms in place, so every output starts from a fresh document.
                let source = try openPDF(input.inputPath, unlocked: true)
                let result = try PDFAssembly.assembled([.init(document: source, pages: group.map { $0 - 1 })])
                {
                    _ in try context.checkCancellation()
                }
                guard result.document.write(to: urls[index]) else {
                    throw ToolError.executionFailed("Cannot write \(urls[index].path).")
                }
            }
            context.reportProgress(
                Double(index + 1) / Double(groups.count), message: "Split \(index + 1) of \(groups.count)")
        }
        return Output(
            outputPaths: urls.map(\.path), fileCount: urls.count,
            totalPagesWritten: groups.reduce(0) { $0 + $1.count })
    }
}
