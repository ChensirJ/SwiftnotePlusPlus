import Cocoa

func testTranspose() throws {
    let doc = Note()
    doc.makeWindowControllers()
    defer { doc.close() }
    doc.switchMode(2)
    let t = doc.editor!
    func load(_ source:String,_ point:Int) {
        t.string = source
        t.cursor(point)
        t.undoManager?.removeAllActions()
    }
    func key(_ k:String,_ flags:NSEvent.ModifierFlags) {
        let e = NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:flags,timestamp:0,
          windowNumber:t.window!.windowNumber,context:nil,characters:k,charactersIgnoringModifiers:k,isARepeat:false,keyCode:0)!
        t.keyDown(with:e)
    }
    let input = "Cafe\u{301} →🙂 中文!"
    load(input,5)
    key("t",.option)
    verify(t.string.utf8.elementsEqual("中文 →🙂 Cafe\u{301}!".utf8) && t.selectedRange().location == t.backing.length-1)
    t.undoManager?.undo()
    verify(t.string.utf8.elementsEqual(input.utf8))
    load("one two",7)
    key("t",.option)
    verify(t.string == "two one")
    load("A🙂\r\n第二行\nthird",6)
    key("x",.control)
    key("t",.control)
    verify(t.string == "第二行\r\nA🙂\nthird" && t.selectedRange().location == 9)
    t.undoManager?.undo()
    verify(t.string == "A🙂\r\n第二行\nthird")
    load("hello  \r\n\tworld",11)
    key("^",[.option,.shift])
    verify(t.string == "hello world")
    load("call(\n  x)",9)
    key("^",[.option,.shift])
    verify(t.string == "call(x)")
    let file = try MacroFile(.init(mode:2,steps:[.emacs("t",.option,17)]))
    load("one two",3)
    try t.installMacro(file)
    t.playRecording(nil)
    verify(t.string == "two one")
    doc.switchMode(1)
    load("TITLE\nNEXT",0)
    let vim = try MacroFile(.init(mode:1,steps:"guu".map { .vim(String($0)) }))
    try t.installMacro(vim)
    t.playRecording(nil)
    verify(t.string == "title\nNEXT")
    t.undoManager?.undo()
    verify(t.string == "TITLE\nNEXT")
    print("PASS TRANSPOSE Emacs M-t, C-x C-t, M-^, decomposed Unicode, mixed endings, undo, M-t and Vim guu replay")
}
