import Cocoa

extension Editor {
    // Logical columns, independent of soft wrap. A grapheme costs one cell;
    // tabs advance to a configured stop. A partial tab is never split.
    func rectangle(from anchor:Int,to head:Int) -> [NSRange]? {
        let text = backing
        guard anchor >= 0, head >= 0, max(anchor,head) <= text.length else { return nil }
        let first = row(at:min(anchor,head)), last = row(at:max(anchor,head))
        let width = max(1,indentation.width)
        var budget = 2_000_000
        func scan(_ line:Row,until limit:Int,column target:Int) -> (Int,Int)? {
            var i = line.start, column = 0
            while i < min(limit,line.content) && column < target {
                budget -= 1
                guard budget >= 0 else { return nil }
                let unit = text.character(at:i)
                let end = unit < 128 && (i+1 == line.content || text.character(at:i+1) < 128) ? i+1 : next(i)
                guard end <= limit else { return nil }
                let advance = unit == 9 ? width-column%width : 1
                if column+advance > target { break }
                column += advance
                i = end
            }
            return (i,column)
        }
        guard let (_,a) = scan(first,until:min(anchor,head),column:Int.max),
              let (_,b) = scan(last,until:max(anchor,head),column:Int.max) else { return nil }
        let left = min(a,b), right = max(a,b)
        var result:[NSRange] = []
        var current = first
        while true {
            guard result.count < 4096,
                  let (start,_) = scan(current,until:current.content,column:left),
                  let (end,_) = scan(current,until:current.content,column:right) else { return nil }
            result.append(span(start,end))
            if current.start == last.start { break }
            guard current.end > current.start, current.end <= last.start else { return nil }
            current = row(at:current.end)
        }
        if head < anchor { result.reverse() }
        return result
    }

    func selectRectangle(from anchor:Int,to head:Int) {
        guard mode == 0, !hasMarkedText(), !transforming,
              let ranges = rectangle(from:anchor,to:head) else {
            (delegate as? Note)?.statusMessage(ui("列选区需要 macOS 键位，最多 4096 行；请缩小范围。","Use macOS keys and a smaller column selection (up to 4,096 lines)."))
            return
        }
        setPoints(ranges)
        columnMode = !multi.isEmpty
    }

    func pasteColumn(_ value:String) {
        guard columnMode, !multi.isEmpty, value.utf16.count <= 32*1024*1024 else { return }
        let rows = value.split(maxSplits:multi.count+1,omittingEmptySubsequences:false,whereSeparator:{ $0.isNewline })
        if rows.count == 1 { multiEdit(value); return }
        guard rows.count == multi.count || (rows.count == multi.count+1 && rows.last?.isEmpty == true) else {
            (delegate as? Note)?.statusMessage(ui("粘贴行数与列选区不匹配","Clipboard row count does not match the column selection."))
            return
        }
        var i = 0
        multiEdit("",custom:{ _ in
            let part = String(rows[i])
            i += 1
            return (part,part.utf16.count)
        })
    }

    @objc func rectangularSelection(_ sender:Any?) {
        let r = selectedRange()
        guard r.length > 0, multi.isEmpty else { NSSound.beep(); return }
        selectRectangle(from:r.location,to:NSMaxRange(r))
    }
}
