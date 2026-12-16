import CassettoCore
import CoreGraphics
import Foundation
import PDFKit
import Vision

public struct PDFOCRPageResult: Codable, Sendable {
    public let pageNumber: Int
    public let text: String
    public let lineCount: Int
}

public struct PDFOCRTool: CassettoTool {
    public struct Input: ToolInput {
        public let inputPath: String
        public let pages: String?
        public let languages: [String]?
        public let recognitionLevel: String?
        public let dpi: Int?
        public let outputTextPath: String?
        public let overwrite: Bool?

        public init(
            inputPath: String, pages: String? = nil, languages: [String]? = nil,
            recognitionLevel: String? = nil, dpi: Int? = nil, outputTextPath: String? = nil,
            overwrite: Bool? = nil
        ) {
            self.inputPath = inputPath
            self.pages = pages
            self.languages = languages
            self.recognitionLevel = recognitionLevel
            self.dpi = dpi
            self.outputTextPath = outputTextPath
            self.overwrite = overwrite
        }

        public static let schema = ToolSchema(parameters: [
            ToolParameter(name: "inputPath", description: "Source PDF.", kind: .filePath),
            ToolParameter(
                name: "pages",
                description: "One-based ranges, e.g. 1-3,5. Empty selects all pages in document order.",
                kind: .string, isRequired: false),
            ToolParameter(
                name: "languages", description: "Recognition languages in priority order.",
                kind: .stringArray, isRequired: false,
                defaultValue: .array(defaultLanguages.map(JSONValue.string))),
            ToolParameter(
                name: "recognitionLevel", description: "Vision recognition mode.",
                kind: .choice(["accurate", "fast"]), isRequired: false, defaultValue: .string("accurate")),
            ToolParameter(
                name: "dpi", description: "Render resolution from 72 to 400 DPI.", kind: .integer,
                isRequired: false, defaultValue: .integer(200)),
            ToolParameter(
                name: "outputTextPath", description: "Optional UTF-8 text file.", kind: .filePath,
                isRequired: false),
            ToolParameter(
                name: "overwrite", description: "Replace an existing text file.", kind: .boolean,
                isRequired: false, defaultValue: .bool(false)),
        ])
    }

    public struct Output: ToolOutput {
        public let pages: [PDFOCRPageResult]
        public let fullText: String
        public let pageCount: Int
        public let characterCount: Int
        public let outputTextPath: String?
        public var summary: String { "Recognized \(characterCount) characters across \(pageCount) pages." }
    }

    private static let defaultLanguages = ["en-US", "es-ES"]
    public init() {}

    public static let descriptor = ToolDescriptor(
        id: "pdf.ocr", category: .documents, name: "PDF OCR",
        summary: "Recognize text locally in selected PDF pages with Vision.", inputSchema: Input.schema)

    public func run(_ input: Input, context: ToolContext) async throws -> Output {
        try context.checkCancellation()
        let dpi = input.dpi ?? 200
        guard (72...400).contains(dpi) else { throw ToolError.invalidInput("DPI must be 72 through 400.") }
        let level: VNRequestTextRecognitionLevel
        switch input.recognitionLevel ?? "accurate" {
        case "accurate": level = .accurate
        case "fast": level = .fast
        default: throw ToolError.invalidInput("Expected accurate or fast recognition.")
        }
        let languages = input.languages ?? Self.defaultLanguages
        guard !languages.isEmpty,
            languages.allSatisfy({ !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
        else { throw ToolError.invalidInput("Provide nonempty recognition languages.") }

        let document = try PDFToolFiles.open(input.inputPath)
        let selection = try selectedPages(input.pages, count: document.pageCount)
        let overwrite = input.overwrite ?? false
        let destination = try input.outputTextPath.map {
            try PDFToolFiles.destination($0, overwrite: overwrite)
        }
        var results: [PDFOCRPageResult] = []
        for number in selection {
            try context.checkCancellation()
            let result = try autoreleasepool {
                guard let page = document.page(at: number - 1)?.pageRef else {
                    throw ToolError.executionFailed("Cannot load page \(number).")
                }
                let image = try render(page, dpi: dpi)
                try context.checkCancellation()
                let request = VNRecognizeTextRequest()
                request.recognitionLevel = level
                request.recognitionLanguages = languages
                request.usesLanguageCorrection = true
                do {
                    try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
                } catch {
                    throw ToolError.executionFailed(
                        "OCR failed on page \(number): \(error.localizedDescription)")
                }
                let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
                return PDFOCRPageResult(
                    pageNumber: number, text: lines.joined(separator: "\n"), lineCount: lines.count)
            }
            results.append(result)
            context.reportProgress(
                Double(results.count) / Double(selection.count), message: "Recognized page \(number).")
        }
        try context.checkCancellation()
        let text = results.map(\.text).joined(separator: "\n\n")
        if let destination {
            try PDFToolFiles.write(Data(text.utf8), to: destination, overwrite: overwrite)
        }
        return Output(
            pages: results, fullText: text, pageCount: results.count, characterCount: text.count,
            outputTextPath: input.outputTextPath)
    }

    private func selectedPages(_ pages: String?, count: Int) throws -> IndexSet {
        let selection = pages?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !selection.isEmpty else { return IndexSet(integersIn: 1...count) }
        var result = IndexSet()
        for token in selection.split(separator: ",", omittingEmptySubsequences: false) {
            let bounds = token.split(separator: "-", omittingEmptySubsequences: false)
            let invalid = ToolError.invalidInput(
                "Invalid page range '\(token)'. Use pages 1 through \(count).")
            guard bounds.count <= 2 else { throw invalid }
            func number(_ value: Substring) throws -> Int {
                let digits = value.trimmingCharacters(in: .whitespaces)
                guard digits.allSatisfy({ $0.isASCII && $0.isNumber }), let n = Int(digits),
                    (1...count).contains(n)
                else { throw invalid }
                return n
            }
            let start = try number(bounds[0])
            let end = bounds.count == 2 ? try number(bounds[1]) : start
            guard start <= end else { throw invalid }
            result.insert(integersIn: start...end)
        }
        return result
    }

    private func render(_ page: CGPDFPage, dpi: Int) throws -> CGImage {
        let box = page.getBoxRect(.cropBox)
        let sideways = page.rotationAngle % 180 != 0
        let scale = CGFloat(dpi) / 72
        let width = ceil((sideways ? box.height : box.width) * scale)
        let height = ceil((sideways ? box.width : box.height) * scale)
        // Bound bitmap allocation before converting untrusted page dimensions to integers.
        guard width > 0, height > 0, width * height <= 100_000_000,
            let bitmap = CGContext(
                data: nil, width: Int(width), height: Int(height), bitsPerComponent: 8,
                bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { throw ToolError.invalidInput("Invalid or oversized PDF page. Try a lower DPI.") }
        let rect = CGRect(x: 0, y: 0, width: width, height: height)
        bitmap.setFillColor(gray: 1, alpha: 1)
        bitmap.fill(rect)
        bitmap.concatenate(
            page.getDrawingTransform(.cropBox, rect: rect, rotate: 0, preserveAspectRatio: true))
        bitmap.drawPDFPage(page)
        guard let image = bitmap.makeImage() else {
            throw ToolError.executionFailed("Cannot render PDF page.")
        }
        return image
    }
}
