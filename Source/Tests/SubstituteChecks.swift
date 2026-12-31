import Cocoa

func testSubstitute() {
    let doc = Note()
    doc.makeWindowControllers()
    defer { doc.close() }
    doc.switchMode(1)
    let t = doc.editor!
    let sample = "a a\r\nA a🙂\r\n中文 a\r\n"
    func load() {
        t.string = sample; t.cursor(5)
        t.undoManager?.removeAllActions()
    }
    func waitForCompletion() {
        let deadline = Date().addingTimeInterval(6)
        while t.transforming && Date() < deadline { RunLoop.main.run(until:Date().addingTimeInterval(0.02)) }
        verify(!t.transforming)
    }
    func run(_ cmd:String) { t.executePrompt(cmd,vim:true,doc:doc); waitForCompletion() }
    load()
    run(":s/a/X/i")
    verify(t.string == "a a\r\nX a🙂\r\n中文 a\r\n")
    t.undoManager?.undo()
    verify(t.string == sample)
    run(":%s/a/&&/")
    verify(t.string == "aa a\r\nA aa🙂\r\n中文 aa\r\n")
    load()
    run(#":2,3s#(a)#<\1>#gi"#)
    verify(t.string == "a a\r\n<A> <a>🙂\r\n中文 <a>\r\n")
    load()
    t.setSelectedRange(NSRange(location:0,length:5))
    run(":'<,'>s/a/b/g")
    verify(t.string == "b b\r\nA a🙂\r\n中文 a\r\n")
    load()
    t.cursor(0)
    t.normal("V"); t.normal("j")
    verify(t.vim.anchor != nil)
    run("s/a/b/g")
    verify(t.string == "b b\r\nA b🙂\r\n中文 a\r\n" && t.vim.anchor == nil)
    load()
    run(":%s/a/b/gn")
    verify(t.string == sample && t.undoManager?.canUndo == false)
    run(":%s/[/X/g")
    verify(t.string == sample)
    run(":%s/^/→/")
    verify(t.string == "→a a\r\n→A a🙂\r\n→中文 a\r\n")
    load()
    t.executePrompt(":%s/a/X/g",vim:true,doc:doc)
    t.string = "changed"
    waitForCompletion()
    verify(t.string == "changed")
    let plan = Substitute(#"s/a\/b/\&-\r/"#,ending:"\r\n")!
    verify(plan.apply("a/b")?.0 == "&-\r\n")
    verify(Substitute(#"s/a/\2/g"#,ending:"\n") == nil)
    print("PASS SUBSTITUTE current, numeric, visual and whole ranges, first/global, count, groups, anchors, CRLF, undo, stale edit")
}
