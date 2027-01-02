import Cocoa

func testNamedCommands(_ d:Note) {
    let t = d.editor!
    func settle() { RunLoop.main.run(until:Date().addingTimeInterval(0.5)) }
    t.mode = 2
    t.string = "ab🍎文 cd"
    t.setSelectedRange(NSRange(location:0,length:5))
    let event = NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:.option,timestamp:0,
        windowNumber:t.window!.windowNumber,context:nil,characters:"≈",charactersIgnoringModifiers:"x",
        isARepeat:false,keyCode:7)!
    t.keyDown(with:event)
    settle()
    guard let s = d.switcher else { verify(false); return }
    let names = s.hits.compactMap { $0.alias }
    verify(Set(names).count == names.count)
    verify(names.contains("shuffle-lines"))
    verify(names.contains("sort-lines") && names.contains("base64-encode-region"))
    s.search.stringValue = "UPCASE-region"
    s.filter()
    verify(s.hits.count == 1 && s.hits.first?.alias == "upcase-region")
    s.choose()
    settle()
    verify(d.switcher == nil && t.string == "AB🍎文 cd")
    t.undoManager?.undo()
    verify(t.string == "ab🍎文 cd")
    t.mode = 1
    t.cursor(0)
    t.executePrompt(":Commands",vim:true,doc:d)
    settle()
    guard let v = d.switcher else { verify(false); return }
    v.search.stringValue = "sort-lines"
    v.filter()
    verify(v.hits.first?.alias == "sort-lines")
    v.cancel()
    settle()
    verify(t.string == "ab🍎文 cd" && d.switcher == nil)
    print("PASS NAMED Emacs M-x, aliases",names.count,"Unicode region, undo, Vim :Commands, cancel")
}
