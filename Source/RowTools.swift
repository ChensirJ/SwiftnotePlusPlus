import Cocoa

enum RowAction:String,CaseIterable {
    case asc = "按字典序升序", desc = "按字典序降序"
    case natural = "自然排序升序", naturalDesc = "自然排序降序"
    case folded = "忽略大小写升序", foldedDesc = "忽略大小写降序"
    case short = "短行在前", long = "长行在前"
    case reverse = "反转行序", shuffle = "随机打乱行序", unique = "删除重复行", adjacent = "删除相邻重复行"
    case empty = "移除空行", blank = "移除空行和纯空白行"
    case left = "清理行首空白", right = "清理行尾空白", both = "清理两端空白"
    case toSpaces = "行首缩进转为空格", toTabs = "行首缩进转为制表符"
    case integer = "整数升序", integerDesc = "整数降序"
    case decimal = "小数点升序", decimalDesc = "小数点降序"
    case comma = "小数逗号升序", commaDesc = "小数逗号降序"
    case expandAll = "制表符转空格（含行内）", compactAll = "空格转制表符（含行内）"
    var sortsByKey:Bool {
        switch self {
        case .asc,.desc,.natural,.naturalDesc,.folded,.foldedDesc,.short,.long: return true
        default: return numeric
        }
    }
    var convertsIndent:Bool { self == .toSpaces || self == .toTabs || self == .expandAll || self == .compactAll }
}

struct RowTools {
    // Keep positions of line terminators separate from the permutation of bodies.
    // No phantom record is added after a terminating newline.
    struct Record {
        let body:Range<Int>
        let end:Int
    }
    // Leading ASCII whitespace only. Scan contiguous UTF-8 without a per-row
    // index or per-line strings; copy all non-indent spans verbatim.
    static func convertTabStops(_ source:String,width:Int,compact:Bool) -> String? {
        guard [2,4,8].contains(width) else { return nil }
        let limit = 64 * 1024 * 1024
        var out = [UInt8]()
        out.reserveCapacity(min(limit,source.utf8.count))
        var column = 0, spaces = 0
        // Compress only runs of two or more spaces ending on a stop.
        // Existing tabs in compact mode are preserved, not reinterpreted.
        @inline(__always) func emit(_ byte:UInt8) {
            if byte == 9 {
                let advance = width - column % width
                if compact { out.append(9) }
                else { for _ in 0..<advance { out.append(32) } }
                column += advance
            } else {
                out.append(byte)
                if byte == 10 || byte == 13 { column = 0 }
                else { column += 1 }
            }
            spaces = compact && byte == 32 ? spaces + 1 : 0
            if spaces > 0 && column % width == 0 {
                if spaces > 1 { out.removeLast(spaces); out.append(9) }
                spaces = 0
            }
        }
        if source.utf8.allSatisfy({ $0 < 128 }) {
            for b in source.utf8 {
                emit(b)
                if out.count > limit { return nil }
            }
        } else {
            // One extended grapheme per logical column, not UTF-8 byte width.
            for c in source {
                if let b = c.asciiValue, c != "\r\n" { emit(b) }
                else {
                    let bytes = String(c).utf8
                    guard bytes.count <= limit - out.count else { return nil }
                    out.append(contentsOf:bytes)
                    spaces = 0
                    column = (c == "\r\n" || c == "\u{85}" || c == "\u{2028}" || c == "\u{2029}") ? 0 : column + 1
                }
                if out.count > limit { return nil }
            }
        }
        return String(decoding:out,as:UTF8.self)
    }

    static func convertIndent(_ source:String,width:Int,tabs:Bool) -> String? {
        guard [2,4,8].contains(width) else { return nil }
        var input = source
        return input.withUTF8 { bytes -> String? in
            let limit = 64 * 1024 * 1024
            var out = [UInt8]()
            out.reserveCapacity(min(bytes.count,limit))
            var i = 0
            while i < bytes.count {
                var column = 0
                while i < bytes.count && (bytes[i] == 9 || bytes[i] == 32) {
                    column += bytes[i] == 9 ? width - column % width : 1
                    i += 1
                }
                let stops = tabs ? column / width : 0
                let spaces = column - stops * width
                guard out.count + stops + spaces <= limit else { return nil }
                if stops > 0 { out.append(contentsOf:repeatElement(9,count:stops)) }
                if spaces > 0 { out.append(contentsOf:repeatElement(32,count:spaces)) }
                let start = i
                while i < bytes.count {
                    let c = bytes[i]
                    i += 1
                    if c == 10 || c == 13 { break }
                    if c == 194 && i < bytes.count && bytes[i] == 133 { i += 1; break }
                    if c == 226 && i+1 < bytes.count && bytes[i] == 128 &&
                       (bytes[i+1] == 168 || bytes[i+1] == 169) { i += 2; break }
                }
                guard out.count + i-start <= limit else { return nil }
                out.append(contentsOf:bytes[start..<i])
            }
            return String(decoding:out,as:UTF8.self)
        }
    }

    static func apply(_ action:RowAction,to source:String,comment:String? = nil,width:Int = 4,columns:[String]? = nil,unique:Bool = false) -> String? {
        if action.convertsIndent && comment == nil {
            if action == .expandAll || action == .compactAll {
                return convertTabStops(source,width:width,compact:action == .compactAll)
            }
            return convertIndent(source,width:width,tabs:action == .toTabs)
        }
        let bytes = Array(source.utf8)
        var rows:[Record] = []
        var start = 0,i = 0
        while i < bytes.count {
            let n:Int
            switch bytes[i] {
            case 10: n = 1
            case 13: n = i+1 < bytes.count && bytes[i+1] == 10 ? 2:1
            case 194 where i+1 < bytes.count && bytes[i+1] == 133: n = 2
            case 226 where i+2 < bytes.count && bytes[i+1] == 128 && (bytes[i+2] == 168 || bytes[i+2] == 169): n = 3
            default: i += 1; continue
            }
            rows.append(Record(body:start..<i,end:i+n))
            if rows.count > 1_000_000 { return nil }
            i += n; start = i
        }
        if start < bytes.count { rows.append(Record(body:start..<bytes.count,end:bytes.count)) }
        guard !rows.isEmpty else { return source }
        func spaces(_ j:Int) -> Bool { bytes[j] == 32 || bytes[j] == 9 }
        func left(_ r:Range<Int>) -> Int {
            var a = r.lowerBound
            while a < r.upperBound && spaces(a) { a += 1 }
            return a
        }
        // The permutation changes row bodies only. Keep key bytes separate
        // from the output so clipped cells cannot truncate the original row.
        let keyBytes:[UInt8], keyRows:[Record]
        if let columns {
            guard action.sortsByKey, columns.count == rows.count, comment == nil else { return nil }
            var buffer:[UInt8] = [], fields:[Record] = []
            fields.reserveCapacity(columns.count)
            for column in columns {
                let start = buffer.count
                buffer.append(contentsOf:column.utf8)
                fields.append(Record(body:start..<buffer.count,end:buffer.count))
            }
            keyBytes = buffer
            keyRows = fields
        } else {
            keyBytes = bytes
            keyRows = rows
        }
        func part(_ j:Int) -> ArraySlice<UInt8> { keyBytes[keyRows[j].body] }
        var order = Array(rows.indices)
        let prefix = Array((comment ?? "").utf8)
        var remove = true
        if comment != nil {
            for row in rows {
                let a = left(row.body)
                if a < row.body.upperBound && !bytes[a..<row.body.upperBound].starts(with:prefix) { remove = false; break }
            }
        } else {
            switch action {
            case .asc,.desc:
                keyBytes.withUnsafeBufferPointer { buf in
                    guard let base = buf.baseAddress else { return }
                    order.sort { a,b in
                        let x = keyRows[a].body, y = keyRows[b].body
                        let n = min(x.count,y.count)
                        let cmp = n == 0 ? 0 : Int(memcmp(base+x.lowerBound,base+y.lowerBound,n))
                        let delta = cmp == 0 ? x.count-y.count : cmp
                        return action == .asc ? delta < 0 : delta > 0
                    }
                }
            case .integer,.integerDesc,.decimal,.decimalDesc,.comma,.commaDesc:
                let separator:UInt8? = action == .integer || action == .integerDesc ? nil :
                    (action == .comma || action == .commaDesc ? 44 : 46)
                let descending = action == .integerDesc || action == .decimalDesc || action == .commaDesc
                let keys = keyRows.map { NumericKey(keyBytes,$0.body,separator:separator) }
                keyBytes.withUnsafeBufferPointer { buffer in
                    guard let base = buffer.baseAddress else { return }
                    order.sort { a,b in
                        let diff = keys[a].compare(keys[b],base)
                        return descending ? diff > 0 : diff < 0
                    }
                }
            case .natural,.naturalDesc,.folded,.foldedDesc:
                let values = order.map { String(decoding:part($0),as:UTF8.self) }
                let flags:String.CompareOptions = action == .natural || action == .naturalDesc ? [.numeric] : [.caseInsensitive]
                let desired:ComparisonResult = action == .natural || action == .folded ? .orderedAscending : .orderedDescending
                order.sort { values[$0].compare(values[$1],options:flags) == desired }
            case .short,.long:
                let lengths = order.map { String(decoding:part($0),as:UTF8.self).count }
                order.sort { action == .short ? lengths[$0] < lengths[$1] : lengths[$0] > lengths[$1] }
            case .reverse: order.reverse()
            case .shuffle: order.shuffle()
            case .unique:
                var seen = Set<ArraySlice<UInt8>>()
                order.removeAll { !seen.insert(part($0)).inserted }
            case .adjacent: order.removeAll { $0 > 0 && part($0).elementsEqual(part($0-1)) }
            case .empty: order.removeAll { rows[$0].body.isEmpty }
            case .blank: order.removeAll { left(rows[$0].body) == rows[$0].body.upperBound }
            case .left,.right,.both,.toSpaces,.toTabs,.expandAll,.compactAll: break
            }
        }
        if unique {
            let folded = action == .folded || action == .foldedDesc
            var previous:Int?
            order.removeAll { index in
                defer { previous = index }
                guard let last = previous else { return false }
                if folded {
                    return String(decoding:part(last),as:UTF8.self).compare(String(decoding:part(index),as:UTF8.self),options:.caseInsensitive) == .orderedSame
                }
                return part(last).elementsEqual(part(index))
            }
        }
        var out:[UInt8] = []
        out.reserveCapacity(bytes.count)
        for (slot,j) in order.enumerated() {
            let r = rows[j].body
            var a = r.lowerBound, b = r.upperBound
            if comment != nil {
                let content = left(r)
                if content < b {
                    out.append(contentsOf:bytes[a..<content])
                    a = content
                    if remove {
                        a += prefix.count
                        if a < b && bytes[a] == 32 { a += 1 }
                    } else { out.append(contentsOf:prefix); out.append(32) }
                }
            } else {
                if action == .left || action == .both { a = left(r) }
                if action == .right || action == .both { while b > a && spaces(b-1) { b -= 1 } }
            }
            out.append(contentsOf:bytes[a..<b])
            let sep = rows[slot == order.count-1 ? rows.count-1 : (unique || order.count == rows.count) ? slot:j]
            out.append(contentsOf:bytes[sep.body.upperBound..<sep.end])
        }
        return String(decoding:out,as:UTF8.self)
    }
}

extension Editor {
    @objc func processRows(_ item:NSMenuItem) {
        guard RowAction.allCases.indices.contains(item.tag) else { return }
        runRows(RowAction.allCases[item.tag])
    }
    @objc func toggleLineComment(_ sender:Any?) {
        guard let note = delegate as? Note else { return }
        let marker:String
        switch note.active {
        case .lisp: marker = ";;"
        case .vim: marker = backing.hasPrefix("vim9script") ? "#" : "\""
        case .sql,.lua: marker = "--"
        case .python,.shell,.ruby: marker = "#"
        case .html,.xml,.markdown: markupComment(); return
        case .json: NSSound.beep(); return
        default: marker = "//"
        }
        runRows(.both,comment:marker)
    }
    func runRows(_ action:RowAction,comment:String? = nil,explicitArea:NSRange? = nil,unique:Bool = false) {
        if tape.playing { tape.error = true; return }
        let points = multi
        let byColumn = columnMode && !points.isEmpty && action.sortsByKey && comment == nil
        guard let doc = delegate as? Note, isEditable, !hasMarkedText(), points.isEmpty || byColumn, !transforming else { NSSound.beep(); return }
        let selection = selectedRange()
        let whole = !byColumn && selection.length == 0 && comment == nil
        if whole && doc.pages != nil {
            doc.statusMessage(ui("请先选择当前区块中要处理的行","Select lines in this page first."))
            return
        }
        let area:NSRange, columns:[String]?
        if let explicitArea {
            area = explicitArea
            columns = nil
        } else if byColumn {
            let sorted = points.sorted { $0.location < $1.location }
            let start = row(at:sorted[0].location).start
            var next = start
            var keys:[String] = []
            for point in sorted {
                let line = row(at:point.location)
                // A trailing newline can produce an empty phantom last row.
                if line.start == backing.length { break }
                guard line.start == next, NSMaxRange(point) <= line.content else { NSSound.beep(); return }
                keys.append(backing.substring(with:point))
                next = line.end
            }
            guard keys.count > 1, keys.contains(where:{ !$0.isEmpty }) else {
                doc.statusMessage(ui("请框选至少两行中的排序列","Select a column across at least two rows.")); return
            }
            area = span(start,next)
            columns = keys
        } else {
            area = whole ? NSRange(location:0,length:backing.length) : selectedRows(selection)
            columns = nil
        }
        guard area.length > 0 else { return }
        let width = indentation.width
        let revision = doc.revision
        let source = backing.substring(with:area)
        let label = comment == nil ? localizedTitle(action.rawValue) : ui("切换行注释","Toggle Line Comment")
        let finish:(String?) -> Void = { [weak self,weak doc] value in
            guard let self,let doc else { return }
            self.transforming = false
            guard doc.revision == revision, !action.convertsIndent || self.indentation.width == width, self.selectedRange() == selection, self.isEditable,
                  self.multi == points, (!byColumn || self.columnMode), !self.hasMarkedText(), self.window != nil else {
                doc.statusMessage(ui("正文或选区已更改，未应用","Text or selection changed. Nothing applied.")+label)
                return
            }
            guard let value else {
                if action.convertsIndent {
                    doc.statusMessage(ui("转换结果超过 64 MiB，请分段选择","Converted text exceeds 64 MiB. Select a smaller range."))
                    return
                }
                doc.statusMessage(ui("超过 100 万行，请分段选择处理","Over a million lines. Select smaller ranges.")); return }
            guard !value.utf8.elementsEqual(source.utf8) else { doc.update(); return }
            self.vim.reset(); self.emacs.cancel()
            let preserve = action.convertsIndent && !doc.bookmarks.isEmpty
            let lines = preserve ? doc.bookmarks.map { doc.position($0).0 } : []
            if preserve {
                self.breakUndoCoalescing()
                self.undoManager?.beginUndoGrouping()
                doc.bookmarkCheckpoint(doc.bookmarks,restore:true)
            }
            self.replace(area,with:value,caret:area.location)
            if preserve {
                doc.bookmarks = Set(lines.compactMap { doc.offset(line:$0) })
                doc.gutter.needsDisplay = true
                doc.bookmarkCheckpoint(doc.bookmarks,restore:false)
                self.undoManager?.endUndoGrouping()
            }
            self.undoManager?.setActionName(label)
            if explicitArea == nil && (byColumn || selection.length > 0) {
                self.setSelectedRange(NSRange(location:area.location,length:value.utf16.count))
            } else if comment != nil {
                let delta = value.utf16.count-area.length
                let leading = source.utf8.prefix { $0 == 32 || $0 == 9 }.count
                let relative = selection.location-area.location
                let mapped = relative < leading ? relative : max(leading,relative+delta)
                let at = area.location+min(value.utf16.count,mapped)
                self.cursor(at)
            }
            doc.update()
        }
        if area.length < 32768 { finish(RowTools.apply(action,to:source,comment:comment,width:width,columns:columns,unique:unique)); return }
        transforming = true
        doc.statusMessage(ui("正在处理 · ","Processing · ")+label)
        DispatchQueue.global(qos:.userInitiated).async {
            let value = RowTools.apply(action,to:source,comment:comment,width:width,columns:columns,unique:unique)
            DispatchQueue.main.async { finish(value) }
        }
    }
}
