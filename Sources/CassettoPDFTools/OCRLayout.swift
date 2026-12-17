import CoreGraphics
import Foundation

/// A recognized line. Coordinates are page pixels with the origin at the bottom left.
struct OCRLine {
    let text: String
    let start: CGPoint
    let end: CGPoint
    let box: CGRect

    func turned(by angle: CGFloat) -> OCRLine {
        let turn = CGAffineTransform(rotationAngle: angle)
        let middle = CGPoint(x: box.midX, y: box.midY).applying(turn)
        let width = hypot(end.x - start.x, end.y - start.y)
        return OCRLine(
            text: text, start: start.applying(turn), end: end.applying(turn),
            box: CGRect(
                x: middle.x - width / 2, y: middle.y - height / 2, width: width, height: height))
    }

    /// Text height, excluding the extra box height caused by a skewed baseline.
    private var height: CGFloat {
        let slope = abs(atan2(end.y - start.y, end.x - start.x))
        let width = hypot(end.x - start.x, end.y - start.y)
        return max(1, (box.height - width * sin(slope)) / max(0.1, abs(cos(slope))))
    }
}

/// Turns unordered geometry into text that keeps reading order and table rows.
enum OCRLayout {
    /// Adds lines missed or cut off by the first pass without disturbing the order of those already found.
    static func merge(_ extra: [OCRLine], into found: [OCRLine]) -> [OCRLine] {
        var lines = found
        for line in extra.sorted(by: { $0.box.maxY > $1.box.maxY }) {
            let known = lines.indices.filter { index in
                let box = lines[index].box
                let shared = box.intersection(line.box)
                let smaller = min(box.width * box.height, line.box.width * line.box.height)
                return !shared.isNull && shared.width * shared.height > smaller * 0.3
            }
            if let index = known.first {
                // On a whole page Vision can cut off part of a line and misread it ("510" for "310").
                // The strip sees more detail, so trust it when its box is clearly taller.
                let box = lines[index].box
                if known.count == 1, box.height < line.box.height * 0.75,
                    box.intersection(line.box).width > box.width * 0.8
                {
                    lines[index] = line
                }
                continue
            }
            // Follow the last line above in the same column, then skip columns further left.
            var position =
                lines.lastIndex {
                    $0.box.midY > line.box.midY && $0.box.minX < line.box.maxX && $0.box.maxX > line.box.minX
                }.map { $0 + 1 } ?? lines.firstIndex {
                    $0.box.midY < line.box.minY && $0.box.minX >= line.box.minX
                }
                ?? lines.count
            while position < lines.count, lines[position].box.maxX <= line.box.minX { position += 1 }
            lines.insert(line, at: position)
        }
        return lines
    }

    static func text(_ lines: [OCRLine]) -> [String] {
        let straight = straightened(lines)
        var order = Array(straight.indices)
        var tableRows: [Int: [String]] = [:]
        for table in tables(in: straight) {
            let members = Set(table.joined())
            guard let start = order.firstIndex(where: members.contains) else { continue }
            let area = members.reduce(CGRect.null) { $0.union(straight[$1].box) }
            var before: [Int] = []
            var after: [Int] = []
            // A wide table ends the columns above it, so everything above it must be read first.
            for (position, index) in order.enumerated() where !members.contains(index) {
                let box = straight[index].box
                let sharesColumn = box.minX < area.maxX && box.maxX > area.minX
                if sharesColumn ? box.midY > area.midY : position < start {
                    before.append(index)
                } else {
                    after.append(index)
                }
            }
            let first = table[0][0]
            tableRows[first] = rows(table, lines: straight)
            order = before + [first] + after
        }
        return order.flatMap { tableRows[$0] ?? [straight[$0].text] }
    }

    /// Reading direction of the page in radians: 0 for upright text.
    static func angle(_ lines: [OCRLine]) -> CGFloat {
        // Long lines give the most reliable page angle.
        let longest = lines.sorted { $0.box.width + $0.box.height > $1.box.width + $1.box.height }
            .prefix(max(1, lines.count / 3))
        let angles = longest.map { atan2($0.end.y - $0.start.y, $0.end.x - $0.start.x) }.sorted()
        return angles.isEmpty ? 0 : angles[angles.count / 2]
    }

    private static func straightened(_ lines: [OCRLine]) -> [OCRLine] {
        let angle = angle(lines)
        return lines.map { $0.turned(by: -angle) }
    }

    /// Each table is a list of rows, and each row lists line indices from left to right.
    private static func tables(in lines: [OCRLine]) -> [[[Int]]] {
        var rows: [[Int]] = []
        for index in lines.indices.sorted(by: { lines[$0].box.midY > lines[$1].box.midY }) {
            let box = lines[index].box
            if let last = rows.last, let anchor = last.last.map({ lines[$0].box }),
                abs(anchor.midY - box.midY) < min(anchor.height, box.height) * 0.5
            {
                rows[rows.count - 1].append(index)
            } else {
                rows.append([index])
            }
        }
        rows = rows.map { $0.sorted { lines[$0].box.minX < lines[$1].box.minX } }

        var blocks: [[[Int]]] = []
        var block: [[Int]] = []
        var pace: CGFloat = 0
        for row in rows {
            if let above = block.last.map({ lines[$0[0]].box }) {
                let box = lines[row[0]].box
                let gap = above.midY - box.midY
                // Table rows keep a steady pace; a sudden jump separates neighboring blocks.
                let isJump = block.count > 1 && gap > pace * 2.2
                if isJump || gap > max(above.height, box.height) * 5 {
                    blocks.append(block)
                    block = []
                } else {
                    pace = block.count > 1 ? max(pace, gap) : gap
                }
            }
            // Single lines can be wrapped cells, but cannot start a table.
            if row.count > 1 || !block.isEmpty { block.append(row) }
        }
        blocks.append(block)
        return blocks.compactMap { candidate in
            var table = candidate
            while table.last?.count == 1 { table.removeLast() }
            return isTable(table, lines: lines) ? table : nil
        }
    }

    private static func isTable(_ rows: [[Int]], lines: [OCRLine]) -> Bool {
        let full = rows.filter { $0.count > 1 }
        guard full.count >= 3, full.count * 2 >= rows.count else { return false }
        // Side-by-side prose also lines up, but its lines hold many more words than cells do.
        let cells = full.joined().map { lines[$0].text }
        let words = cells.reduce(0) { $0 + $1.split(separator: " ").count }
        guard Double(words) / Double(cells.count) <= 3.5 else { return false }
        if full.contains(where: { $0.count > 2 }) { return true }
        // Two short columns may be unrelated blocks, such as addresses, unless one holds values.
        let values = full.filter { isValue(lines[$0[1]].text) }
        return values.count * 2 >= full.count
    }

    private static func isValue(_ text: String) -> Bool {
        let characters = text.filter { $0.isLetter || $0.isNumber }
        return !characters.isEmpty && characters.filter(\.isNumber).count * 2 >= characters.count
    }

    private static func rows(_ table: [[Int]], lines: [OCRLine]) -> [String] {
        var columns: [ClosedRange<CGFloat>] = []
        for index in table.filter({ $0.count > 1 }).joined() {
            var range = lines[index].box.minX...lines[index].box.maxX
            columns.removeAll { column in
                guard column.overlaps(range) else { return false }
                range = min(column.lowerBound, range.lowerBound)...max(column.upperBound, range.upperBound)
                return true
            }
            columns.append(range)
        }
        columns.sort { $0.lowerBound < $1.lowerBound }
        return table.map { row in
            guard row.count > 1 else { return lines[row[0]].text }
            var cells = [String](repeating: "", count: columns.count)
            for index in row {
                let column = columns.firstIndex { $0.contains(lines[index].box.midX) } ?? 0
                cells[column] += (cells[column].isEmpty ? "" : " ") + lines[index].text
            }
            return cells.joined(separator: "\t")
        }
    }
}
