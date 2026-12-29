import Cocoa

func testRowTools() throws {
    let examples:[(RowAction,String,String)] = [
        (.asc,"b\r\na\rc\n","a\r\nb\rc\n"),
        (.desc,"1\n3\n2","3\n2\n1"),
        (.natural,"a10\na2\na1","a1\na2\na10"),
        (.naturalDesc,"a1\na2\na10","a10\na2\na1"),
        (.folded,"z\na\nA","a\nA\nz"),
        (.foldedDesc,"A\na\nz","z\nA\na"),
        (.short,"abc\n🙂\n中国","🙂\n中国\nabc"),
        (.long,"🙂\n中国\nabc","abc\n中国\n🙂"),
        (.reverse,"a\u{2028}b\u{85}c\r","c\u{2028}b\u{85}a\r"),
        (.unique,"a\nb\na\né\ne\u{301}","a\nb\né\ne\u{301}"),
        (.adjacent,"x\r\nx\r\ny\r\nx","x\r\ny\r\nx"),
        (.empty,"\n\t\nhi\n\n","\t\nhi\n"),
        (.blank,"\r\n\t \r\nhi\r\n","hi\r\n"),
        (.left,"\t x  \n   ","x  \n"),(.right," x \t\r\n"," x\r\n"),
        (.both," x\t \n  中文  ","x\n中文")]
    for (action,source,expect) in examples {
        let output = RowTools.apply(action,to:source)!
        verify(output.utf8.elementsEqual(expect.utf8))
    }
    for n in 1...50 {
        let records = (1...n).map { ["","🙂","a","a10","a2","中文","é","e\u{301}"][($0*17+n)%8] }
        let input = records.joined(separator:"\r\n")+"\r\n"
        let expected = records.sorted { $0.utf8.lexicographicallyPrecedes($1.utf8) }.joined(separator:"\r\n")+"\r\n"
        verify(RowTools.apply(.asc,to:input)!.utf8.elementsEqual(expected.utf8))
    }
    let d = Note()
    d.makeWindowControllers()
    defer { d.close() }
    let t = d.editor!
    let original = "top\r\nz\r\na\r\nlast"
    t.string = original
    t.setSelectedRange(NSRange(location:5,length:6))
    t.runRows(.asc)
    verify(t.string == "top\r\na\r\nz\r\nlast")
    t.undoManager?.undo()
    verify(t.string == original)
    t.string = "  let x = 1\n\tfoo()\n"
    t.selectAll(nil)
    t.toggleLineComment(nil)
    verify(t.string == "  // let x = 1\n\t// foo()\n")
    t.toggleLineComment(nil)
    verify(t.string == "  let x = 1\n\tfoo()\n")
    t.cursor(2)
    d.switchMode(1)
    for c in "gcc" { t.normal(String(c)) }
    verify(t.string == "  // let x = 1\n\tfoo()\n")
    d.switchMode(2)
    _ = t.emacsKey(";",mods:.option,code:41)
    verify(t.string == "  let x = 1\n\tfoo()\n")
    d.switchMode(0)
    let big = String(repeating:"item03\nitem01\nitem02\n",count:10000)
    t.string = big
    t.cursor(0)
    func wait() {
        let stop = Date().addingTimeInterval(6)
        while t.transforming && Date() < stop { RunLoop.main.run(until:Date().addingTimeInterval(0.01)) }
        verify(!t.transforming)
    }
    t.runRows(.asc)
    verify(t.transforming)
    t.insertText("!",replacementRange:t.selectedRange())
    wait()
    verify(t.string == "!"+big)
    t.string = big
    t.cursor(0)
    t.runRows(.unique)
    wait()
    verify(t.string == "item03\nitem01\nitem02\n")
    let sample = String(repeating:big,count:4)
    let start = DispatchTime.now().uptimeNanoseconds
    let sorted = RowTools.apply(.asc,to:sample)!
    let duration = Double(DispatchTime.now().uptimeNanoseconds-start)/1e6
    verify(sorted == ["item01\n","item02\n","item03\n"].map { String(repeating:$0,count:40000) }.joined())
    print("PASS ROWTOOLS 16 actions, CRLF selection, undo, comments macOS/Vim/Emacs, stale async edit, 120k lines sort ms",duration)
}
