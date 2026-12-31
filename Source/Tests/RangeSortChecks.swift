import Cocoa

func testRangeSort() {
    let d = Note()
    docs.addDocument(d)
    d.makeWindowControllers()
    defer { d.close() }
    let t = d.editor!
    t.mode = 1
    func check(_ input:String,_ command:String,_ expected:String,_ selection:NSRange = NSRange(location:0,length:0)) {
        t.string = input
        t.undoManager?.removeAllActions()
        t.setSelectedRange(selection)
        t.executePrompt(command,vim:true,doc:d)
        verify(t.string.utf8.elementsEqual(expected.utf8))
        if input != expected {
            t.undoManager?.undo()
            verify(t.string.utf8.elementsEqual(input.utf8))
        } else { verify(t.undoManager?.canUndo != true) }
    }
    check("首🍏\r\n10\n2\r\n尾",":2,3sort n","首🍏\r\n2\n10\r\n尾")
    check("z\r\na\nA\na\r\nb",":%sort iu","a\r\nb\nz")
    check("x\nx\na",":sort u","a\nx")
    check("a\nb\nb\n",":%sort! u","b\na\n")
    check("x\n2\n10\n10",":.,$sort! nu","x\n10\n2",NSRange(location:2,length:0))
    check("x\nc\nb\na",":'<,'>sort","x\nb\nc\na",NSRange(location:2,length:4))
    check("z\na\nb",":%sort","a\nb\nz",NSRange(location:0,length:2))
    for bad in [":0,2sort",":3,1sort",":1,8sort",":sort nf",":sort x",":'<,'>sort"] {
        check("z\na\nb",bad,"z\na\nb")
    }
    let big = String(repeating:"b\na\n",count:25000)
    verify(RowTools.apply(.asc,to:big,unique:true) == "a\nb\n")
    print("PASS RANGE SORT addresses, visual, percent, unique, 50000 rows, mixed endings, EOF, invalid and undo")
}
