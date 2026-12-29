import Cocoa

enum RowAction:String,CaseIterable {
    case asc = "按字典序升序", desc = "按字典序降序"
    case natural = "自然排序升序", naturalDesc = "自然排序降序"
    case folded = "忽略大小写升序", foldedDesc = "忽略大小写降序"
    case short = "短行在前", long = "长行在前"
    case reverse = "反转行序", unique = "删除重复行", adjacent = "删除相邻重复行"
    case empty = "移除空行", blank = "移除空行和纯空白行"
    case left = "清理行首空白", right = "清理行尾空白", both = "清理两端空白"
}

struct RowTools {
    // Keep positions of line terminators separate from the permutation of bodies.
    // No phantom record is added after a terminating newline.
    struct Record {
        let body:Range<Int>
        let end:Int
    }
    static func apply(_ action:RowAction,to source:String,comment:String? = nil) -> String? {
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
        func part(_ j:Int) -> ArraySlice<UInt8> { bytes[rows[j].body] }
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
                bytes.withUnsafeBufferPointer { buf in
                    guard let base = buf.baseAddress else { return }
                    order.sort { a,b in
                        let x = rows[a].body, y = rows[b].body
                        let n = min(x.count,y.count)
                        let cmp = n == 0 ? 0 : Int(memcmp(base+x.lowerBound,base+y.lowerBound,n))
                        let delta = cmp == 0 ? x.count-y.count : cmp
                        return action == .asc ? delta < 0 : delta > 0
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
            case .unique:
                var seen = Set<ArraySlice<UInt8>>()
                order.removeAll { !seen.insert(part($0)).inserted }
            case .adjacent: order.removeAll { $0 > 0 && part($0).elementsEqual(part($0-1)) }
            case .empty: order.removeAll { rows[$0].body.isEmpty }
            case .blank: order.removeAll { left(rows[$0].body) == rows[$0].body.upperBound }
            case .left,.right,.both: break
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
            let sep = rows[slot == order.count-1 ? rows.count-1 : order.count == rows.count ? slot:j]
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
        case .sql: marker = "--"
        case .python,.shell: marker = "#"
        case .json: NSSound.beep(); return
        default: marker = "//"
        }
        runRows(.both,comment:marker)
    }
    func runRows(_ action:RowAction,comment:String? = nil) {
        if tape.playing { tape.error = true; return }
        guard let doc = delegate as? Note, isEditable, !hasMarkedText(), multi.isEmpty, !transforming else { NSSound.beep(); return }
        let selection = selectedRange()
        let whole = selection.length == 0 && comment == nil
        if whole && doc.pages != nil {
            doc.statusMessage(ui("请先选择当前区块中要处理的行","Select lines in this page first."))
            return
        }
        let area = whole ? NSRange(location:0,length:backing.length) : selectedRows(selection)
        guard area.length > 0 else { return }
        let revision = doc.revision
        let source = backing.substring(with:area)
        let label = comment == nil ? localizedTitle(action.rawValue) : ui("切换行注释","Toggle Line Comment")
        let finish:(String?) -> Void = { [weak self,weak doc] value in
            guard let self,let doc else { return }
            self.transforming = false
            guard doc.revision == revision, self.selectedRange() == selection, self.isEditable,
                  self.multi.isEmpty, !self.hasMarkedText(), self.window != nil else {
                doc.statusMessage(ui("正文或选区已更改，未应用","Text or selection changed. Nothing applied.")+label)
                return
            }
            guard let value else { doc.statusMessage(ui("超过 100 万行，请分段选择处理","Over a million lines. Select smaller ranges.")); return }
            guard !value.utf8.elementsEqual(source.utf8) else { doc.update(); return }
            self.vim.reset(); self.emacs.cancel()
            self.replace(area,with:value,caret:area.location)
            self.undoManager?.setActionName(label)
            if selection.length > 0 {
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
        if area.length < 32768 { finish(RowTools.apply(action,to:source,comment:comment)); return }
        transforming = true
        doc.statusMessage(ui("正在处理 · ","Processing · ")+label)
        DispatchQueue.global(qos:.userInitiated).async {
            let value = RowTools.apply(action,to:source,comment:comment)
            DispatchQueue.main.async { finish(value) }
        }
    }
}
