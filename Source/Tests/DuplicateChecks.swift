import Cocoa

func testDuplicateBuffer() throws {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".swift")
    let saved = try Encoding.le.encode("let a = 1\r\n// 🙂\r\n")
    try saved.write(to:url)
    defer { try? FileManager.default.removeItem(at:url) }
    let source = try docs.makeDocument(withContentsOf:url,ofType:"public.plain-text") as! Note
    docs.addDocument(source)
    source.makeWindowControllers()
    defer { source.close(); docs.closedFiles.clear() }
    let item = file.items.first { $0.action == #selector(Note.duplicateBuffer(_:)) }!
    verify(item.shortcutLabel == "⌥⇧⌘D" && item.commandName == "duplicate-buffer")
    let shared = SharedEditor(source)
    verify(!source.validateMenuItem(item))
    shared.stop()
    verify(source.validateMenuItem(item))
    source.switchMode(1)
    source.editor.replace(NSRange(location:8,length:1),with:"42")
    source.bookmarks = [1,2]
    source.editor.setSelectedRange(NSRange(location:8,length:2))
    let original = try source.data(ofType:"public.plain-text")
    verify(original != saved)
    let copy = try source.makeBufferCopy()
    defer { copy.close() }
    verify(copy.fileURL == nil && copy.documentID != source.documentID && copy.isDocumentEdited)
    verify(copy.active == .swift && copy.editor.mode == 1 && copy.editor.ending == source.editor.ending)
    verify(copy.bookmarks == source.bookmarks && copy.editor.selectedRange() == source.editor.selectedRange())
    let bytes = try copy.data(ofType:"public.plain-text")
    verify(bytes == original && copy.undoManager?.canUndo != true)
    copy.editor.replace(NSRange(location:8,length:2),with:"99")
    copy.bookmarks.removeAll()
    verify(source.editor.string.contains("42") && source.bookmarks == [1,2])
    copy.undoManager?.undo()
    verify(copy.editor.string == source.editor.string)
    let disk = try Data(contentsOf:url)
    verify(disk == saved && source.fileURL == url)
    print("PASS DUPLICATE unsaved edits, untitled dirty state, UTF-16, CRLF, selection, syntax, keymap, bookmarks, undo, MCP isolation")
}
