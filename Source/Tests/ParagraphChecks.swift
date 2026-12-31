import Cocoa

func testParagraphs() throws {
    let doc = Note()
    doc.makeWindowControllers()
    defer { doc.close() }
    let t = doc.editor!
    let one = "甲🙂\r\nline two\r\n", gap = " \t\r\n\r\n", two = "中间\n", tail = "end"
    let text = one + gap + two + "\n" + tail
    let middle = (one + gap).utf16.count
    func reset(_ p:Int) {
        t.emacs.cancel(); t.vim.reset()
        t.string = text; t.cursor(p)
        t.undoManager?.removeAllActions()
    }
    func send(_ k:String,_ flags:NSEvent.ModifierFlags = []) {
        let e = NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:flags,timestamp:0,
          windowNumber:t.window!.windowNumber,context:nil,characters:k,charactersIgnoringModifiers:k,isARepeat:false,keyCode:0)!
        t.keyDown(with:e)
    }
    doc.switchMode(1)
    reset(1)
    send("}",.shift)
    verify(t.selectedRange().location == one.utf16.count)
    send("{",.shift)
    verify(t.selectedRange().location == 0)
    reset(3)
    for k in "vip" { send(String(k)) }
    verify(t.vim.linewise && t.backing.substring(with:t.selectedRange()) == one)
    reset(1)
    for k in "dap" { send(String(k)) }
    verify(t.string == two + "\n" + tail)
    t.undoManager?.undo()
    verify(t.string == text)
    reset(1)
    for k in "2dip" { send(String(k)) }
    verify(t.string == "\n" + tail)
    reset(middle)
    for k in "cip" { send(String(k)) }
    verify(t.vim.insert && t.selectedRange().location == middle)
    doc.switchMode(2)
    reset(1)
    send("}",[.option,.shift])
    verify(t.selectedRange().location == one.utf16.count)
    send("h",.option)
    verify(t.backing.substring(with:t.selectedRange()) == two)
    send("h",.option)
    verify(t.backing.substring(with:t.selectedRange()) == two + "\n" + tail)
    send("g",.control)
    verify(t.selectedRange().location == middle && t.emacs.mark == nil)
    send("{",[.option,.shift])
    verify(t.selectedRange().location == 0)
    let tape = MacroTape.Recording(mode:2,steps:["{","}","h"].map { .emacs($0,.option,0) })
    let restored = try MacroFile(tape).recording()
    verify(restored.steps.count == 3)
    t.string = " \n\t"
    verify(t.paragraphBoundary(0,backward:false,count:10) == 3)
    t.string = ""
    verify(t.paragraphObject(0,around:true,count:1) == nil)
    print("PASS PARAGRAPHS Vim motions, vip/dap/2dip/cip, undo, CRLF, emoji, Emacs mark extension, cancel and macros")
}
