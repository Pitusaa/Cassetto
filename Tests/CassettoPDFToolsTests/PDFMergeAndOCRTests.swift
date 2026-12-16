import CassettoCore
import CassettoPDFTools
import CoreGraphics
import CoreText
import Foundation
import PDFKit
import Testing

@Suite("PDF merge and OCR")
struct PDFMergeAndOCRTests {
    private let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)

    private func pdf(_ labels: [String], encrypted: Bool = false) throws -> String {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appendingPathComponent("\(UUID().uuidString).pdf")
        var box = CGRect(x: 0, y: 0, width: 500, height: 240)
        let info =
            encrypted
            ? [kCGPDFContextUserPassword as String: "test", kCGPDFContextOwnerPassword as String: "owner"]
                as CFDictionary : nil
        let canvas = try #require(CGContext(file as CFURL, mediaBox: &box, info))
        let font = CTFontCreateWithName("Helvetica-Bold" as CFString, 42, nil)
        for label in labels {
            canvas.beginPDFPage(nil)
            canvas.setFillColor(gray: 0, alpha: 1)
            canvas.textPosition = CGPoint(x: 40, y: 110)
            let string = NSAttributedString(
                string: label,
                attributes: [
                    NSAttributedString.Key(kCTFontAttributeName as String): font
                ])
            CTLineDraw(CTLineCreateWithAttributedString(string), canvas)
            canvas.endPDFPage()
        }
        canvas.closePDF()
        return file.path
    }

    private func expectInvalid(_ operation: () async throws -> Void) async throws {
        do {
            try await operation()
            Issue.record("Expected invalid input")
        } catch ToolError.invalidInput {}
    }

    @Test func mergeInOrder() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let first = try pdf(["FIRST", "SECOND"])
        let second = try pdf(["THIRD"])
        let url = folder.appendingPathComponent("nested/merged.pdf")
        let result = try await PDFMergeTool().run(
            .init(inputPaths: [second, first], outputPath: url.path),
            context: ToolContext())
        #expect(result.inputCount == 2)
        #expect(result.outputPath == url.path)
        #expect(result.totalPageCount == 3)
        #expect(result.byteCount == (try Data(contentsOf: url)).count)
        let merged = try #require(PDFDocument(url: url))
        let labels = (0..<merged.pageCount).compactMap {
            merged.page(at: $0)?.string?.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        #expect(labels == ["THIRD", "FIRST", "SECOND"])
    }

    @Test func mergeOverwriteAndJSON() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let source = try pdf(["HELLO"])
        let url = folder.appendingPathComponent("existing.pdf")
        try Data("original".utf8).write(to: url)
        let tool = AnyCassettoTool(PDFMergeTool())
        #expect(tool.id == "pdf.merge")
        var args: [String: JSONValue] = [
            "inputPaths": .array([.string(source), .string(source)]),
            "outputPath": .string(url.path),
        ]
        try await expectInvalid { _ = try await tool.execute(arguments: .object(args)) }
        #expect(try String(contentsOf: url, encoding: .utf8) == "original")
        args["overwrite"] = .bool(true)
        let result = try await tool.execute(arguments: .object(args))
        #expect(result.payload.objectValue?["totalPageCount"] == .integer(2))
        #expect(PDFDocument(url: url)?.pageCount == 2)
    }

    @Test func invalidInputs() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let valid = try pdf(["HELLO"])
        let locked = try pdf(["PRIVATE"], encrypted: true)
        try #require(PDFDocument(url: URL(fileURLWithPath: locked))?.isLocked == true)
        let url = folder.appendingPathComponent("output.pdf")
        for paths in [
            [], [valid], [valid, locked], [valid, folder.appendingPathComponent("missing.pdf").path],
        ] {
            try await expectInvalid {
                _ = try await PDFMergeTool().run(
                    .init(inputPaths: paths, outputPath: url.path), context: ToolContext())
            }
        }
        #expect(!FileManager.default.fileExists(atPath: url.path))
        for input in [
            PDFOCRTool.Input(inputPath: locked), .init(inputPath: valid, dpi: 71),
            .init(inputPath: valid, dpi: 401), .init(inputPath: valid, recognitionLevel: "unknown"),
            .init(inputPath: valid, languages: []),
        ] {
            try await expectInvalid { _ = try await PDFOCRTool().run(input, context: ToolContext()) }
        }
    }

    @Test func cancellationAfterFirstPagePreventsWriting() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let path = try pdf(["HELLO WORLD", "GREEN TREE"])
        let url = folder.appendingPathComponent("cancelled")
        let context = ToolContext { progress in
            #expect((progress.fraction ?? 0) > 0)
            withUnsafeCurrentTask { $0?.cancel() }
        }
        for tool in [AnyCassettoTool(PDFMergeTool()), AnyCassettoTool(PDFOCRTool())] {
            let arguments: JSONValue =
                tool.id == "pdf.merge"
                ? .object([
                    "inputPaths": .array([.string(path), .string(path)]), "outputPath": .string(url.path),
                ])
                : .object([
                    "inputPath": .string(path), "pages": .string(""), "outputTextPath": .string(url.path),
                ])
            let task = Task { try await tool.execute(arguments: arguments, context: context) }
            await #expect(throws: ToolError.cancelled) { try await task.value }
            #expect(!FileManager.default.fileExists(atPath: url.path))
        }
    }

    @Test func invalidRanges() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let path = try pdf(["HELLO", "WORLD"])
        for pages in ["0", "3", "2-1", "1-3", "1-", "-1", "1--2", "1,,2", ",2", "1,", "a", "+1", "1-2-2"] {
            try await expectInvalid {
                _ = try await PDFOCRTool().run(.init(inputPath: path, pages: pages), context: ToolContext())
            }
        }
    }

    @Test func recognizeSelectionAndWriteText() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let path = try pdf(["HELLO WORLD", "BLUE SKY", "SKIPPED", "GREEN TREE"])
        let url = folder.appendingPathComponent("nested/text.txt")
        let input = PDFOCRTool.Input(inputPath: path, pages: "4, 1-2,2", outputTextPath: url.path)
        let result = try await PDFOCRTool().run(input, context: ToolContext())
        #expect(result.pageCount == 3)
        #expect(result.pages.map(\.pageNumber) == [1, 2, 4])
        #expect(result.pages.allSatisfy { $0.lineCount > 0 })
        for (page, word) in zip(result.pages, ["HELLO", "BLUE", "GREEN"]) {
            #expect(page.text.uppercased().contains(word))
        }
        #expect(result.characterCount == result.fullText.count)
        #expect(result.fullText == result.pages.map(\.text).joined(separator: "\n\n"))
        #expect(result.outputTextPath == url.path)
        #expect(try String(contentsOf: url, encoding: .utf8) == result.fullText)
        try await expectInvalid { _ = try await PDFOCRTool().run(input, context: ToolContext()) }
        let replacement = try await PDFOCRTool().run(
            .init(
                inputPath: path, pages: "2", languages: ["en-US"],
                recognitionLevel: "fast", dpi: 144, outputTextPath: url.path, overwrite: true),
            context: ToolContext())
        #expect(try String(contentsOf: url, encoding: .utf8) == replacement.fullText)
        #expect(replacement.fullText.uppercased().contains("BLUE"))
    }

    @Test func recognizeAllViaJSON() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let path = try pdf(["HELLO WORLD", "GREEN TREE"])
        let tool = AnyCassettoTool(PDFOCRTool())
        #expect(tool.id == "pdf.ocr")
        let result = try await tool.execute(arguments: .object(["inputPath": .string(path)]))
        let output = try result.payload.decode(PDFOCRTool.Output.self)
        #expect(output.pageCount == 2)
        #expect(output.fullText.uppercased().contains("WORLD"))
        #expect(output.fullText.uppercased().contains("TREE"))
        #expect(output.outputTextPath == nil)
    }
}
