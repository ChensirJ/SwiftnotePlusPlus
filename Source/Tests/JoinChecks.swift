import Cocoa

func testJoinCommands() {
    let d = Note()
    docs.addDocument(d)
    d.makeWindowControllers()
    defer { d.close() }
    let t = d.editor!
    d.switchMode(1)
    func check(_ input:String,_ keys:String,_ expected:String,start:Int = 0) {
        t.string = input
        t.vim.reset()
        t.cursor(start)
        t.undoManager?.removeAllActions()
        for key in keys { t.normal(String(key)) }
        verify(t.string.utf8.elementsEqual(expected.utf8))
        if input != expected {
            verify(t.vim.anchor == nil && t.vim.pending.isEmpty)
            t.undoManager?.undo()
            verify(t.string.utf8.elementsEqual(input.utf8))
        } else { verify(t.undoManager?.canUndo != true) }
    }
    check("a\r\n  b\nc\r\n","3gJ","a  bc\r\n")
    check("a\nb\nc\nd","VjjJ","a b c\nd")
    check("a\nb\nc\nd","VkkgJ","abc\nd",start:4)
    check("🙂\n\t字\n尾","vjgJ","🙂\t字\n尾")
    check("abc\r\n","J","abc\r\n")
    check("abc\n","gJ","abc\n")
    check("a\r\nb\n","9J","a b\n")
    check("a\n\u{301}x","gJ","a\u{301}x")
    d.switchMode(0)
    t.string = "a\nb\nc\nd"
    t.setSelectedRange(NSRange(location:0,length:6))
    t.joinRaw(nil)
    verify(t.string == "abc\nd")
    verify(edit.items.contains { $0.action == #selector(Editor.joinRaw(_:)) })
    print("PASS JOIN Vim J/gJ, count, reversed Visual, combining mark, CRLF, final terminator, menu and undo")
}
