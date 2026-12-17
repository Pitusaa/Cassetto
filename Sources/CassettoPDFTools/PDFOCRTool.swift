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
        let (results, continuation) = AsyncStream.makeStream(of: Result<Output, any Error>.self)
        let work = Task(executorPreference: OCRExecutor.shared) {
            do {
                continuation.yield(.success(try await recognize(input, context: context)))
            } catch {
                continuation.yield(.failure(error))
            }
            continuation.finish()
        }
        // Vision cannot be interrupted while macOS prepares it, which can take a minute on first use.
        // The stream ends as soon as the caller cancels; the work stops by itself at its next check.
        let result = await withTaskCancellationHandler {
            await results.first { _ in true }
        } onCancel: {
            work.cancel()
        }
        guard let result else { throw ToolError.cancelled }
        return try result.get()
    }

    private func recognize(_ input: Input, context: ToolContext) async throws -> Output {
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
                guard let page = document.page(at: number - 1) else {
                    throw ToolError.executionFailed("Cannot load page \(number).")
                }
                let image = try PDFPageRenderer.render(page, dpi: dpi, maximumPixels: 100_000_000)
                try context.checkCancellation()
                let lines: [String]
                do {
                    lines = OCRLayout.text(
                        try recognize(image, level: level, languages: languages, context: context))
                } catch let error as ToolError {
                    throw error
                } catch {
                    throw ToolError.executionFailed(
                        "OCR failed on page \(number): \(error.localizedDescription)")
                }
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

    private func recognize(
        _ image: CGImage, level: VNRequestTextRecognitionLevel, languages: [String], context: ToolContext,
        canTurn: Bool = true
    ) throws -> [OCRLine] {
        let page = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        // Vision sometimes returns the Cyrillic letter "З" for a lone "3", which breaks copied numbers.
        let readsCyrillic = languages.contains { $0.hasPrefix("ru") || $0.hasPrefix("uk") }
        func lines(in area: CGRect) throws -> [OCRLine] {
            guard let crop = area == page ? image : image.cropping(to: area) else { return [] }
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = level
            request.recognitionLanguages = languages
            request.usesLanguageCorrection = true
            try VNImageRequestHandler(cgImage: crop, options: [:]).perform([request])
            // Image crops count from the top; Vision counts from the bottom.
            let bottom = page.height - area.maxY
            func place(_ point: CGPoint) -> CGPoint {
                CGPoint(x: point.x * area.width, y: bottom + point.y * area.height)
            }
            return (request.results ?? []).compactMap { result in
                guard let best = result.topCandidates(1).first?.string else { return nil }
                let text = readsCyrillic ? best : best.replacingOccurrences(of: "\u{0417}", with: "3")
                let box = result.boundingBox
                return OCRLine(
                    text: text, start: place(result.bottomLeft), end: place(result.bottomRight),
                    box: CGRect(
                        origin: place(box.origin),
                        size: CGSize(width: box.width * area.width, height: box.height * area.height)))
            }
        }

        let found = try lines(in: page)
        // Sideways pages lose lines, so read them again upright.
        let quarterTurns = Int((OCRLayout.angle(found) / (.pi / 2)).rounded())
        if canTurn, quarterTurns != 0, let upright = image.turned(quarterTurns: -quarterTurns) {
            return try recognize(
                upright, level: level, languages: languages, context: context, canTurn: false)
        }
        guard level == .accurate else { return found }
        // Vision can miss small print on a whole page that it reads well in a shorter strip.
        var extra: [OCRLine] = []
        let overlap = (page.height * 0.04).rounded()
        for strip in 0..<3 {
            try context.checkCancellation()
            let top = max(0, (page.height * CGFloat(strip) / 3).rounded() - overlap)
            let end = min(page.height, (page.height * CGFloat(strip + 1) / 3).rounded() + overlap)
            let found = try lines(in: CGRect(x: 0, y: top, width: page.width, height: end - top))
            // Lines cut by a strip edge are read in full by the neighboring strip.
            extra += found.filter { line in
                let margin = line.box.height * 0.3
                return (top == 0 || page.height - line.box.maxY > top + margin)
                    && (end == page.height || page.height - line.box.minY < end - margin)
            }
        }
        return OCRLayout.merge(extra, into: found)
    }
}

/// Keeps OCR off Swift's shared threads. Vision blocks its caller while it waits for work on those same
/// threads, so on a Mac with few cores it could wait forever.
private final class OCRExecutor: TaskExecutor {
    static let shared = OCRExecutor()
    private let queue = DispatchQueue(label: "dev.peretto.cassetto.ocr", qos: .userInitiated)

    func enqueue(_ job: consuming ExecutorJob) {
        let job = UnownedJob(job)
        queue.async { job.runSynchronously(on: self.asUnownedTaskExecutor()) }
    }
}

extension CGImage {
    /// Turns the image counterclockwise for positive values.
    fileprivate func turned(quarterTurns: Int) -> CGImage? {
        let sideways = quarterTurns % 2 != 0
        let size = CGSize(width: sideways ? height : width, height: sideways ? width : height)
        guard
            let bitmap = CGContext(
                data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8,
                bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { return nil }
        bitmap.translateBy(x: size.width / 2, y: size.height / 2)
        bitmap.rotate(by: CGFloat(quarterTurns) * .pi / 2)
        bitmap.draw(
            self,
            in: CGRect(
                x: -CGFloat(width) / 2, y: -CGFloat(height) / 2, width: CGFloat(width),
                height: CGFloat(height)))
        return bitmap.makeImage()
    }
}
