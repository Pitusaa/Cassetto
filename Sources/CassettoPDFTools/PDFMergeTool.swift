import CassettoCore
import Foundation
import PDFKit

enum PDFToolFiles {
    static func open(_ path: String) throws -> PDFDocument {
        guard !path.isEmpty, FileManager.default.isReadableFile(atPath: path),
            let document = PDFDocument(url: URL(fileURLWithPath: path))
        else { throw ToolError.invalidInput("Cannot open PDF: \(path)") }
        // Files that only restrict editing open without a password and are not locked.
        guard !document.isLocked else {
            throw ToolError.invalidInput("Password-protected PDF: \(path)")
        }
        guard document.pageCount > 0 else { throw ToolError.invalidInput("Empty PDF: \(path)") }
        return document
    }

    static func destination(_ path: String, overwrite: Bool) throws -> URL {
        guard !path.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ToolError.invalidInput("Output path is empty.")
        }
        var directory: ObjCBool = false
        if FileManager.default.fileExists(atPath: path, isDirectory: &directory),
            !overwrite || directory.boolValue
        {
            throw ToolError.invalidInput("Output already exists: \(path)")
        }
        return URL(fileURLWithPath: path)
    }

    static func write(_ data: Data, to url: URL, overwrite: Bool) throws {
        let manager = FileManager.default
        let parent = url.deletingLastPathComponent()
        do {
            try manager.createDirectory(at: parent, withIntermediateDirectories: true)
            if overwrite {
                try data.write(to: url, options: .atomic)
            } else {
                // Publish a complete file exclusively, even if another writer races the preflight.
                let staging = parent.appendingPathComponent(".\(UUID().uuidString).tmp")
                try data.write(to: staging, options: .withoutOverwriting)
                defer { try? manager.removeItem(at: staging) }
                try manager.linkItem(at: staging, to: url)
            }
        } catch {
            throw ToolError.executionFailed("Cannot write \(url.path): \(error.localizedDescription)")
        }
    }
}

public struct PDFMergeTool: CassettoTool {
    public struct Input: ToolInput {
        public let inputPaths: [String]
        public let outputPath: String
        public let overwrite: Bool?

        public init(inputPaths: [String], outputPath: String, overwrite: Bool? = nil) {
            self.inputPaths = inputPaths
            self.outputPath = outputPath
            self.overwrite = overwrite
        }

        public static let schema = ToolSchema(parameters: [
            ToolParameter(
                name: "inputPaths", description: "At least two PDFs in merge order.", kind: .filePathArray),
            ToolParameter(name: "outputPath", description: "Destination PDF.", kind: .filePath),
            ToolParameter(
                name: "overwrite", description: "Replace an existing file.", kind: .boolean,
                isRequired: false, defaultValue: .bool(false)),
        ])
    }

    public struct Output: ToolOutput {
        public let outputPath: String
        public let inputCount: Int
        public let totalPageCount: Int
        public let byteCount: Int
        /// Forms that stay visible but can no longer be filled in.
        public let inactiveFormCount: Int
        public var summary: String {
            "Merged \(inputCount) PDFs into \(totalPageCount) pages at \(outputPath)."
                + (inactiveFormCount > 0
                    ? " Only one form stays fillable; \(inactiveFormCount) kept its values as plain content."
                    : "")
        }
    }

    public init() {}

    public static let descriptor = ToolDescriptor(
        id: "pdf.merge", category: .documents, name: "Merge PDFs",
        summary: "Combine PDF files in the specified order.", inputSchema: Input.schema)

    public func run(_ input: Input, context: ToolContext) async throws -> Output {
        try context.checkCancellation()
        guard input.inputPaths.count >= 2 else {
            throw ToolError.invalidInput("Provide at least two PDF files.")
        }
        let overwrite = input.overwrite ?? false
        let destination = try PDFToolFiles.destination(input.outputPath, overwrite: overwrite)
        let documents = try input.inputPaths.map { path in
            try context.checkCancellation()
            return try PDFToolFiles.open(path)
        }
        let total = documents.reduce(0) { $0 + $1.pageCount }
        let merged = try PDFAssembly.assembled(
            documents.map { .init(document: $0, pages: Array(0..<$0.pageCount)) }
        ) { count in
            try context.checkCancellation()
            context.reportProgress(
                Double(count) / Double(total + 1), message: "Merged page \(count) of \(total).")
        }
        try context.checkCancellation()
        guard let data = merged.document.dataRepresentation(), !data.isEmpty else {
            throw ToolError.executionFailed("Cannot serialize merged PDF.")
        }
        try context.checkCancellation()
        try PDFToolFiles.write(data, to: destination, overwrite: overwrite)
        context.reportProgress(1, message: "Saved merged PDF.")
        return Output(
            outputPath: input.outputPath, inputCount: documents.count, totalPageCount: total,
            byteCount: data.count, inactiveFormCount: merged.inactiveFormCount)
    }
}
