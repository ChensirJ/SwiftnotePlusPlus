import Cocoa

func testEditing() throws {
    let doc = try docs.makeUntitledDocument(ofType:"public.text") as! Note
    doc.makeWindowControllers()
    defer { doc.close() }
    let t = doc.editor!
    verify(doc.modeControl?.selectedSegment == 0)
    doc.modeControl?.selectedSegment = 1
    if let control = doc.modeControl { doc.modeClicked(control) }
    verify(t.mode == 1)
    doc.switchMode(2)
    verify(doc.modeControl?.selectedSegment == 2)
    doc.toggleNumbers(nil)
    verify(doc.gutter.isHidden && t.enclosingScrollView?.frame.minX == 0)
    doc.toggleNumbers(nil)
    doc.toggleWrap(nil)
    verify(!t.textContainer!.widthTracksTextView && t.isHorizontallyResizable)
    doc.toggleWrap(nil)
    doc.zoomIn(nil)
    verify(t.font?.pointSize == 16 && t.textContainer!.widthTracksTextView)
    doc.zoomReset(nil)
    verify(t.font?.pointSize == 15 && !doc.isDocumentEdited)
    print("PASS AppKit toolbar, mode control, gutter, wrap, zoom, document clean")
    func load(_ value:String,_ mode:Int = 1,_ p:Int = 0) {
        t.mode = mode
        t.ending = Ending.detect(value)
        t.string = value
        t.cursor(p)
        t.undoManager?.removeAllActions()
    }
    func key(_ s:String,_ mods:NSEvent.ModifierFlags = [],code:UInt16 = 0) {
        guard let event = NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:mods,timestamp:0,
          windowNumber:t.window!.windowNumber,context:nil,characters:s,charactersIgnoringModifiers:s,isARepeat:false,keyCode:code) else {
            verify(false)
            return
        }
        t.keyDown(with:event)
    }
    func keys(_ value:String) { for c in value { key(String(c)) } }
    func expected(_ value:String,_ line:UInt = #line) {
        if t.string != value { print("got",t.string.debugDescription,"expected",value.debugDescription) }
        verify(t.string == value,file:#fileID,line:line)
    }
    let pasteboardCount = NSPasteboard.general.changeCount
    load("one two three four five")
    keys("2d2w")
    expected("five")
    keys("P")
    expected("one two three four five")
    load("a\r\nβ\r\n👩‍🔧🙂\r\nz")
    keys("2dd")
    expected("👩‍🔧🙂\r\nz")
    keys("P3gg")
    expected("a\r\nβ\r\n👩‍🔧🙂\r\nz")
    verify(t.selectedRange().location == 6)
    keys("2x")
    expected("a\r\nβ\r\n\r\nz")
    load("abc\r\nend")
    keys("Gdd")
    expected("abc")
    keys("p")
    expected("abc\r\nend")
    load("red green blue")
    keys("wcw")
    expected("red  blue")
    verify(t.state == "INSERT")
    key("\u{1b}",code:53)
    verify(t.state == "NORMAL")
    load("中🙂a\r\nb")
    keys("vl")
    verify(t.state == "VISUAL" && t.selectedRange() == NSRange(location:0,length:3))
    keys("d")
    expected("a\r\nb")
    load("one\ntwo\nthree\nfour")
    keys("VjyGp")
    expected("one\ntwo\nthree\nfour\none\ntwo")
    load("a\nb\nc")
    keys("2>>")
    expected("    a\n    b\nc")
    keys("2<<J")
    expected("a b\nc")
    load("  alpha\n  beta\n")
    keys("^d$")
    expected("  \n  beta\n")
    verify(NSPasteboard.general.changeCount == pasteboardCount)
    print("PASS Vim: event dispatch, 2d2w, 2dd, P/p, G, 3gg, emoji, CRLF, cw, Esc, visual, linewise, shifts, J, system clipboard unchanged")

    func ctrl(_ s:String) { key(s,.control) }
    func meta(_ s:String) { key(s,.option) }
    load("a🙂b\r\n你好",2)
    ctrl(" ")
    ctrl("f")
    ctrl("f")
    verify(t.selectedRange() == NSRange(location:0,length:3))
    ctrl("w")
    expected("b\r\n你好")
    ctrl("g") // separate the previous kill from the next consecutive C-k pair
    ctrl("k")
    ctrl("k")
    expected("你好")
    ctrl("y")
    expected("b\r\n你好")
    meta("y")
    expected("a🙂你好")
    ctrl("x")
    verify(t.state.contains("C-x"))
    key("h")
    verify(t.selectedRange().length == t.backing.length)
    ctrl("g")
    verify(t.selectedRange().length == 0)
    load("one two three",2)
    meta("f")
    verify(t.selectedRange().location == 3)
    ctrl("a")
    meta("d")
    expected(" two three")
    ctrl("y")
    expected("one two three")
    ctrl("a")
    ctrl("f")
    ctrl("t")
    expected("noe two three")
    print("PASS Emacs: mark, region, kill chain, yank, yank-pop, C-x h, C-g, M-f, M-d, C-t")

    load("a\r\nb\r\nc",0)
    let item = NSMenuItem()
    item.tag = 1
    t.setSelectedRange(NSRange(location:0,length:6))
    t.moveLines(item)
    expected("c\r\na\r\nb")
    item.tag = 0
    t.moveLines(item)
    expected("a\r\nb\r\nc")
    t.cursor(6)
    t.duplicateLines(nil)
    expected("a\r\nb\r\nc\r\nc")
    t.deleteLines(nil)
    expected("a\r\nb\r\nc")
    t.cursor(0)
    t.joinSelected(nil)
    expected("a b\r\nc")
    let privateBoard = NSPasteboard.withUniqueName()
    defer { privateBoard.releaseGlobally() }
    let beforeTransfer = NSPasteboard.general.changeCount
    verify(edit.items.first { $0.commandName == "copy-lines" }?.shortcutLabel == "⇧⌘C")
    verify(edit.items.first { $0.commandName == "cut-lines" }?.shortcutLabel == "⇧⌘X")
    let mixed = "head\r\n中🙂\r\nx\ntail"
    load(mixed,0)
    let target = t.backing.range(of:"🙂\r\nx\n")
    t.setSelectedRange(target)
    verify(t.transferLines(to:privateBoard,cut:false))
    verify(privateBoard.string(forType:.string) == "中🙂\r\nx\n")
    verify(t.selectedRange() == target && t.string == mixed && t.undoManager?.canUndo != true)
    verify(t.transferLines(to:privateBoard,cut:true))
    expected("head\r\ntail")
    t.undoManager?.undo()
    expected(mixed)
    t.cursor(t.backing.length)
    verify(t.transferLines(to:privateBoard,cut:true))
    verify(privateBoard.string(forType:.string) == "tail")
    expected("head\r\n中🙂\r\nx")
    t.undoManager?.undo()
    expected(mixed)
    load("a\r\n",0,3)
    verify(!t.transferLines(to:privateBoard,cut:true))
    verify(privateBoard.string(forType:.string) == "tail")
    t.cursor(0)
    t.isEditable = false
    verify(!t.transferLines(to:privateBoard,cut:true))
    verify(t.transferLines(to:privateBoard,cut:false))
    verify(privateBoard.string(forType:.string) == "a\r\n")
    t.isEditable = true
    verify(NSPasteboard.general.changeCount == beforeTransfer)
    print("PASS LINE CLIPBOARD shortcuts, mixed endings, exclusive line boundary, EOF, read-only and undo")
    print("PASS macOS line commands: multi-line move both directions, final line duplicate/delete, join, CRLF")
}

func testWriteQuit() throws {
    let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+".txt")
    try Data("old\n".utf8).write(to:file)
    defer { try? FileManager.default.removeItem(at:file) }
    let doc = try docs.makeDocument(withContentsOf:file,ofType:"public.plain-text") as! Note
    docs.addDocument(doc)
    doc.makeWindowControllers()
    doc.editor.replace(NSRange(location:0,length:3),with:"已保存")
    RunLoop.main.run(until:Date().addingTimeInterval(0.05))
    verify(doc.isDocumentEdited)
    doc.finishWriteQuit(doc,didSave:false,context:nil)
    verify(!doc.windowControllers.isEmpty)
    doc.writeQuit()
    let timeout = Date().addingTimeInterval(3)
    while !doc.windowControllers.isEmpty && Date() < timeout {
        RunLoop.main.run(until:Date().addingTimeInterval(0.01))
    }
    let bytes = try Data(contentsOf:file)
    verify(bytes == Data("已保存\n".utf8))
    verify(doc.windowControllers.isEmpty)
    print("PASS :wq declined callback keeps editor; saved bytes verified and window closed")
}
