import Cocoa
func testPalette() throws {
    let d = Note()
    docs.addDocument(d)
    d.makeWindowControllers()
    defer { d.close() }
    let t = d.editor!
    t.string = "10\n2"
    t.cursor(0)
    NSApp.activate(ignoringOtherApps:true)
    d.showWindows()
    t.window!.makeKeyAndOrderFront(nil)
    func settle() { RunLoop.main.run(until:Date().addingTimeInterval(0.5)) }
    settle()
    t.window!.makeMain()
    t.window!.makeKey()
    let readyBy = Date().addingTimeInterval(8)
    while (!NSApp.isActive || !t.window!.isKeyWindow) && Date() < readyBy {
        NSApp.activate(ignoringOtherApps:true)
        t.window!.makeKeyAndOrderFront(nil)
        settle()
    }
    verify(NSApp.isActive && t.window!.isKeyWindow)
    d.showPalette(nil)
    settle()
    guard let s = d.switcher else { verify(false); return }
    print("Palette activation:",NSApp.isActive,t.window === NSApp.mainWindow,s.hits.count)
    verify(s.hits.count > 20)
    s.search.stringValue = ui("排序","sort")
    s.filter()
    verify(s.hits.count > 4)
    s.panel.contentView!.layoutSubtreeIfNeeded()
    let table = s.table
    let visible = table.visibleRect
    print("Palette geometry:",visible,table.rect(ofRow:0),table.rect(ofRow:7))
    for row in 0..<8 {
        for column in 0..<3 {
            guard let cell = table.view(atColumn:column,row:row,makeIfNecessary:true) as? NSTableCellView,
                  let label = cell.textField else { verify(false); return }
            cell.layoutSubtreeIfNeeded()
            let box = label.convert(label.bounds,to:table)
            verify(box.height > 0 && abs(box.midY - table.rect(ofRow:row).midY) <= 0.5)
        }
    }
    verify(abs(visible.height - 8 * table.rowHeight) <= 0.5)
    print("PASS CENTERED 24 labels, 8 complete rows")
    if let path = ProcessInfo.processInfo.environment["SN_PALETTE"] {
        let root = s.panel.contentView!.superview!
        root.layoutSubtreeIfNeeded()
        let rep = root.bitmapImageRepForCachingDisplay(in:root.bounds)!
        root.cacheDisplay(in:root.bounds,to:rep)
        try rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:path))
    }
    s.search.stringValue = ui("整数升序","integer ascending")
    s.filter()
    verify(s.hits.count == 1)
    s.choose()
    settle()
    print("Palette dispatch:",d.switcher == nil,t.window?.isKeyWindow == true,t.string.debugDescription)
    verify(d.switcher == nil && t.string == "2\n10")
    t.undoManager?.undo()
    verify(t.string == "10\n2")
    d.showPalette(nil)
    settle()
    guard let second = d.switcher else { verify(false); return }
    second.search.stringValue = "no-such-command-zz-123"
    second.filter()
    verify(second.hits.isEmpty)
    second.choose()
    verify(d.switcher === second)
    second.cancel()
    settle()
    verify(d.switcher == nil && t.string == "10\n2")
    print("PASS PALETTE search, run and undo")
    testNamedCommands(d)
}
