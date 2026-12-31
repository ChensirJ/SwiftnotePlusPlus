import Cocoa

func testVimMarks() {
    let d = Note()
    d.makeWindowControllers()
    defer { d.close() }
    d.switchMode(1)
    let t = d.editor!
    let source = "one\r\n  中文🙂 end\r\nthree"
    t.string = source
    func keys(_ command:String) {
        for c in command { t.normal(String(c)) }
    }
    let emoji = t.backing.range(of:"🙂").location
    let tail = t.backing.range(of:"three").location
    t.cursor(emoji)
    keys("ma")
    t.cursor(tail)
    keys("'a")
    verify(t.selectedRange().location == 7)
    keys("``")
    verify(t.selectedRange().location == tail)
    keys("`a")
    verify(t.selectedRange().location == emoji)
    t.undoManager?.removeAllActions()
    t.replace(NSRange(location:0,length:0),with:"🌱")
    keys("`a")
    verify(t.selectedRange().location == emoji+2)
    t.undoManager?.undo()
    t.cursor(0)
    keys("`a")
    verify(t.selectedRange().location == emoji)
    t.cursor(0)
    keys("v`a")
    verify(t.backing.substring(with:t.selectedRange()) == "one\r\n  中文🙂")
    t.vim.reset()
    t.cursor(0)
    keys("y'a")
    verify(t.string == source)
    t.undoManager?.removeAllActions()
    keys("d`a")
    verify(t.string == "🙂 end\r\nthree" && t.vim.marks["a"] == 0)
    t.undoManager?.undo()
    t.cursor(0)
    keys("d'a")
    verify(t.string == "three" && t.vim.marks["a"] == nil)
    t.cursor(0)
    keys("mqmu")
    t.executePrompt(":delmarks q",vim:true,doc:d)
    verify(t.vim.marks["q"] == nil && t.vim.marks["u"] == 0)
    t.executePrompt(":delmarks!",vim:true,doc:d)
    verify(t.vim.marks.isEmpty)
    print("PASS VIM MARKS exact/line jumps, return, CRLF, emoji, edit tracking, undo, visual, operators and removal")
}
