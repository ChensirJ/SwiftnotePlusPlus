import Cocoa

func testEmacsArguments() throws {
    let doc = Note()
    doc.makeWindowControllers()
    defer { doc.close() }
    doc.switchMode(2)
    let t = doc.editor!
    func key(_ k:String,_ flags:NSEvent.ModifierFlags = .control) {
        let event = NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:flags,timestamp:0,
            windowNumber:t.window!.windowNumber,context:nil,characters:k,charactersIgnoringModifiers:k,isARepeat:false,keyCode:0)!
        t.keyDown(with:event)
    }
    let source = "🙂中\r\nabc\r\nxyz\r\nend"
    t.string = source; t.cursor(0)
    key("u"); key("3",[]); key("n")
    verify(t.selectedRange().location == t.backing.range(of:"end").location)
    key("-",.option); key("3",[]); key("n")
    verify(t.selectedRange().location == 0)
    key(" "); key("u"); key("f")
    verify(t.backing.substring(with:t.selectedRange()) == "🙂中\r\na")
    key("g")
    t.cursor(0)
    key("u"); key("u")
    verify(t.emacs.argument.value == 16)
    key("g")
    verify(!t.emacs.argument.active)
    t.undoManager?.removeAllActions()
    key("2",.option); key("d")
    verify(t.string == "\r\nabc\r\nxyz\r\nend")
    t.undoManager?.undo()
    verify(t.string == source)
    t.cursor(0)
    key("u"); key("2",[]); key("k")
    verify(t.string == "xyz\r\nend" && t.emacs.ring.first == "🙂中\r\nabc\r\n")
    key("y")
    verify(t.string == source)
    t.string = "one two three four"; t.cursor(0)
    t.beginTape("numeric")
    key("u"); key("3",[]); key("f",.option)
    t.finishTape()
    verify(t.selectedRange().location == 13)
    t.cursor(0)
    let saved = try MacroFile(t.tape.slots["numeric"]!)
    t.tape.slots["parsed"] = try saved.recording()
    t.replay("parsed",count:1)
    verify(t.selectedRange().location == 13 && !t.tape.error && !t.emacs.argument.active)
    key("0",.option); key("d")
    verify(t.string == "one two three four")
    print("PASS EMACS ARGUMENT C-u, Meta digits, negative, zero, mark, emoji, CRLF, kill/yank, undo, macro round trip")
}
