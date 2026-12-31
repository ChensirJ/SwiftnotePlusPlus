import Cocoa

struct MarkdownTable {
    static func fields(_ line:String) -> [String]? {
        guard line.contains("|"), line.utf8.count <= 8192 else { return nil }
        let trimmed = line.trimmingCharacters(in:.whitespaces)
        var fields:[String] = [], cell = "", escape = false, ended = false
        for c in trimmed.dropFirst(trimmed.hasPrefix("|") ? 1 : 0) {
            ended = false
            if escape {
                if c != "|" { cell.append("\\") }
                cell.append(c)
                escape = false
            } else if c == "\\" { escape = true }
            else if c == "|" {
                fields.append(cell.trimmingCharacters(in:.whitespaces))
                guard fields.count <= 16 else { return nil }
                cell = ""
                ended = true
            } else { cell.append(c) }
        }
        if escape { cell.append("\\") }
        if !ended { fields.append(cell.trimmingCharacters(in:.whitespaces)) }
        return (2...16).contains(fields.count) ? fields : nil
    }

    static func alignment(_ row:[String]) -> [NSTextAlignment]? {
        var result:[NSTextAlignment] = []
        for field in row {
            let left = field.hasPrefix(":"), right = field.hasSuffix(":")
            let core = field.dropFirst(left ? 1 : 0).dropLast(right ? 1 : 0)
            guard !core.isEmpty && core.allSatisfy({ $0 == "-" }) else { return nil }
            result.append(right ? (left ? .center : .right) : .left)
        }
        return result
    }

    let table = NSTextTable()
    let align:[NSTextAlignment]
    var row = 0
    init(_ align:[NSTextAlignment]) {
        self.align = align
        table.numberOfColumns = align.count
        table.collapsesBorders = true
        table.setContentWidth(100,type:.percentageValueType)
    }

    func style(_ column:Int) -> NSParagraphStyle {
        let cell = NSTextTableBlock(table:table,startingRow:row,rowSpan:1,startingColumn:column,columnSpan:1)
        cell.verticalAlignment = .middleAlignment
        cell.setWidth(8,type:.absoluteValueType,for:.padding)
        cell.setWidth(1,type:.absoluteValueType,for:.border)
        cell.setBorderColor(NSColor.labelColor.withAlphaComponent(0.10))
        if row == 0 { cell.backgroundColor = NSColor.systemTeal.withAlphaComponent(0.105) }
        else if row.isMultiple(of:2) { cell.backgroundColor = NSColor.labelColor.withAlphaComponent(0.022) }
        let style = NSMutableParagraphStyle()
        style.textBlocks = [cell]
        style.alignment = align[column]
        return style
    }
}
