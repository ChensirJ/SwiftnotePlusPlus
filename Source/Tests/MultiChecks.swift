import Cocoa

func testMulti() throws {
    let d = Note()
    d.makeWindowControllers()
    defer { d.close() }
    let t = d.editor!
    let original = "book🙂\r\nbook\r\n书 book!"
    t.string = original
    t.setSelectedRange(NSRange(location:0,length:4))
    let item = NSMenuItem()
    t.selectOccurrences(item)
    verify(t.multi.count == 2)
    t.selectOccurrences(item)
    verify(t.multi.map(\.location) == [0,8,16])
    t.fewerCursors(nil)
    verify(t.multi.count == 2)
    item.tag = 1
    t.selectOccurrences(item)
    verify(t.multi.count == 3)
    t.undoManager?.removeAllActions()
    func insert(_ value:String) { t.insertText(value,replacementRange:NSRange(location:NSNotFound,length:0)) }
    insert("本")
    verify(t.string == "本🙂\r\n本\r\n书 本!")
    verify(t.multi.map(\.location) == [1,6,11])
    RunLoop.main.run(until:Date().addingTimeInterval(0.05))
    verify(d.isDocumentEdited)
    if let root = t.window?.contentView,let rep = root.bitmapImageRepForCachingDisplay(in:root.bounds) {
        root.cacheDisplay(in:root.bounds,to:rep)
    }
    t.undoManager?.undo()
    verify(t.string == original && t.multi.isEmpty)
    t.setSelectedRange(NSRange(location:0,length:4))
    t.selectOccurrences(item)
    insert("本")
    insert("🙂")
    verify(t.string == "本🙂🙂\r\n本🙂\r\n书 本🙂!")
    t.deleteBackward(nil)
    verify(t.string == "本🙂\r\n本\r\n书 本!")
    t.ending = .crlf
    t.insertNewline(nil)
    verify(t.string == "本\r\n🙂\r\n本\r\n\r\n书 本\r\n!")
    t.deleteBackward(nil)
    verify(t.string == "本🙂\r\n本\r\n书 本!")
    t.endMulti()
    t.string = "a\nb\nc"
    t.cursor(0)
    item.tag = 0
    t.addCursor(item)
    t.addCursor(item)
    verify(t.multi.map(\.location) == [0,2,4])
    let stroke = NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:[],timestamp:0,
        windowNumber:t.window!.windowNumber,context:nil,characters:"x",charactersIgnoringModifiers:"x",isARepeat:false,keyCode:7)!
    t.keyDown(with:stroke)
    verify(t.string == "xa\nxb\nxc")
    t.multiMove(123)
    t.deleteForward(nil)
    verify(t.string == "a\nb\nc")
    t.mode = 1
    verify(t.multi.isEmpty)
    print("PASS multi-cursor: next/all/undo selection, 3-way input, Unicode backspace, CRLF, one undo, vertical insertion, delete, mode exit")
}
