import Cocoa

extension Note {
    func markHits(_ hits:[SearchHit]) {
        for hit in hits where hit.identity == documentID && hit.revision == revision {
            if let start = offset(line:hit.line) { bookmarks.insert(start) }
        }
        gutter.needsDisplay = true
    }

    func toggle(at start:Int) {
        if !bookmarks.insert(start).inserted { bookmarks.remove(start) }
        gutter.needsDisplay = true
    }

    @objc func toggleBookmark(_ sender:Any?) {
        toggle(at:editor.row(at:editor.selectedRange().location).start)
    }

    @objc func clearBookmarks(_ sender:Any?) {
        bookmarks.removeAll()
        gutter.needsDisplay = true
    }

    @objc func visitBookmark(_ item:NSMenuItem) {
        guard !bookmarks.isEmpty else { NSSound.beep(); return }
        let current = editor.row(at:editor.selectedRange().location).start
        let previous = item.tag == 1
        let next = previous ? bookmarks.lazy.filter { $0 < current }.max() ?? bookmarks.max()
                            : bookmarks.lazy.filter { $0 > current }.min() ?? bookmarks.min()
        if let next {
            editor.window?.makeFirstResponder(editor)
            editor.cursor(next)
            let body = editor.row(at:next).body
            if body.length > 0 { editor.showFindIndicator(for:body) }
        }
    }

    func bookmarkedText() -> String {
        let s = editor.backing
        return bookmarks.sorted().map { s.substring(with:editor.row(at:$0).range) }.joined()
    }

    @objc func copyBookmarks(_ sender:Any?) {
        guard !bookmarks.isEmpty else { return }
        let text = bookmarkedText()
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text,forType:.string)
    }

    // Anchors follow the original start character. Reconcile only the anchors
    // inside the edited paragraph; the remaining tail shifts by the UTF-16 delta.
    func adjustBookmarks(_ s:NSString,_ range:NSRange,_ delta:Int) {
        guard !bookmarks.isEmpty else { return }
        let oldEnd = NSMaxRange(range)-delta
        var shifted = Set<Int>()
        for offset in bookmarks {
            if offset < range.location { shifted.insert(offset); continue }
            if offset > oldEnd { shifted.insert(offset+delta); continue }
            if offset < oldEnd && offset > range.location { continue }
            let target = offset == oldEnd ? offset+delta : range.location
            if target >= 0 && target <= s.length {
                shifted.insert(s.lineRange(for:NSRange(location:target,length:0)).location)
            }
        }
        bookmarks = shifted
        gutter.needsDisplay = true
    }
}

extension Note {
    @objc func invertBookmarks(_ sender:Any?) {
        let limit = editor.backing.length
        guard position(limit).0 <= 100_000 else {
            statusMessage(ui("超过十万行，未反选书签","Over 100,000 lines. Bookmarks unchanged."))
            return
        }
        var inverse = Set<Int>()
        var line = 1
        while let start = offset(line:line) {
            if !bookmarks.contains(start) { inverse.insert(start) }
            line += 1
        }
        bookmarks = inverse
        gutter.needsDisplay = true
    }

    // Register on both sides of the text edit. Undo runs the first callback
    // last, redo runs the second last, after TextKit has adjusted anchors.
    func bookmarkCheckpoint(_ anchors:Set<Int>, restore:Bool) {
        editor.undoManager?.registerUndo(withTarget:self) { note in
            note.bookmarkCheckpoint(anchors,restore:!restore)
            if restore {
                note.bookmarks = anchors
                note.gutter.needsDisplay = true
            }
        }
    }

    @objc func filterBookmarks(_ item:NSMenuItem) {
        let t = editor!
        guard pages == nil else {
            statusMessage(ui("大文件模式不支持整篇书签筛选","Bookmark filtering is unavailable in paged mode."))
            return
        }
        guard !bookmarks.isEmpty, t.isEditable, !t.hasMarkedText(), t.multi.isEmpty,
              !t.transforming, !t.tape.playing, t.tape.recording == nil else { NSSound.beep(); return }
        let keep = item.tag == 1
        let text = t.backing
        let length = text.length
        var output = ""
        var newMarks = Set<Int>()
        var end = 0
        var written = 0
        // Copy contiguous gaps, never split the whole document into rows.
        for start in bookmarks.sorted() {
            guard start >= end, start <= length else { return }
            let line = t.row(at:start)
            guard line.start == start else { return }
            if keep {
                // Removing an intervening row can join CR and LF into a
                // single separator. Never bookmark the middle of a CRLF.
                if !(line.range.length == 1 && text.character(at:start) == 10 &&
                     end > 0 && text.character(at:end-1) == 13) {
                    newMarks.insert(written)
                }
                output += text.substring(with:line.range)
                written += line.range.length
            } else if start > end {
                output += text.substring(with:NSRange(location:end,length:start-end))
            }
            end = line.end
        }
        if !keep && end < length { output += text.substring(from:end) }
        guard output.utf16.count != length else { return }
        t.vim.reset(); t.emacs.cancel()
        t.breakUndoCoalescing()
        t.undoManager?.beginUndoGrouping()
        bookmarkCheckpoint(bookmarks,restore:true)
        t.replace(NSRange(location:0,length:length),with:output,caret:0)
        bookmarks = newMarks
        gutter.needsDisplay = true
        bookmarkCheckpoint(newMarks,restore:false)
        t.undoManager?.setActionName(item.title)
        t.undoManager?.endUndoGrouping()
        update()
    }
}
