import CassettoCore
import CoreGraphics
import Foundation
import ImageIO
import PDFKit
import UniformTypeIdentifiers

public struct PDFExportImagesTool: CassettoTool {
    public struct Input: ToolInput {
        public let inputPath: String
        public let outputDirectory: String
        public let format: String?
        public let dpi: Int?
        public let jpegQuality: Double?
        public let pages: String?
        public let prefix: String?
        public let overwrite: Bool?
        public init(
            inputPath: String, outputDirectory: String, format: String? = nil, dpi: Int? = nil,
            jpegQuality: Double? = nil, pages: String? = nil, prefix: String? = nil, overwrite: Bool? = nil
        ) {
            self.inputPath = inputPath
            self.outputDirectory = outputDirectory
            self.format = format
            self.dpi = dpi
            self.jpegQuality = jpegQuality
            self.pages = pages
            self.prefix = prefix
            self.overwrite = overwrite
        }
        public static let schema = ToolSchema(parameters: [
            ToolParameter(name: "inputPath", description: "PDF file path", kind: .filePath),
            ToolParameter(name: "outputDirectory", description: "Output directory", kind: .directoryPath),
            ToolParameter(
                name: "format", description: "Image format", kind: .choice(["png", "jpeg"]),
                isRequired: false, defaultValue: .string("png")),
            ToolParameter(
                name: "dpi", description: "Resolution from 72 to 600 DPI", kind: .integer, isRequired: false,
                defaultValue: .integer(150)),
            ToolParameter(
                name: "jpegQuality", description: "JPEG quality from 0.1 to 1", kind: .number,
                isRequired: false, defaultValue: .number(0.9)),
            ToolParameter(
                name: "pages", description: "Page ranges; empty for all", kind: .string, isRequired: false),
            ToolParameter(
                name: "prefix", description: "Output filename prefix", kind: .string, isRequired: false),
            ToolParameter(
                name: "overwrite", description: "Overwrite existing files", kind: .boolean, isRequired: false,
                defaultValue: .bool(false)),
        ])
    }
    public struct Output: ToolOutput {
        public let outputPaths: [String]
        public let exportedCount: Int
        public let format: String
        public let dpi: Int
        public var summary: String { "Exported \(exportedCount) images" }
    }
    public init() {}
    public static let descriptor = ToolDescriptor(
        id: "pdf.export_images", category: .documents, name: "Export PDF Images",
        summary: "Render PDF pages as images", inputSchema: Input.schema)
    public func run(_ input: Input, context: ToolContext) async throws -> Output {
        let doc = try openPDF(input.inputPath, unlocked: true)
        let format = input.format ?? "png"
        let dpi = input.dpi ?? 150
        let quality = input.jpegQuality ?? 0.9
        guard ["png", "jpeg"].contains(format), (72...600).contains(dpi), quality.isFinite,
            (0.1...1.0).contains(quality)
        else { throw ToolError.invalidInput("Invalid image format, DPI or JPEG quality.") }
        let selected: [Int]
        if let pages = input.pages, !pages.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            selected = try pageRanges(pages, count: doc.pageCount).flatMap { $0 }
        } else {
            selected = Array(1...max(doc.pageCount, 1)).prefix(doc.pageCount).map { $0 }
        }
        let base = try outputBase(input.prefix, inputPath: input.inputPath)
        let dir = URL(fileURLWithPath: input.outputDirectory)
        let urls = selected.map {
            dir.appendingPathComponent("\(base)_\($0).\(format == "jpeg" ? "jpg" : "png")")
        }
        try prepareOutputs(urls, directory: input.outputDirectory, overwrite: input.overwrite ?? false)
        for (index, number) in selected.enumerated() {
            try context.checkCancellation()
            guard let page = doc.page(at: number - 1), let cgPage = page.pageRef else {
                throw ToolError.executionFailed("Cannot read page \(number).")
            }
            let bounds = cgPage.getBoxRect(.mediaBox)
            let rotation = ((cgPage.rotationAngle % 360) + 360) % 360
            let rotated = rotation == 90 || rotation == 270
            let scale = Double(dpi) / 72
            let width = Int(ceil((rotated ? bounds.height : bounds.width) * scale))
            let height = Int(ceil((rotated ? bounds.width : bounds.height) * scale))
            guard width > 0, height > 0,
                let bitmap = CGContext(
                    data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
            else { throw ToolError.executionFailed("Cannot create image for page \(number).") }
            bitmap.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
            bitmap.fill(CGRect(x: 0, y: 0, width: width, height: height))
            bitmap.concatenate(
                cgPage.getDrawingTransform(
                    .mediaBox, rect: CGRect(x: 0, y: 0, width: width, height: height), rotate: 0,
                    preserveAspectRatio: true))
            bitmap.drawPDFPage(cgPage)
            guard let image = bitmap.makeImage(),
                let destination = CGImageDestinationCreateWithURL(
                    urls[index] as CFURL,
                    (format == "png" ? UTType.png.identifier : UTType.jpeg.identifier) as CFString, 1, nil)
            else { throw ToolError.executionFailed("Cannot create image destination.") }
            CGImageDestinationAddImage(
                destination, image,
                format == "jpeg" ? [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary : nil
            )
            guard CGImageDestinationFinalize(destination) else {
                throw ToolError.executionFailed("Cannot write \(urls[index].path).")
            }
            context.reportProgress(
                Double(index + 1) / Double(selected.count),
                message: "Exported \(index + 1) of \(selected.count)")
        }
        return Output(outputPaths: urls.map(\.path), exportedCount: urls.count, format: format, dpi: dpi)
    }
}
