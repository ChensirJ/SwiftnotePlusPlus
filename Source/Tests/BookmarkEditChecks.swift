import Cocoa
func testBookmarkEditing() {
    let d = Note()
    docs.addDocument(d)
    d.makeWindowControllers()
    defer { d.close() }
    let t = d.editor!
    let input = "A\r\n🙂\n中\rZ"
    t.string = input
    let board = NSPasteboard.withUniqueName()
    defer { board.releaseGlobally() }
    let items = searchMenu.items.filter { $0.action == #selector(Note.cutMarkedRows(_:)) || $0.action == #selector(Note.pasteMarkedRows(_:)) }
    verify(items.count == 2 && items.allSatisfy { !d.validateMenuItem($0) })
    d.bookmarks = [3,8]
    verify(items.allSatisfy { d.validateMenuItem($0) })
    d.editMarkedRows(nil,title:"Cut") { _ in false }
    verify(t.string == input && d.bookmarks == [3,8])
    d.editMarkedRows(nil,title:"Cut") { _ in d.bookmarks = [0]; return true }
    verify(t.string == input && d.bookmarks == [0])
    d.bookmarks = [3,8]
    for bad in ["","one\r\ntwo","one\u{2028}two"] {
        d.editMarkedRows(bad,title:"Paste") { _ in false }
        verify(t.string == input && d.bookmarks == [3,8])
    }
    for value in [nil,"替换🙂"] as [String?] {
        t.undoManager?.removeAllActions()
        d.editMarkedRows(value,title:"Edit") { board.setString($0,forType:.string) }
        let expected = value == nil ? "A\r\n中\r" : "A\r\n替换🙂\n中\r替换🙂"
        let marks:Set<Int> = value == nil ? [] : [3,10]
        verify(t.string == expected && d.bookmarks == marks)
        verify(board.string(forType:.string) == "🙂\nZ")
        t.undoManager?.undo()
        verify(t.string == input && d.bookmarks == [3,8])
        t.undoManager?.redo()
        verify(t.string == expected && d.bookmarks == marks)
        t.undoManager?.undo()
    }
    t.string = "abc\r\n"
    d.bookmarks = [5]
    d.editMarkedRows(nil,title:"Cut") { _ in verify(false); return false }
    verify(t.string == "abc\r\n")
    d.editMarkedRows("末行",title:"Paste") { _ in false }
    verify(t.string == "abc\r\n末行" && d.bookmarks == [5])
    print("PASS MARKED EDIT cut, isolated clipboard, failed write, stale anchors, replace, CRLF, emoji, EOF, undo and redo")
}
