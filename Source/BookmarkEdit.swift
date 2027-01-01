import Cocoa

extension Note {
    var canEditMarkedRows:Bool {
        guard let t = editor, !bookmarks.isEmpty, pages == nil, t.isEditable, !t.hasMarkedText(),
              t.multi.isEmpty, !t.transforming, !t.tape.playing, t.tape.recording == nil else { return false }
        return true
    }

    @objc func cutMarkedRows(_ item:NSMenuItem) {
        editMarkedRows(nil,title:item.title) { value in
            let board = NSPasteboard.general
            board.clearContents()
            return board.setString(value,forType:.string)
        }
    }
    @objc func pasteMarkedRows(_ item:NSMenuItem) {
        guard canEditMarkedRows, let value = NSPasteboard.general.string(forType:.string) else { return }
        editMarkedRows(value,title:item.title) { _ in false }
    }

    // Only rebuild the interval between the first and last affected rows.
    func editMarkedRows(_ replacement:String?,title:String,write:(String)->Bool) {
        guard canEditMarkedRows, let t = editor else { return }
        let anchors = bookmarks, version = revision
        let text = t.backing
        let starts = anchors.sorted()
        guard let first = starts.first, first >= 0 else { return }
        let size = replacement?.utf16.count ?? 0
        if let value = replacement {
            guard !value.isEmpty, size <= 8_388_608 / starts.count,
                  value.rangeOfCharacter(from:.newlines) == nil else {
                statusMessage(ui("请复制非空单行文本，替换总量不可超过 8M 个 UTF-16 单元","Copy one nonempty line. Limit: 8M UTF-16 units across all replacements."))
                return
            }
        }
        var end = first, written = first
        var output = "", cut = "", marks = Set<Int>()
        for start in starts {
            guard start >= end, start <= text.length else { return }
            let line = t.row(at:start)
            guard line.start == start else { return }
            if start > end {
                output += text.substring(with:NSRange(location:end,length:start-end))
                written += start-end
            }
            if let value = replacement {
                marks.insert(written)
                output += value
                output += text.substring(with:t.span(line.content,line.end))
                written += size + line.end-line.content
            } else {
                cut += text.substring(with:line.range)
            }
            end = line.end
        }
        let range = t.span(first,end)
        if replacement == nil {
            guard !cut.isEmpty else { return }
            guard write(cut) else {
                statusMessage(ui("无法写入剪贴板，原文未更改","Clipboard write failed. Text unchanged."))
                return
            }
        } else if text.substring(with:range).utf8.elementsEqual(output.utf8) { return }
        guard canEditMarkedRows, revision == version, bookmarks == anchors else { return }
        t.vim.reset()
        t.emacs.cancel()
        t.breakUndoCoalescing()
        t.undoManager?.beginUndoGrouping()
        bookmarkCheckpoint(anchors,restore:true)
        t.replace(range,with:output,caret:first)
        bookmarks = marks
        gutter.needsDisplay = true
        bookmarkCheckpoint(marks,restore:false)
        t.undoManager?.setActionName(title)
        t.undoManager?.endUndoGrouping()
        update()
    }
}
