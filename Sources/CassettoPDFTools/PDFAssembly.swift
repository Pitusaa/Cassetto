import CassettoCore
import Foundation
import PDFKit

/// Copies pages together with the document features that `PDFPage.copy()` leaves behind.
enum PDFAssembly {
    struct Part {
        let document: PDFDocument
        /// Zero-based pages, in output order.
        let pages: [Int]
    }

    struct Result {
        let document: PDFDocument
        /// Forms whose values stay visible but whose fields cannot be filled in anymore.
        let inactiveFormCount: Int
    }

    static func assembled(_ parts: [Part], didAddPage: (Int) throws -> Void) throws -> Result {
        let hasForm = parts.map { part in
            part.pages.contains { index in
                part.document.page(at: index)?.annotations.contains { $0.type == "Widget" } ?? false
            }
        }
        var bookmarkBudget = 50_000
        let bookmarks = try parts.map {
            try Bookmark.children(of: $0.document.outlineRoot, in: $0.document, budget: &bookmarkBudget)
        }
        let links = parts.map { InternalLink.all(in: $0) }
        let attributes = parts.first?.document.documentAttributes

        // PDFKit only writes a working form for pages that never leave their document,
        // so the first form is edited in place and everything else is inserted around it.
        let base = parts.indices.first { hasForm[$0] && parts[$0].document.allowsDocumentAssembly }
        let output = base.map { parts[$0].document } ?? PDFDocument()
        if let base { keepOnly(parts[base].pages, in: output) }

        var starts: [Int] = []
        var position = 0
        for (partIndex, part) in parts.enumerated() {
            starts.append(position)
            for index in part.pages {
                if partIndex != base {
                    guard let page = part.document.page(at: index)?.copy() as? PDFPage else {
                        throw ToolError.executionFailed("Cannot copy page \(index + 1).")
                    }
                    output.insert(page, at: position)
                }
                position += 1
                try didAddPage(position)
            }
        }
        guard output.pageCount == position else { throw ToolError.executionFailed("Cannot copy every page.") }

        let root = PDFOutline()
        for (partIndex, part) in parts.enumerated() {
            let place: (Int) -> PDFPage? = { source in
                part.pages.firstIndex(of: source).flatMap { output.page(at: starts[partIndex] + $0) }
            }
            for bookmark in bookmarks[partIndex] {
                if let child = bookmark.outline(place: place) {
                    root.insertChild(child, at: root.numberOfChildren)
                }
            }
            for link in links[partIndex] { link.restore(in: output, start: starts[partIndex], place: place) }
        }
        output.outlineRoot = root.numberOfChildren > 0 ? root : nil
        output.documentAttributes = attributes
        return Result(
            document: output,
            inactiveFormCount: hasForm.indices.filter { hasForm[$0] && $0 != base }.count)
    }

    private static func keepOnly(_ pages: [Int], in document: PDFDocument) {
        let kept = Set(pages)
        for index in stride(from: document.pageCount - 1, through: 0, by: -1) where !kept.contains(index) {
            // Remove the fields first; otherwise values from dropped pages stay in the saved file.
            if let page = document.page(at: index) {
                for annotation in page.annotations { page.removeAnnotation(annotation) }
            }
            document.removePage(at: index)
        }
    }

    private struct Target {
        let page: Int
        let point: CGPoint
        let zoom: CGFloat

        init?(_ destination: PDFDestination?, in document: PDFDocument) {
            guard let destination, let page = destination.page else { return nil }
            let index = document.index(for: page)
            guard index >= 0, index < document.pageCount else { return nil }
            self.page = index
            point = destination.point
            zoom = destination.zoom
        }

        func destination(place: (Int) -> PDFPage?) -> PDFDestination? {
            guard let page = place(page) else { return nil }
            let destination = PDFDestination(page: page, at: point)
            destination.zoom = zoom
            return destination
        }
    }

    private struct Bookmark {
        let label: String?
        let isOpen: Bool
        let target: Target?
        let url: URL?
        let children: [Bookmark]

        /// Untrusted files can nest or loop without limit, so both depth and total count are bounded.
        static func children(
            of outline: PDFOutline?, in document: PDFDocument, depth: Int = 0, budget: inout Int
        ) throws -> [Bookmark] {
            guard let outline, depth < 64 else { return [] }
            var bookmarks: [Bookmark] = []
            for index in 0..<outline.numberOfChildren {
                budget -= 1
                guard budget >= 0 else { throw ToolError.invalidInput("The PDF has too many bookmarks.") }
                if budget.isMultiple(of: 256), Task.isCancelled { throw ToolError.cancelled }
                guard let child = outline.child(at: index) else { continue }
                let goTo = (child.action as? PDFActionGoTo)?.destination
                bookmarks.append(
                    Bookmark(
                        label: child.label, isOpen: child.isOpen,
                        target: Target(child.destination ?? goTo, in: document),
                        url: (child.action as? PDFActionURL)?.url,
                        children: try children(of: child, in: document, depth: depth + 1, budget: &budget)))
            }
            return bookmarks
        }

        /// Returns nil when neither the bookmark nor its children point to a kept page.
        func outline(place: (Int) -> PDFPage?) -> PDFOutline? {
            let kept = children.compactMap { $0.outline(place: place) }
            let destination = target?.destination(place: place) ?? kept.first?.destination
            guard destination != nil || url != nil || !kept.isEmpty else { return nil }
            let outline = PDFOutline()
            outline.label = label
            if let url {
                outline.action = PDFActionURL(url: url)
            } else {
                outline.destination = destination
            }
            for child in kept { outline.insertChild(child, at: outline.numberOfChildren) }
            outline.isOpen = isOpen
            return outline
        }
    }

    /// A link to another page, located by its page and annotation position.
    private struct InternalLink {
        let pageOffset: Int
        let annotation: Int
        let target: Target

        static func all(in part: Part) -> [InternalLink] {
            part.pages.enumerated().flatMap { offset, index in
                (part.document.page(at: index)?.annotations ?? []).enumerated().compactMap { position, link in
                    let goTo = (link.action as? PDFActionGoTo)?.destination
                    guard link.type == "Link",
                        let target = Target(link.destination ?? goTo, in: part.document)
                    else { return nil }
                    return InternalLink(pageOffset: offset, annotation: position, target: target)
                }
            }
        }

        func restore(in output: PDFDocument, start: Int, place: (Int) -> PDFPage?) {
            guard let annotations = output.page(at: start + pageOffset)?.annotations,
                annotations.indices.contains(annotation), annotations[annotation].type == "Link"
            else { return }
            let link = annotations[annotation]
            link.action = nil
            link.destination = target.destination(place: place)
        }
    }
}
