import Cocoa

func testReopen() throws {
    let history = docs.closedFiles
    history.clear()
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let fm = FileManager.default
    try fm.createDirectory(at:root,withIntermediateDirectories:true)
    defer { history.clear(); try? fm.removeItem(at:root) }
    let a = root.appendingPathComponent("中文🙂.txt")
    let b = root.appendingPathComponent("other.txt")
    let data = Data("abc\r\n🙂 hello".utf8)
    for url in [a,b] { try data.write(to:url) }
    let item = file.items.first { $0.action == #selector(ClosedFiles.reopenClosed(_:)) }!
    verify(!history.validateMenuItem(item) && item.shortcutLabel == "⇧⌘T")
    func wait(_ url:URL) -> Note {
        let deadline = Date().addingTimeInterval(4)
        while (history.opening || docs.document(for:url) == nil) && Date() < deadline {
            RunLoop.main.run(until:Date().addingTimeInterval(0.01))
        }
        verify(!history.opening && docs.document(for:url) is Note)
        return docs.document(for:url) as! Note
    }
    func open(_ url:URL) -> Note {
        docs.openDocument(withContentsOf:url,display:true) { _,_,err in verify(err == nil) }
        return wait(url)
    }
    let first = open(a)
    first.switchMode(2)
    first.editor.setSelectedRange(NSRange(location:5,length:2))
    first.bookmarks = [5]
    first.close()
    open(b).close()
    verify(history.count == 2 && history.validateMenuItem(item))
    history.reopenClosed(nil)
    let second = wait(b)
    verify(history.count == 1)
    history.reopenClosed(nil)
    let restored = wait(a)
    verify(restored.editor.mode == 2 && restored.bookmarks == [5])
    verify(restored.editor.selectedRange() == NSRange(location:5,length:2))
    verify(!restored.isDocumentEdited && history.count == 0)
    restored.close()
    second.close()
    try fm.removeItem(at:b)
    try Data("new".utf8).write(to:a)
    try fm.setAttributes([.modificationDate:Date(timeIntervalSince1970:1000)],ofItemAtPath:a.path)
    history.reopenClosed(nil)
    let changed = wait(a)
    verify(changed.editor.string == "new" && changed.bookmarks.isEmpty && history.count == 0)
    changed.close()
    let existing = open(a)
    existing.editor.cursor(2)
    history.reopenClosed(nil)
    verify(history.count == 0 && existing.editor.selectedRange().location == 2)
    existing.close()
    let menu = NSMenu()
    docs.populateRecent(menu,urls:[])
    verify(menu.items.last?.action == #selector(NSDocumentController.clearRecentDocuments(_:)))
    history.clear()
    verify(!history.validateMenuItem(item))
    print("PASS REOPEN order, Emoji selection, bookmarks, Emacs, deleted and changed files, existing editor, clear")
}
