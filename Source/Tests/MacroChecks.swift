import Cocoa

func testMacros() throws {
    let d = Note()
    d.makeWindowControllers()
    defer { d.close() }
    let t = d.editor!
    func key(_ s:String,_ flags:NSEvent.ModifierFlags = [],_ code:UInt16 = 0) {
        let e = NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:flags,timestamp:0,
            windowNumber:t.window!.windowNumber,context:nil,characters:s,charactersIgnoringModifiers:s,isARepeat:false,keyCode:code)!
        t.keyDown(with:e)
    }
    func keys(_ s:String) { for c in s { key(String(c)) } }
    func sync() { RunLoop.main.run(until:Date().addingTimeInterval(0.03)) }
    func setup(_ mode:Int,_ text:String) {
        d.switchMode(mode)
        t.string = text; t.cursor(0); sync(); t.undoManager?.removeAllActions()
    }
    setup(0,"one\r\ntwo")
    t.switchRecording(nil)
    key("x",[],7)
    key("y",[],16)
    verify(t.tape.recording != nil && t.tape.draft.count == 2)
    t.switchRecording(nil)
    verify(t.string == "xyone\r\ntwo")
    sync()
    t.cursor(t.backing.range(of:"two").location)
    t.replay(t.tape.last,count:3)
    sync()
    verify(t.string == "xyone\r\nxyxyxytwo")
    t.undoManager?.undo()
    verify(t.string == "xyone\r\ntwo")
    t.undoManager?.redo()
    verify(t.string == "xyone\r\nxyxyxytwo")
    setup(0,"abc\r\ndef")
    t.ending = .crlf
    t.beginTape("•")
    key("\u{f703}",[],124)
    key("\u{7f}",[],51)
    key("\r",[],36)
    t.finishTape()
    verify(t.string == "\r\nbc\r\ndef")
    t.cursor(t.backing.range(of:"def").location)
    t.playRecording(nil)
    verify(t.string == "\r\nbc\r\n\r\nef")
    setup(1,"🙂A\r\nβB\r\n中C")
    keys("qaxjq")
    verify(t.string == "A\r\nβB\r\n中C" && t.tape.last == "a")
    sync()
    keys("2@a")
    sync()
    verify(t.string == "A\r\nB\r\nC")
    t.undoManager?.undo()
    verify(t.string == "A\r\nβB\r\n中C")
    setup(1,"one\ntwo\nthree")
    keys("qbI")
    key("x",[],7)
    key("\u{1b}",[],53)
    keys("j0q")
    verify(t.tape.last == "b")
    keys("@b@@")
    verify(t.string == "xone\nxtwo\nxthree")
    setup(2,"ab\ncd")
    key("x",.control); key("(")
    key("e",.control); key("!",.shift,18); key("n",.control)
    key("x",.control); key(")")
    verify(t.tape.recording == nil && t.string == "ab!\ncd")
    key("x",.control); key("e")
    verify(t.string == "ab!\ncd!")
    setup(0,"abc")
    t.beginTape("•")
    t.insertText("not keyboard",replacementRange:t.selectedRange())
    verify(t.tape.draft.isEmpty)
    d.switchMode(1)
    verify(t.tape.recording == nil)
    t.discardMacros(nil)
    verify(t.tape.slots.isEmpty)
    print("PASS MACRO native input x3 grouped undo/redo, Vim qa 2@a @b @@ Unicode CRLF, Emacs C-x ( ) e, non-keyboard excluded, clear")
}
