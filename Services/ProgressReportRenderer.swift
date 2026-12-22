import UIKit

/// Рисует `ProgressReportContent` в PDF формата A4. Чёрный текст на белом — удобно печатать.
enum ProgressReportRenderer {
    static let pageSize = CGSize(width: 595.2, height: 841.8)
    private static let margin: CGFloat = 40

    static func pdf(_ content: ProgressReportContent) -> Data {
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(origin: .zero, size: pageSize))
        return renderer.pdfData { context in
            var writer = PageWriter(context: context)
            writer.newPage()
            writer.text(content.title, font: .boldSystemFont(ofSize: 22))
            writer.text(content.subtitle, font: .systemFont(ofSize: 10), color: .darkGray)
            writer.space(10)
            for section in content.sections {
                writer.section(section)
            }
            writer.space(8)
            writer.text(content.footer, font: .italicSystemFont(ofSize: 9), color: .darkGray)
        }
    }

    /// Курсор по странице: переносит на новую страницу, когда место кончается.
    private struct PageWriter {
        let context: UIGraphicsPDFRendererContext
        var y: CGFloat = 0
        var width: CGFloat { pageSize.width - margin * 2 }

        mutating func newPage() {
            context.beginPage()
            y = margin
        }

        mutating func ensure(_ height: CGFloat) {
            if y + height > pageSize.height - margin { newPage() }
        }

        mutating func space(_ value: CGFloat) { y += value }

        mutating func text(_ string: String, font: UIFont, color: UIColor = .black, indent: CGFloat = 0) {
            let attributes = Self.attributes(font: font, color: color)
            let box = CGSize(width: width - indent, height: .greatestFiniteMagnitude)
            let height = ceil((string as NSString).boundingRect(with: box, options: [.usesLineFragmentOrigin], attributes: attributes, context: nil).height)
            ensure(height)
            (string as NSString).draw(in: CGRect(x: margin + indent, y: y, width: box.width, height: height), withAttributes: attributes)
            y += height + 3
        }

        mutating func section(_ section: ProgressReportContent.Section) {
            ensure(60)
            space(6)
            text(section.title, font: .boldSystemFont(ofSize: 15))
            line()
            for fact in section.facts {
                row([fact.label, fact.value], widths: [0.6, 0.4], font: .systemFont(ofSize: 11), alignments: [.left, .right])
            }
            for bullet in section.bullets {
                text(bullet, font: .systemFont(ofSize: 11), indent: 4)
            }
            if let table = section.table {
                space(6)
                self.table(table)
            }
            if let note = section.note {
                text(note, font: .systemFont(ofSize: 9), color: .darkGray)
            }
            space(6)
        }

        mutating func line() {
            let path = UIBezierPath()
            path.move(to: CGPoint(x: margin, y: y))
            path.addLine(to: CGPoint(x: margin + width, y: y))
            UIColor.lightGray.setStroke()
            path.lineWidth = 0.5
            path.stroke()
            y += 4
        }

        mutating func row(_ cells: [String], widths: [CGFloat], font: UIFont, alignments: [NSTextAlignment], shaded: Bool = false) {
            let height = font.lineHeight + 4
            ensure(height)
            if shaded {
                UIColor(white: 0.94, alpha: 1).setFill()
                UIRectFill(CGRect(x: margin, y: y, width: width, height: height))
            }
            var x = margin
            for (index, cell) in cells.enumerated() {
                let cellWidth = width * widths[index]
                let style = NSMutableParagraphStyle()
                style.alignment = alignments[index]
                style.lineBreakMode = .byTruncatingTail
                var attributes = Self.attributes(font: font, color: .black)
                attributes[.paragraphStyle] = style
                (cell as NSString).draw(in: CGRect(x: x + 3, y: y + 2, width: cellWidth - 6, height: font.lineHeight), withAttributes: attributes)
                x += cellWidth
            }
            y += height
        }

        /// Таблица: шапка повторяется на каждой новой странице.
        mutating func table(_ table: ProgressReportContent.Table) {
            let widths = Self.widths(columns: table.columns.count)
            let alignments: [NSTextAlignment] = table.columns.indices.map { $0 == 0 || ($0 == 1 && table.columns.count == 4) ? .left : .right }
            let header = UIFont.boldSystemFont(ofSize: 9.5)
            let body = UIFont.monospacedDigitSystemFont(ofSize: 9.5, weight: .regular)
            ensure((header.lineHeight + 4) * 2)
            row(table.columns, widths: widths, font: header, alignments: alignments, shaded: true)
            for (index, cells) in table.rows.enumerated() {
                if y + body.lineHeight + 4 > pageSize.height - margin {
                    newPage()
                    row(table.columns, widths: widths, font: header, alignments: alignments, shaded: true)
                }
                row(cells, widths: widths, font: body, alignments: alignments, shaded: index % 2 == 1)
            }
            space(4)
        }

        /// Ширины колонок: у таблицы тренировок широкое название, у питания — дата и четыре числа.
        static func widths(columns: Int) -> [CGFloat] {
            if columns == 4 { return [0.2, 0.46, 0.16, 0.18] }
            let rest = (1 - 0.24) / CGFloat(max(columns - 1, 1))
            return [0.24] + Array(repeating: rest, count: max(columns - 1, 0))
        }

        static func attributes(font: UIFont, color: UIColor) -> [NSAttributedString.Key: Any] {
            [.font: font, .foregroundColor: color]
        }
    }
}
