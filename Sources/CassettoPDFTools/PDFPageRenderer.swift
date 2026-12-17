import CassettoCore
import CoreGraphics
import Foundation
import PDFKit

enum PDFPageRenderer {
    /// Renders what a reader shows: visible crop, page rotation, annotations, and form values.
    static func render(_ page: PDFPage, dpi: Int, maximumPixels: CGFloat) throws -> CGImage {
        let box = page.bounds(for: .cropBox)
        let sideways = page.rotation % 180 != 0
        let scale = CGFloat(dpi) / 72
        let width = ceil((sideways ? box.height : box.width) * scale)
        let height = ceil((sideways ? box.width : box.height) * scale)
        // Bound bitmap allocation before converting untrusted page dimensions to integers.
        guard width > 0, height > 0, width * height <= maximumPixels,
            let bitmap = CGContext(
                data: nil, width: Int(width), height: Int(height), bitsPerComponent: 8,
                bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { throw ToolError.invalidInput("Invalid or oversized PDF page. Try a lower DPI.") }
        bitmap.setFillColor(gray: 1, alpha: 1)
        bitmap.fill(CGRect(x: 0, y: 0, width: width, height: height))
        // PDFKit draws in points and never enlarges the page, so the context carries the DPI.
        bitmap.scaleBy(x: scale, y: scale)
        page.draw(with: .cropBox, to: bitmap)
        guard let image = bitmap.makeImage() else {
            throw ToolError.executionFailed("Cannot render PDF page.")
        }
        return image
    }
}
