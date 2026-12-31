import Cocoa

func testMarkdownTasks() {
    let d = Note()
    d.makeWindowControllers()
    defer { d.close() }
    d.language = .markdown
    let t = d.editor!
    let source = "- [ ] 中文🙂\r\n* [X] done\r\n~~~\r\n- [ ] sample\r\n~~~\r\n+ [ ] last"
    t.string = source
    let r = NSRange(location:0,length:t.backing.range(of:"+ [ ]").location)
    t.setSelectedRange(r)
    t.undoManager?.removeAllActions()
    d.toggleMarkdownTasks(nil)
    verify(t.string == "- [x] 中文🙂\r\n* [x] done\r\n~~~\r\n- [ ] sample\r\n~~~\r\n+ [ ] last")
    verify(t.selectedRange() == r)
    t.undoManager?.undo()
    verify(t.string == source)
    t.cursor(0)
    d.toggleReader(nil)
    let reader = d.reader!
    let deadline = Date().addingTimeInterval(3)
    while !reader.printable && Date() < deadline { RunLoop.main.run(until:Date().addingTimeInterval(0.03)) }
    verify(reader.printable)
    let v = reader.text
    let lm = v.layoutManager!, tc = v.textContainer!
    lm.ensureLayout(for:tc)
    let rect = lm.boundingRect(forGlyphRange:NSRange(location:0,length:1),in:tc)
    let p = NSPoint(x:rect.midX+v.textContainerOrigin.x,y:rect.midY+v.textContainerOrigin.y)
    verify(!reader.clickTask(NSPoint(x:p.x+100,y:p.y)))
    let e = NSEvent.mouseEvent(with:.leftMouseDown,location:v.convert(p,to:nil),modifierFlags:[],timestamp:0,windowNumber:t.window!.windowNumber,context:nil,eventNumber:1,clickCount:1,pressure:1)!
    v.mouseDown(with:e)
    verify(t.string.hasPrefix("- [x] 中文🙂") && t.selectedRange().location == 0)
    verify(!reader.clickTask(p))
    t.undoManager?.undo()
    verify(t.string == source)
    print("PASS MARKDOWN TASKS click, stale guard, multi-row, CRLF, fenced example, selection and undo")
}

func testLists() {
    let d = Note()
    d.makeWindowControllers()
    defer { d.close() }
    d.language = .markdown
    let t = d.editor!
    func load(_ s:String) {
        t.string = s; t.cursor(t.backing.length); t.undoManager?.removeAllActions()
    }
    t.ending = .crlf
    load("  - [x] 中文🙂")
    t.insertNewline(nil)
    verify(t.string == "  - [x] 中文🙂\r\n  - [ ] ")
    RunLoop.main.run(until:Date().addingTimeInterval(0.05)) // separate hardware events
    t.insertNewline(nil)
    verify(t.string == "  - [x] 中文🙂\r\n")
    t.undoManager?.undo()
    verify(t.string.hasSuffix("  - [ ] "))
    d.toggleMarkdownTasks(nil)
    verify(t.string.hasSuffix("  - [x] "))
    load("009) item")
    t.insertNewline(nil)
    verify(t.string.hasSuffix("\r\n010) "))
    load("~~~\r\n- sample")
    t.insertNewline(nil)
    verify(t.string.hasSuffix("sample\r\n"))
    d.switchMode(1)
    load("4. item")
    t.cursor(0)
    t.normal("o")
    verify(t.vim.insert && t.string == "4. item\r\n5. ")
    print("PASS LIST nested tasks, exit, undo, CRLF, numbering, Vim o, fenced code")
}
