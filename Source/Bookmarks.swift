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
