import Cocoa

func testSwitcher() throws {
    func make(_ name:String?) -> Note {
        let note = Note()
        if let name { note.fileURL = URL(fileURLWithPath:"/Projects/"+name) }
        docs.addDocument(note)
        note.makeWindowControllers()
        return note
    }
    let a = make("Editor/Notebook.swift")
    let b = make("Tests/Notebook.swift")
    let c = make("配置/init.el")
    let blank = make(nil)
    defer { a.close(); b.close(); blank.close() }
    b.editor.string = "let title = 42"
    b.editor.cursor(4)
    blank.updateChangeCount(.changeDone)
    a.showWindows()
    a.editor.window?.makeKeyAndOrderFront(nil)
    a.switchDocument(nil)
    guard let sheet = a.switcher else { verify(false); return }
    func settle() { RunLoop.main.run(until:Date().addingTimeInterval(0.35)) }
    settle()
    verify(sheet.hits.count == 4 && sheet.hits.last?.id == a.documentID)
    verify(sheet.hits.contains { $0.id == blank.documentID && $0.state.contains("●") && $0.name == ui("未命名 1","Untitled 1") })
    if let path = ProcessInfo.processInfo.environment["SN_SWITCH"] {
        let root = sheet.panel.contentView!.superview!
        root.layoutSubtreeIfNeeded()
        let rep = root.bitmapImageRepForCachingDisplay(in:root.bounds)!
        root.cacheDisplay(in:root.bounds,to:rep)
        try rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:path))
    }
    sheet.search.stringValue = "Notebook"
    sheet.filter()
    verify(sheet.hits.count == 2)
    let handled = sheet.control(sheet.search,textView:a.editor,doCommandBy:#selector(NSResponder.moveUp(_:)))
    verify(handled && sheet.table.selectedRow == 1)
    sheet.search.stringValue = "配置"
    sheet.filter()
    verify(sheet.hits.count == 1 && sheet.hits[0].id == c.documentID)
    c.close()
    sheet.choose()
    verify(sheet.panel.sheetParent != nil && !sheet.info.stringValue.isEmpty)
    sheet.search.stringValue = "tests NOTE"
    sheet.filter()
    verify(sheet.hits.count == 1 && sheet.hits.first?.id == b.documentID)
    let accepted = sheet.control(sheet.search,textView:a.editor,doCommandBy:#selector(NSResponder.insertNewline(_:)))
    verify(accepted)
    settle()
    verify(a.switcher == nil && b.editor.window?.isVisible == true && b.editor.selectedRange().location == 4)
    verify(b.editor.window?.firstResponder === b.editor)
    verify(b.editor.string == "let title = 42" && blank.isDocumentEdited)
    blank.updateChangeCount(.changeCleared)
    print("PASS SWITCHER real sheet, duplicate filenames, dirty untitled, path filter, arrows, stale document, target focus and caret")
}
