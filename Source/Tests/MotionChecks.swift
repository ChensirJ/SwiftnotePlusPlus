import Cocoa

func testVimMotions() {
    let d = Note()
    docs.addDocument(d)
    d.makeWindowControllers()
    defer { d.close() }
    d.switchMode(1)
    let t = d.editor!
    func run(_ input:String,_ start:Int,_ keys:String) {
        t.string = input
        t.vim.reset()
        t.cursor(start)
        t.undoManager?.removeAllActions()
        for key in keys { t.normal(String(key)) }
    }
    func move(_ input:String,_ start:Int,_ keys:String,_ target:Int) {
        run(input,start,keys)
        verify(t.selectedRange() == NSRange(location:target,length:0))
        verify(t.string == input)
    }
    let words = "a b.cde  xy"
    move(words,6,"ge",3)
    move("abc",0,"dge",0)
    move("abc",0,"dgE",0)
    move("a b",2,"2dge",0)
    move(words,6,"gE",0)
    move(words,10,"2ge",3)
    move("🙂\r\n中",4,"ge",0)
    move("a e\u{301}  ",0,"g_",2)
    move("",0,"g_",0)
    let lines = "a\r\n  b\r\n\t尾  "
    move(lines,0,"2+",9)
    move(lines,9,"-",5)
    move(lines,0,"2_",5)
    move(lines,0,"3g_",9)
    run(words,6,"vge")
    verify(t.selectedRange() == NSRange(location:3,length:4))
    func edit(_ input:String,_ start:Int,_ keys:String,_ expected:String) {
        run(input,start,keys)
        verify(t.string.utf8.elementsEqual(expected.utf8))
        t.undoManager?.undo()
        verify(t.string.utf8.elementsEqual(input.utf8))
    }
    edit(words,6,"dge","a b  xy")
    edit("a 🙂  \r\nb",0,"dg_","  \r\nb")
    edit(lines,0,"d+","\t尾  ")
    edit(lines,5,"d-","\t尾  ")
    edit(lines,0,"2d_","\t尾  ")
    print("PASS VIM MOTIONS ge gE g_ + - _ counts, visual, operators, CRLF, Unicode and undo")
}
