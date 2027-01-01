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
        verify(t.string.utf8.elementsEqual(expected.utf8))
        if input != expected {
            t.undoManager?.undo()
            verify(t.string.utf8.elementsEqual(input.utf8))
        } else { verify(t.undoManager?.canUndo != true) }
    }
    let lines = "one\ntwo\nthree\nfour\nfive"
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
