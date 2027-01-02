import Cocoa

func testExLines() {
    let d = Note()
    d.makeWindowControllers()
    defer { d.close() }
    d.switchMode(1)
    let t = d.editor!
    func run(_ input:String,_ cmd:String,_ expected:String,_ selection:NSRange = NSRange(location:0,length:0)) {
        t.vim.reset()
        t.string = input
        t.setSelectedRange(selection)
        t.undoManager?.removeAllActions()
        t.executePrompt(cmd,vim:true,doc:d)
        let deadline = Date().addingTimeInterval(5)
        while t.transforming && Date() < deadline { RunLoop.main.run(until:Date().addingTimeInterval(0.01)) }
        verify(!t.transforming)
        if t.string != expected { print("EX mismatch",cmd,t.string.debugDescription,expected.debugDescription) }
        verify(t.string.utf8.elementsEqual(expected.utf8))
        if input != expected {
            t.undoManager?.undo()
            verify(t.string.utf8.elementsEqual(input.utf8))
        } else { verify(t.undoManager?.canUndo != true) }
    }
    let lines = "one\ntwo\nthree\nfour\nfive"
    let middle = NSRange(location:8,length:0)
    run(lines,":-1,+1d","one\nfive",middle)
    run(lines,":.+1,$-1y a",lines,middle)
    verify(t.vim.clip("a")?.text == "four\n")
    run("首🙂\r\nB\r\nC\r\n",":$-d","首🙂\r\nC\r\n")
    run("x\nc\nb\nz",":1+1,$-1sort","x\nb\nc\nz")
    run("x\nx\nx\nx\n",":+,$-1s/x/y/","x\ny\ny\nx\n")
    for command in [":-d",":$+1d",":3,1d",":1+999999999999999999999999d",":$+sort",":-s/o/x/"] {
        run(lines,command,lines)
    }
    print("PASS EX RELATIVE delete, yank, sort, substitute, CRLF, bounds and undo")
    run(lines,":2,3move $","one\nfour\nfive\ntwo\nthree")
    run(lines,":4,5m0","four\nfive\none\ntwo\nthree")
    run(lines,":m+","one\ntwo\nfour\nthree\nfive",middle)
    run(lines,":2,3copy 0","two\nthree\none\ntwo\nthree\nfour\nfive")
    run(lines,":$co1","one\nfive\ntwo\nthree\nfour\nfive")
    run(lines,":t.","one\ntwo\nthree\nthree\nfour\nfive",middle)
    run("a\r\n中🙂\r\nz\r\n",":'<,'>m0","中🙂\r\na\r\nz\r\n",NSRange(location:3,length:3))
    run("a\r\nb\nc",":1m$","b\nc\r\na")
    run("a\r\nb\nc",":1t$","a\r\nb\nc\r\na")
    run("a\r\n\r\nc",":2m0","\r\na\r\nc")
    for bad in [":2,4m3",":2,4m1",":2,4m4",":1copy 6",":1m$+",":3,2t0"] { run(lines,bad,lines) }
    verify(t.vim.clip("a")?.text == "four\n")
    print("PASS EX TRANSFER move/copy/t, visual, relative, register, blank line, mixed EOF, undo")
    run(lines,":2,3d","one\nfour\nfive")
    verify(t.vim.clip("1")?.text == "two\nthree\n")
    run(lines,":2y a 2",lines)
    verify(t.vim.clip("a")?.text == "two\nthree\n" && t.vim.clip("a")?.linewise == true)
    run(lines,":2,3d 2","one\ntwo\nfive")
    verify(t.vim.register?.text == "three\nfour\n")
    run(lines,":2delete _","one\nthree\nfour\nfive")
    verify(t.vim.register?.text == "three\nfour\n")
    run(lines,":%yank",lines)
    verify(t.vim.register?.text == lines)
    run(lines,":$d","one\ntwo\nthree\nfour")
    run("🙂\r\n中\r\n尾\r\n",":$delete","🙂\r\n中\r\n")
    run("🙂\r\n中\r\n尾",":'<,'>d","🙂\r\n尾",NSRange(location:4,length:3))
    run(lines,":.,$d","one",NSRange(location:4,length:0))
    run(lines,":%d","")
    for bad in [":3,2d",":0d",":8d",":1d 0",":'<,'>d",":999999999999999999999999d"] { run(lines,bad,lines) }
    print("PASS EX LINES delete/yank, counts, ranges, register isolation, CRLF, EOF, invalid input and undo")
}
