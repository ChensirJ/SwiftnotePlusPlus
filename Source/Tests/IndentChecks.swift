import Cocoa

func testIndentation() throws {
    let d = Note()
    d.makeWindowControllers()
    defer { d.close() }
    let t = d.editor!
    func reset(_ text:String,_ cursor:Int) {
        t.string = text
        t.cursor(cursor)
        t.undoManager?.removeAllActions()
    }
    let choice = NSMenuItem()
    choice.tag = 2
    d.chooseIndent(choice)
    d.language = .swift
    reset("  if ok {}",9)
    t.ending = .crlf
    t.insertNewline(nil)
    verify(t.string == "  if ok {\r\n    \r\n  }" && t.selectedRange().location == 15)
    t.undoManager?.undo()
    verify(t.string == "  if ok {}")
    t.ending = .lf
    d.language = .python
    reset("  if True:",10)
    t.insertNewline(nil)
    verify(t.string == "  if True:\n    ")
    d.toggleIndent(nil)
    t.insertNewline(nil)
    verify(t.string.hasSuffix("    \n"))
    d.toggleIndent(nil)
    reset("🙂",2)
    t.insertTab(nil)
    verify(t.string == "🙂 ")
    reset("a\nb\nc",0)
    t.setSelectedRange(NSRange(location:0,length:4))
    t.insertTab(nil)
    verify(t.string == "  a\n  b\nc" && t.selectedRange().length == 8)
    t.insertBacktab(nil)
    verify(t.string == "a\nb\nc")
    reset("{}\n  []",1)
    t.setPoints([t.span(1,1),t.span(6,6)])
    t.insertNewline(nil)
    verify(t.string == "{\n  \n}\n  [\n    \n  ]")
    verify(t.multi.map(\.location) == [4,15])
    t.undoManager?.undo()
    verify(t.string == "{}\n  []")
    choice.tag = 0
    d.chooseIndent(choice)
    d.switchMode(1)
    reset("\tif x:",0)
    t.normal("o")
    verify(t.string == "\tif x:\n\t\t" && t.vim.insert)
    t.vim.reset()
    t.cursor(0)
    t.normal("O")
    verify(t.string.hasPrefix("\t\n\tif") && t.selectedRange().location == 1)
    d.switchMode(2)
    reset("\tfoo",4)
    t.insertNewline(nil)
    verify(t.string == "\tfoo\n\t")
    d.switchMode(0)
    d.language = .swift
    t.indentation = Indentation()
    let demo = """
    // Swiftnote++  ·  智能缩进
    import Foundation

    struct Notebook {
        let title: String
        var notes: [String] = []

        mutating func append(_ text: String) {}
    }
    """
    reset(demo,(demo as NSString).range(of:"{}").location+1)
    func stroke(_ key:String,_ code:UInt16) {
        let event = NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:[],timestamp:0,
            windowNumber:t.window!.windowNumber,context:nil,characters:key,charactersIgnoringModifiers:key,
            isARepeat:false,keyCode:code)!
        t.keyDown(with:event)
    }
    stroke("\r",36)
    verify(t.string.contains("{\n        \n    }"))
    t.insertText("guard !text.isEmpty else { return }",replacementRange:t.selectedRange())
    stroke("\r",36)
    t.insertText("notes.append(text)",replacementRange:t.selectedRange())
    verify(t.string.contains("\n        notes.append(text)\n    }"))
    d.update()
    d.paint()
    if let path = ProcessInfo.processInfo.environment["SWIFTNOTE_TEST_PREVIEW"],let root = t.window?.contentView {
        root.layoutSubtreeIfNeeded()
        let crop = NSRect(x:0,y:root.bounds.height-285,width:720,height:285)
        let rep = root.bitmapImageRepForCachingDisplay(in:crop)!
        root.cacheDisplay(in:crop,to:rep)
        try rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:path),options:.withoutOverwriting)
    }
    print("PASS INDENT paired CRLF + undo, Python, toggle, emoji tab stop, selected rows, multi-carets, Vim o/O, Emacs, session")
}
