import Cocoa

func testRectangle() throws {
    let d = Note()
    d.makeWindowControllers()
    defer { d.close() }
    let t = d.editor!
    let sample = "ab12Z\r\nx\r\nab🙂中Z\nabe\u{301}4Z"
    func reset() {
        t.endMulti()
        t.string = sample
        t.cursor(0)
        t.undoManager?.removeAllActions()
    }
    reset()
    let end = t.backing.length-1
    t.setSelectedRange(t.span(2,end))
    t.rectangularSelection(nil)
    verify(t.columnMode && t.multi.map { t.backing.substring(with:$0) } == ["12","","🙂中","e\u{301}4"])
    t.deleteBackward(nil)
    verify(t.string == "abZ\r\nx\r\nabZ\nabZ")
    t.undoManager?.undo()
    verify(t.string == sample && !t.columnMode)
    reset()
    t.selectRectangle(from:end,to:2)
    t.pasteColumn("too\nfew")
    verify(t.string == sample)
    t.pasteColumn("A\r\nB\r\nC\r\nD\r\n")
    verify(t.string == "abAZ\r\nxB\r\nabCZ\nabDZ" && t.columnMode)
    t.undoManager?.undo()
    verify(t.string == sample)
    t.string = "a\n\nb"
    t.selectRectangle(from:1,to:4)
    t.deleteForward(nil)
    verify(t.string == "a\n\nb")
    t.insertText("!",replacementRange:NSRange(location:NSNotFound,length:0))
    verify(t.string == "a!\n!\nb!")
    t.endMulti()
    t.string = "    AA\n\tBB\n    CC"
    t.indentation.width = 4
    let ranges = t.rectangle(from:4,to:t.backing.length)!
    verify(ranges.map { t.backing.substring(with:$0) } == ["AA","BB","CC"])
    t.string = String(repeating:"x\n",count:4096)
    verify(t.rectangle(from:0,to:t.backing.length) == nil)
    t.string = "let  alpha = 100\nlet  bravo = 200\nlet  delta = 300\nlet  gamma = 400"
    d.language = .swift
    t.selectRectangle(from:5,to:t.backing.range(of:"gamma").location+5)
    d.paint()
    verify(t.multi.count == 4)
    if let path = ProcessInfo.processInfo.environment["SN_RECT"] {
        let root = t.window!.contentView!
        root.layoutSubtreeIfNeeded()
        let crop = NSRect(x:0,y:root.bounds.height-140,width:460,height:140)
        let rep = root.bitmapImageRepForCachingDisplay(in:crop)!
        root.cacheDisplay(in:crop,to:rep)
        try rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:path))
    }
    print("PASS RECTANGLE selection, reverse paste, row mismatch, short lines, tabs, CRLF, emoji, combining marks, undo, 4096 limit")
}
