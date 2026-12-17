import AppKit
import CassettoCore
import CassettoPDFTools
import Foundation
import ImageIO
import PDFKit
import Testing

/// Checks what ends up inside the files, not only that files exist with the expected size.
@Suite("PDF content fidelity")
struct PDFContentFidelityTests {
    private let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    private let size = CGSize(width: 600, height: 800)

    private struct Label {
        let text: String
        let x: CGFloat
        let y: CGFloat
        var size: CGFloat = 12
    }

    private func pdf(_ pages: [[Label]], restricted: Bool = false) throws -> URL {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("\(UUID().uuidString).pdf")
        var box = CGRect(origin: .zero, size: size)
        let options =
            restricted
            ? [kCGPDFContextOwnerPassword: "owner", kCGPDFContextAllowsCopying: false] as CFDictionary : nil
        let canvas = try #require(CGContext(url as CFURL, mediaBox: &box, options))
        for labels in pages {
            canvas.beginPDFPage(nil)
            for label in labels {
                canvas.textPosition = CGPoint(x: label.x, y: label.y)
                let font = NSFont(name: "Helvetica", size: label.size)!
                CTLineDraw(
                    CTLineCreateWithAttributedString(
                        NSAttributedString(string: label.text, attributes: [.font: font])), canvas)
            }
            canvas.endPDFPage()
        }
        canvas.closePDF()
        return url
    }

    /// Pages with one bookmark each, a link from the first page to the last, and fields on request.
    /// Written by hand because PDFKit does not produce a working form from scratch.
    private func document(_ name: String, pages: Int, fields: [Int: String] = [:]) throws -> URL {
        // Objects: 1 catalog, 2 page tree, 3 outline, 4 info, 5 font, 6 form, 7 link, then four per page.
        func id(_ page: Int, _ part: Int) -> Int { 8 + page * 4 + part }
        let kids = (0..<pages).map { "\(id($0, 0)) 0 R" }.joined(separator: " ")
        let filled = fields.keys.sorted().map { "\(id($0, 2)) 0 R" }.joined(separator: " ")
        var objects = [
            "<< /Type /Catalog /Pages 2 0 R /Outlines 3 0 R \(fields.isEmpty ? "" : "/AcroForm 6 0 R") >>",
            "<< /Type /Pages /Kids [\(kids)] /Count \(pages) >>",
            "<< /Type /Outlines /First \(id(0, 3)) 0 R /Last \(id(pages - 1, 3)) 0 R /Count \(pages) >>",
            "<< /Title (Title \(name)) >>",
            "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>",
            "<< /Fields [\(filled)] /DA (/F 12 Tf 0 g) /DR << /Font << /F 5 0 R >> >> >>",
            "<< /Type /Annot /Subtype /Link /Rect [60 500 140 520] /Dest [\(id(pages - 1, 0)) 0 R /Fit] >>",
        ]
        for page in 0..<pages {
            let content = "BT /F 12 Tf 60 700 Td (\(name) \(page + 1)) Tj ET"
            let annotations = (page == 0 ? "7 0 R " : "") + (fields[page] == nil ? "" : "\(id(page, 2)) 0 R")
            let next = page + 1 < pages ? "/Next \(id(page + 1, 3)) 0 R" : ""
            let previous = page > 0 ? "/Prev \(id(page - 1, 3)) 0 R" : ""
            objects += [
                "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 600 800] /Contents \(id(page, 1)) 0 R "
                    + "/Resources << /Font << /F 5 0 R >> >> /Annots [\(annotations)] >>",
                "<< /Length \(content.utf8.count) >>\nstream\n\(content)\nendstream",
                "<< /Type /Annot /Subtype /Widget /FT /Tx /T (\(name)\(page)) /V (\(fields[page] ?? "")) "
                    + "/DA (/F 12 Tf 0 g) /Rect [60 600 260 624] /F 4 /P \(id(page, 0)) 0 R >>",
                "<< /Title (\(name) \(page + 1)) /Parent 3 0 R /Dest [\(id(page, 0)) 0 R /Fit] "
                    + "\(next) \(previous) >>",
            ]
        }
        return try write(objects)
    }

    /// Saves numbered objects as a PDF. The first is the catalog and the fourth the document info.
    private func write(_ objects: [String]) throws -> URL {
        var file = "%PDF-1.4\n"
        var offsets = ""
        for (index, object) in objects.enumerated() {
            offsets += String(format: "%010d 00000 n \n", file.utf8.count)
            file += "\(index + 1) 0 obj\n\(object)\nendobj\n"
        }
        let start = file.utf8.count
        file += "xref\n0 \(objects.count + 1)\n0000000000 65535 f \n\(offsets)"
        file += "trailer\n<< /Size \(objects.count + 1) /Root 1 0 R /Info 4 0 R >>\n"
        file += "startxref\n\(start)\n%%EOF\n"
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("\(UUID().uuidString).pdf")
        try Data(file.utf8).write(to: url)
        return url
    }

    private func bookmarks(_ document: PDFDocument) -> [String] {
        guard let root = document.outlineRoot else { return [] }
        return (0..<root.numberOfChildren).compactMap { root.child(at: $0) }.map { item in
            let page = item.destination?.page.map { document.index(for: $0) + 1 } ?? 0
            return "\(item.label ?? "") @\(page)"
        }
    }

    private func fields(_ document: PDFDocument) -> [String] {
        (0..<document.pageCount).flatMap { document.page(at: $0)?.annotations ?? [] }
            .compactMap(\.fieldName)
    }

    private func linkTarget(_ document: PDFDocument, page: Int) -> Int? {
        let link = document.page(at: page)?.annotations.first { $0.type == "Link" }
        let destination = link?.destination ?? (link?.action as? PDFActionGoTo)?.destination
        return destination?.page.map { document.index(for: $0) }
    }

    /// Bounds of everything that is not white, as fractions of the image measured from the top left.
    private func inkBounds(_ path: String) throws -> CGRect {
        let source = try #require(CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        let (width, height) = (image.width, image.height)
        var pixels = [UInt8](repeating: 255, count: width * height)
        let context = try #require(
            CGContext(
                data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let ink = pixels.indices.filter { pixels[$0] < 200 }
        let columns = ink.map { $0 % width }
        let left = try #require(columns.min())
        let right = try #require(columns.max())
        let top = try #require(ink.first) / width
        let bottom = try #require(ink.last) / width
        return CGRect(
            x: Double(left) / Double(width), y: Double(top) / Double(height),
            width: Double(right - left + 1) / Double(width),
            height: Double(bottom - top + 1) / Double(height))
    }

    private func export(_ url: URL, dpi: Int) async throws -> CGRect {
        let result = try await PDFExportImagesTool().run(
            .init(
                inputPath: url.path, outputDirectory: folder.appendingPathComponent("\(dpi)").path, dpi: dpi,
                overwrite: true), context: ToolContext())
        return try inkBounds(result.outputPaths[0])
    }

    private func expect(_ actual: CGRect, equals expected: CGRect) {
        for (a, b) in [
            (actual.minX, expected.minX), (actual.minY, expected.minY), (actual.maxX, expected.maxX),
            (actual.maxY, expected.maxY),
        ] { #expect(abs(a - b) < 0.01, "\(actual) is not \(expected)") }
    }

    private func ocr(_ url: URL) async throws -> [String] {
        let result = try await PDFOCRTool().run(.init(inputPath: url.path), context: ToolContext())
        return result.fullText.components(separatedBy: "\n")
    }

    @Test(arguments: [72, 150, 300]) func exportFillsTheImage(dpi: Int) async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = try pdf([[]])
        let document = try #require(PDFDocument(url: url))
        let page = try #require(document.page(at: 0))
        // An annotation also proves that notes and form values reach the image.
        let note = PDFAnnotation(
            bounds: CGRect(x: 60, y: 80, width: 480, height: 640), forType: .square, withProperties: nil)
        note.color = .black
        note.interiorColor = .black
        page.addAnnotation(note)
        #expect(document.write(to: url))
        expect(try await export(url, dpi: dpi), equals: CGRect(x: 0.1, y: 0.1, width: 0.8, height: 0.8))
    }

    @Test func exportFollowsCropAndRotation() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = try pdf([[]])
        let document = try #require(PDFDocument(url: url))
        let page = try #require(document.page(at: 0))
        let note = PDFAnnotation(
            bounds: CGRect(x: 100, y: 500, width: 100, height: 100), forType: .square, withProperties: nil)
        note.color = .black
        note.interiorColor = .black
        page.addAnnotation(note)
        page.setBounds(CGRect(x: 100, y: 200, width: 400, height: 400), for: .cropBox)
        #expect(document.write(to: url))
        expect(try await export(url, dpi: 150), equals: CGRect(x: 0, y: 0, width: 0.25, height: 0.25))
        page.rotation = 90
        #expect(document.write(to: url))
        expect(try await export(url, dpi: 150), equals: CGRect(x: 0.75, y: 0, width: 0.25, height: 0.25))
    }

    @Test func mergeKeepsBookmarksLinksTitleAndForm() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let first = try document("A", pages: 2)
        let second = try document("B", pages: 3, fields: [1: "kept value"])
        let third = try document("C", pages: 1, fields: [0: "visible value"])
        let output = folder.appendingPathComponent("merged.pdf")
        let result = try await PDFMergeTool().run(
            .init(inputPaths: [first.path, second.path, third.path], outputPath: output.path),
            context: ToolContext())
        let merged = try #require(PDFDocument(url: output))
        #expect(
            (0..<merged.pageCount).map {
                merged.page(at: $0)?.string?.trimmingCharacters(in: .whitespacesAndNewlines)
            } == ["A 1", "A 2", "B 1", "B 2", "B 3", "C 1"])
        #expect(bookmarks(merged) == ["A 1 @1", "A 2 @2", "B 1 @3", "B 2 @4", "B 3 @5", "C 1 @6"])
        #expect(linkTarget(merged, page: 0) == 1)
        #expect(linkTarget(merged, page: 2) == 4)
        #expect(merged.documentAttributes?[PDFDocumentAttribute.titleAttribute] as? String == "Title A")
        #expect(fields(merged).contains("B1"))
        #expect(result.inactiveFormCount == 1)
        let catalog = try #require(merged.documentRef?.catalog)
        var form: CGPDFDictionaryRef?
        #expect(CGPDFDictionaryGetDictionary(catalog, "AcroForm", &form))
    }

    @Test func splitKeepsOnlyWhatBelongsToEachFile() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let source = try document("A", pages: 4, fields: [0: "first value", 2: "other value"])
        let result = try await PDFSplitTool().run(
            .init(inputPath: source.path, outputDirectory: folder.path, ranges: "1-2,3-4", prefix: "part"),
            context: ToolContext())
        let parts = try result.outputPaths.map {
            try #require(PDFDocument(url: URL(fileURLWithPath: $0)))
        }
        #expect(bookmarks(parts[0]) == ["A 1 @1", "A 2 @2"])
        #expect(bookmarks(parts[1]) == ["A 3 @1", "A 4 @2"])
        #expect(fields(parts[0]) == ["A0"])
        #expect(fields(parts[1]) == ["A2"])
        #expect(linkTarget(parts[0], page: 0) == nil)
        #expect(parts[1].documentAttributes?[PDFDocumentAttribute.titleAttribute] as? String == "Title A")
        // Values from pages left out must not travel inside the file.
        #expect(formValues(parts[0]) == ["first value"])
        #expect(formValues(parts[1]) == ["other value"])
    }

    private func formValues(_ document: PDFDocument) -> [String] {
        var form: CGPDFDictionaryRef?
        var entries: CGPDFArrayRef?
        guard let catalog = document.documentRef?.catalog,
            CGPDFDictionaryGetDictionary(catalog, "AcroForm", &form), let form,
            CGPDFDictionaryGetArray(form, "Fields", &entries), let entries
        else { return [] }
        return (0..<CGPDFArrayGetCount(entries)).compactMap { index in
            var field: CGPDFDictionaryRef?
            var value: CGPDFStringRef?
            guard CGPDFArrayGetDictionary(entries, index, &field), let field,
                CGPDFDictionaryGetString(field, "V", &value), let value
            else { return nil }
            return CGPDFStringCopyTextString(value) as String?
        }
    }

    @Test(.timeLimit(.minutes(1))) func sharedBookmarksCannotMultiplyForever() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        var objects = [
            "<< /Type /Catalog /Pages 2 0 R /Outlines 3 0 R >>",
            "<< /Type /Pages /Kids [5 0 R] /Count 1 >>",
            "<< /Type /Outlines /First 6 0 R /Last 7 0 R /Count 2 >>",
            "<< /Title (Shared) >>",
            "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 600 800] >>",
        ]
        // Both bookmarks of each level share the same children, so 40 levels describe 2^40 entries.
        for level in 0..<40 {
            let first = 6 + level * 2
            let children = level < 39 ? "/First \(first + 2) 0 R /Last \(first + 3) 0 R /Count 2" : ""
            objects += [
                "<< /Title (A) /Parent 3 0 R \(children) /Next \(first + 1) 0 R /Dest [5 0 R /Fit] >>",
                "<< /Title (B) /Parent 3 0 R \(children) /Prev \(first) 0 R /Dest [5 0 R /Fit] >>",
            ]
        }
        let source = try write(objects)
        let output = folder.appendingPathComponent("merged.pdf")
        do {
            _ = try await PDFMergeTool().run(
                .init(inputPaths: [source.path, source.path], outputPath: output.path), context: ToolContext()
            )
            Issue.record("Expected the oversized outline to be rejected")
        } catch ToolError.invalidInput(let message) {
            #expect(message.contains("too many bookmarks"))
        }
        #expect(!FileManager.default.fileExists(atPath: output.path))
    }

    @Test func restrictedFilesOpenWithoutPassword() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let restricted = try pdf([[Label(text: "BANK STATEMENT", x: 60, y: 700, size: 30)]], restricted: true)
        let source = try #require(PDFDocument(url: restricted))
        try #require(source.isEncrypted && !source.isLocked)
        #expect(try await ocr(restricted) == ["BANK STATEMENT"])
        let output = folder.appendingPathComponent("merged.pdf")
        _ = try await PDFMergeTool().run(
            .init(inputPaths: [restricted.path, restricted.path], outputPath: output.path),
            context: ToolContext())
        let merged = try #require(PDFDocument(url: output))
        #expect(merged.pageCount == 2)
        #expect(merged.page(at: 1)?.string?.contains("BANK STATEMENT") == true)
    }

    private let table = [
        ["Product", "Units", "Price"], ["Office chair", "12", "89.90"], ["Desk lamp", "5", "45.00"],
        ["Large table", "3", "310.25"],
    ]

    private var invoice: [Label] {
        let sender = ["Green Garden Ltd", "14 Main Street", "London"]
        let client = ["Anna Brown", "3 Peace Avenue", "Madrid"]
        var labels: [Label] = []
        for index in 0..<3 {
            labels.append(Label(text: sender[index], x: 60, y: 720 - CGFloat(index) * 16))
            labels.append(Label(text: client[index], x: 330, y: 720 - CGFloat(index) * 16))
        }
        for (row, cells) in table.enumerated() {
            for (column, text) in cells.enumerated() {
                labels.append(Label(text: text, x: [60, 300, 420][column], y: 580 - CGFloat(row) * 22))
            }
        }
        return labels
    }

    @Test(arguments: [0, 90, 180, 270]) func ocrKeepsTableRowsAndSeparateBlocks(rotation: Int) async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = try pdf([invoice])
        let document = try #require(PDFDocument(url: url))
        document.page(at: 0)?.rotation = rotation
        #expect(document.write(to: url))
        let lines = try await ocr(url)
        #expect(
            lines == [
                "Green Garden Ltd", "14 Main Street", "London", "Anna Brown", "3 Peace Avenue", "Madrid",
            ] + table.map { $0.joined(separator: "\t") })
    }

    @Test func ocrReadsProseColumnsOneAfterTheOther() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let left = [
            "The owner signed the new contract", "after several weeks of slow talks",
            "with the tenant and both lawyers", "who met every Monday at the office",
        ]
        let right = [
            "Two people joined the sales team", "before the end of the long winter",
            "so the board moved the budget for", "training to the following spring",
        ]
        let labels = left.indices.flatMap { index -> [Label] in
            let y = 700 - CGFloat(index) * 18
            return [Label(text: left[index], x: 60, y: y), Label(text: right[index], x: 320, y: y)]
        }
        #expect(try await ocr(try pdf([labels])) == left + right)
    }
}
