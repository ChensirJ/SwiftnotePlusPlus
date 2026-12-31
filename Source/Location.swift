import Cocoa

extension Note {
    // NSTextView and the MCP API both use UTF-16 offsets. Reject coordinates
    // inside a composed character (including CRLF) instead of rounding them.
    func resolveLocation(_ input:String) -> NSRange? {
        // Only recognize this document's exact path. Never open a pasted path.
        if input.hasPrefix("/"), pages == nil, let path = localFile?.path {
            let prefix = path + ":"
            guard input.utf8.starts(with:prefix.utf8) else { return nil }
            let suffix = input.utf8.dropFirst(prefix.utf8.count)
            guard suffix.count <= 64, suffix.filter({ $0 == 58 }).count == 1,
                  suffix.allSatisfy({ $0 == 58 || (48...57).contains($0) }) else { return nil }
            return resolveLocation(String(decoding:suffix,as:UTF8.self))
        }
        guard let editor, !input.isEmpty, input.utf8.count <= 64 else { return nil }
        let text = editor.backing
        func number(_ s:Substring) -> Int? {
            guard !s.isEmpty, s.utf8.allSatisfy({ (48...57).contains($0) }) else { return nil }
            return Int(s)
        }
        func boundary(_ i:Int) -> Bool {
            if i == 0 || i == text.length { return true }
            if text.character(at:i-1) == 13 && text.character(at:i) == 10 { return false }
            return text.rangeOfComposedCharacterSequence(at:i).location == i
        }
        let fields = input.split(separator:":",omittingEmptySubsequences:false)
        guard fields.count <= 2, let first = fields.first else { return nil }
        if first.first == "#" {
            guard let start = number(first.dropFirst()), start <= text.length,
                  let length = fields.count == 2 ? number(fields[1]) : 0,
                  length <= text.length-start, boundary(start), boundary(start+length) else { return nil }
            return NSRange(location:start,length:length)
        }
        let line:Int
        if first.first == "+" || first.first == "-" {
            guard let amount = number(first.dropFirst()) else { return nil }
            let current = position(editor.selectedRange().location).0
            let (target,overflow) = current.addingReportingOverflow(first.first == "-" ? -amount : amount)
            guard !overflow else { return nil }
            line = target
        } else {
            guard let absolute = number(first) else { return nil }
            line = absolute
        }
        guard line > 0, line-1 <= text.length, let start = offset(line:line) else { return nil }
        guard fields.count == 2 else { return NSRange(location:start,length:0) }
        guard let column = number(fields[1]), column > 0,
              column-1 <= editor.row(at:start).content-start else { return nil }
        let point = start + (column-1)
        return boundary(point) ? NSRange(location:point,length:0) : nil
    }

    @discardableResult func navigateLocation(_ input:String) -> Bool {
        guard !editor.hasMarkedText(), let range = resolveLocation(input) else {
            statusMessage(ui("无效位置：请检查行列、范围和字符边界","Invalid position. Check line, column, range and character boundaries."))
            return false
        }
        editor.endMulti()
        editor.vim.reset()
        editor.emacs.cancel()
        editor.setSelectedRange(range)
        revealSelection()
        editor.scrollRangeToVisible(range)
        update()
        return true
    }
}
