import CassettoCore
import CassettoPDFTools
import CoreGraphics
import Foundation
import ImageIO
import PDFKit
import Testing

@Suite("Basic PDF tools")
struct PDFBasicToolsTests {
    func fixture() throws -> (URL, URL) {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let pdf = dir.appendingPathComponent("sample.pdf")
        var rect = CGRect(x: 0, y: 0, width: 144, height: 72)
        let context = try #require(CGContext(pdf as CFURL, mediaBox: &rect, nil))
        for _ in 0..<3 {
            context.beginPDFPage(nil)
            context.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
            context.fill(CGRect(x: 10, y: 10, width: 20, height: 20))
            context.endPDFPage()
        }
        context.closePDF()
        return (dir, pdf)
    }

    @Test func infoAndSplit() async throws {
        let (dir, pdf) = try fixture()
        defer { try? FileManager.default.removeItem(at: dir) }
        let info = try await PDFInfoTool().run(.init(inputPath: pdf.path), context: ToolContext())
        #expect(info.pageCount == 3)
        #expect(info.firstPageWidthPoints == 144)
        #expect(info.uniformPageSize)
        #expect(info.fileSizeBytes > 0)
        let output = dir.appendingPathComponent("split")
        let input = PDFSplitTool.Input(inputPath: pdf.path, outputDirectory: output.path, ranges: "1-2,3")
        let result = try await PDFSplitTool().run(input, context: ToolContext())
        #expect(result.fileCount == 2)
        #expect(result.totalPagesWritten == 3)
        #expect(PDFDocument(url: URL(fileURLWithPath: result.outputPaths[0]))?.pageCount == 2)
        await #expect(throws: ToolError.self) { try await PDFSplitTool().run(input, context: ToolContext()) }
        let overwritten = try await PDFSplitTool().run(
            .init(inputPath: pdf.path, outputDirectory: output.path, ranges: "1-2,3", overwrite: true),
            context: ToolContext())
        #expect(overwritten.fileCount == 2)
        let every = try await PDFSplitTool().run(
            .init(
                inputPath: pdf.path, outputDirectory: dir.appendingPathComponent("every").path,
                mode: "every_page"), context: ToolContext())
        #expect(every.fileCount == 3)
    }

    @Test func invalidInputs() async throws {
        let (dir, pdf) = try fixture()
        defer { try? FileManager.default.removeItem(at: dir) }
        await #expect(throws: ToolError.self) {
            try await PDFInfoTool().run(
                .init(inputPath: dir.appendingPathComponent("missing.pdf").path), context: ToolContext())
        }
        for range in ["", "3-1", "0", "4", "1,,2", "1-2-3"] {
            await #expect(throws: ToolError.self) {
                try await PDFSplitTool().run(
                    .init(inputPath: pdf.path, outputDirectory: dir.path, ranges: range),
                    context: ToolContext())
            }
        }
        await #expect(throws: ToolError.self) {
            try await PDFExportImagesTool().run(
                .init(inputPath: pdf.path, outputDirectory: dir.path, dpi: 71), context: ToolContext())
        }
        await #expect(throws: ToolError.self) {
            try await PDFExportImagesTool().run(
                .init(inputPath: pdf.path, outputDirectory: dir.path, pages: "4"), context: ToolContext())
        }
    }

    @Test func exportImages() async throws {
        let (dir, pdf) = try fixture()
        defer { try? FileManager.default.removeItem(at: dir) }
        for format in ["png", "jpeg"] {
            let output = dir.appendingPathComponent(format)
            let input = PDFExportImagesTool.Input(
                inputPath: pdf.path, outputDirectory: output.path, format: format, dpi: 72, pages: "1,3")
            let result = try await PDFExportImagesTool().run(input, context: ToolContext())
            #expect(result.exportedCount == 2)
            let source = try #require(
                CGImageSourceCreateWithURL(URL(fileURLWithPath: result.outputPaths[0]) as CFURL, nil))
            let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
            #expect(image.width == 144)
            #expect(image.height == 72)
            #expect(
                CGImageSourceGetType(source) as String? == (format == "png" ? "public.png" : "public.jpeg"))
            await #expect(throws: ToolError.self) {
                try await PDFExportImagesTool().run(input, context: ToolContext())
            }
            let overwritten = try await PDFExportImagesTool().run(
                .init(
                    inputPath: pdf.path, outputDirectory: output.path, format: format, dpi: 72, pages: "1,3",
                    overwrite: true), context: ToolContext())
            #expect(overwritten.exportedCount == 2)
        }
    }
}
