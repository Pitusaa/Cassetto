import CassettoCore
import Foundation
import PDFKit

public struct PDFInfoTool: CassettoTool {
    public struct Input: ToolInput {
        public let inputPath: String
        public init(inputPath: String) { self.inputPath = inputPath }
        public static let schema = ToolSchema(parameters: [
            ToolParameter(name: "inputPath", description: "PDF file path", kind: .filePath)
        ])
    }
    public struct Output: ToolOutput {
        public let pageCount: Int
        public let fileSizeBytes: Int64
        public let isEncrypted: Bool
        public let isLocked: Bool
        public let pdfVersion: String
        public let title: String?
        public let author: String?
        public let subject: String?
        public let creator: String?
        public let producer: String?
        public let firstPageWidthPoints: Double?
        public let firstPageHeightPoints: Double?
        public let uniformPageSize: Bool
        public var summary: String { "PDF with \(pageCount) pages" }
    }
    public init() {}
    public static let descriptor = ToolDescriptor(
        id: "pdf.info", category: .documents, name: "PDF Info", summary: "Inspect a PDF",
        inputSchema: Input.schema)
    public func run(_ input: Input, context: ToolContext) async throws -> Output {
        try context.checkCancellation()
        let document = try openPDF(input.inputPath)
        let attrs = document.documentAttributes ?? [:]
        let first = document.page(at: 0)?.bounds(for: .mediaBox).size
        let uniform = (0..<document.pageCount).allSatisfy {
            document.page(at: $0)?.bounds(for: .mediaBox).size == first
        }
        let size =
            (try? FileManager.default.attributesOfItem(atPath: input.inputPath)[.size] as? NSNumber)?
            .int64Value ?? 0
        return Output(
            pageCount: document.pageCount, fileSizeBytes: size, isEncrypted: document.isEncrypted,
            isLocked: document.isLocked, pdfVersion: "\(document.majorVersion).\(document.minorVersion)",
            title: attrs[PDFDocumentAttribute.titleAttribute] as? String,
            author: attrs[PDFDocumentAttribute.authorAttribute] as? String,
            subject: attrs[PDFDocumentAttribute.subjectAttribute] as? String,
            creator: attrs[PDFDocumentAttribute.creatorAttribute] as? String,
            producer: attrs[PDFDocumentAttribute.producerAttribute] as? String,
            firstPageWidthPoints: first.map { Double($0.width) },
            firstPageHeightPoints: first.map { Double($0.height) }, uniformPageSize: uniform)
    }
}
