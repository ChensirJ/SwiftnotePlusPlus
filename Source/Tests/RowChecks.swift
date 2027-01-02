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
    let bracketItem = format.items.first { $0.action == #selector(Note.toggleBrackets(_:)) }!
    verify(!t.autoBrackets)
    d.toggleBrackets(bracketItem)
    func type(_ key:String,_ code:UInt16 = 33) {
        let event = NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:[],timestamp:0,
            windowNumber:t.window!.windowNumber,context:nil,characters:key,charactersIgnoringModifiers:key,
            isARepeat:false,keyCode:code)!
        t.keyDown(with:event)
    }
    t.string = ")"
    t.cursor(0)
    type("("); type("[")
    verify(t.string == "([]))" && t.selectedRange().location == 2)
    t.insertText("🙂",replacementRange:t.selectedRange())
    type("]"); type(")")
    verify(t.string == "([🙂]))" && t.selectedRange().location == 6 && t.typedPairs.isEmpty)
    type("{"); type("\u{7f}",51)
    verify(t.string == "([🙂]))" && t.typedPairs.isEmpty)
    t.setSelectedRange(NSRange(location:2,length:2))
    t.undoManager?.removeAllActions()
    type("{")
    verify(t.string == "([{🙂}]))" && t.selectedRange() == NSRange(location:3,length:2))
    t.undoManager?.undo()
    verify(t.string == "([🙂]))" && t.typedPairs.isEmpty)
    t.string = ""
    t.cursor(0)
    t.insertText("[",replacementRange:t.selectedRange())
    verify(t.string == "[" && t.typedPairs.isEmpty)
    type("[")
    d.toggleBrackets(bracketItem)
    verify(t.string == "[[]" && !t.autoBrackets && t.typedPairs.isEmpty)
    print("PASS AUTO BRACKETS nested, UTF16, wrap, backspace, undo, literal insertion and toggle")
    let shuffledItem = format.items.first { $0.action == #selector(Editor.processRows(_:)) &&
        RowAction.allCases[$0.tag] == .shuffle }!
    verify(shuffledItem.title == ui("随机打乱行序","Shuffle Lines"))
    let bodies = ["A","中","🙂","A","e\u{301}","é","","9","尾","Z"]
    let endings = ["\r\n","\n","\u{2028}","\u{85}","\u{2029}","\r\n","\n","\n","\r\n","\n"]
    let block = zip(bodies,endings).map { $0 + $1 }.joined()
    let fixture = "TOP\n" + block + "BOTTOM"
    t.string = fixture
    t.setSelectedRange(NSRange(location:4,length:block.utf16.count))
    t.undoManager?.removeAllActions()
    t.processRows(shuffledItem)
    let shuffled = t.string as NSString
    verify(shuffled.hasPrefix("TOP\n") && shuffled.hasSuffix("BOTTOM"))
    var pos = 4, seen = [[UInt8]]()
    for ending in endings {
        let line = t.row(at:pos)
        seen.append(Array(shuffled.substring(with:line.body).utf8))
        verify(shuffled.substring(with:NSRange(location:line.content,length:line.end-line.content)) == ending)
        pos = line.end
    }
    verify(pos == 4 + block.utf16.count)
    verify(seen.sorted { $0.lexicographicallyPrecedes($1) } ==
           bodies.map { Array($0.utf8) }.sorted { $0.lexicographicallyPrecedes($1) })
    if !t.string.utf8.elementsEqual(fixture.utf8) {
        t.undoManager?.undo()
        verify(t.string.utf8.elementsEqual(fixture.utf8))
    } else { verify(t.undoManager?.canUndo != true) }
    verify(RowTools.apply(.shuffle,to:"single") == "single")
    verify(RowTools.apply(.shuffle,to:"x\nx\nx") == "x\nx\nx")
    print("PASS SHUFFLE menu, selection, UTF-8 multiset, mixed endings and unchanged rows")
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
    for (source,point,result,caret) in [
        ("abc\n \n\t\nxyz",1,"abc\nxyz",1),
        ("a\r\n \r\n\t\r\nb",6,"a\r\n\r\nb",3),
        ("a\n\nb",2,"a\nb",2),
        ("\n\nA",1,"\nA",0),
        ("a\n  ",3,"a\n",2),
        ("a\n",2,"a\n",2),
        ("a\nb",0,"a\nb",0)
    ] {
        t.string = source
        t.cursor(point)
        verify(t.emacsKey("x",mods:.control,code:7))
        verify(t.emacsKey("o",mods:.control,code:31))
        verify(t.string == result && t.selectedRange() == NSRange(location:caret,length:0))
    }
    print("PASS Emacs delete-blank-lines: 7 cases")
    d.switchMode(0)
    let big = String(repeating:"item03\nitem01\nitem02\n",count:10000)
    t.string = big
    t.cursor(0)
    func wait() {
        let stop = Date().addingTimeInterval(6)
        while t.transforming && Date() < stop { RunLoop.main.run(until:Date().addingTimeInterval(0.01)) }
        verify(!t.transforming)
    }
    let whitespace = " \t  A\tB\r\n\t中🙂\u{85}   C\u{2028} \t\u{2029}  \tD\r  "
    let expanded = "      A\tB\r\n    中🙂\u{85}   C\u{2028}    \u{2029}    D\r  "
    let compact = "\t  A\tB\r\n\t中🙂\u{85}   C\u{2028}\t\u{2029}\tD\r  "
    verify(RowTools.apply(.toSpaces,to:whitespace) == expanded)
    verify(RowTools.apply(.toTabs,to:expanded) == compact)
    for width in [2,4,8] {
        for n in 0...32 {
            let prefix = String(repeating:" ",count:n)
            let input = prefix + "\t\t 🙂\t"
            let goal = String(repeating:" ",count:(n/width+2)*width) + " 🙂\t"
            verify(RowTools.apply(.toSpaces,to:input,width:width) == goal)
            let reduced = RowTools.apply(.toTabs,to:goal,width:width)!
            verify(RowTools.apply(.toSpaces,to:reduced,width:width) == goal)
        }
    }
    let mixed = "a\tb\r\n中🙂\tx\u{85}e\u{301}\ty\u{2028}a\t\u{2029}\t"
    let spread = "a   b\r\n中🙂  x\u{85}e\u{301}   y\u{2028}a   \u{2029}    "
    verify(RowTools.apply(.expandAll,to:mixed)!.utf8.elementsEqual(spread.utf8))
    verify(RowTools.apply(.compactAll,to:spread)!.utf8.elementsEqual(mixed.utf8))
    verify(RowTools.apply(.compactAll,to:"abc x") == "abc x")
    for width in [2,4,8] {
        for n in 0...32 {
            let line = String(repeating:"x",count:n) + "\t\tz\r\n"
            let spaces = String(repeating:"x",count:n) + String(repeating:" ",count:2*width-n%width) + "z\r\n"
            verify(RowTools.apply(.expandAll,to:line,width:width) == spaces)
            let compact = RowTools.apply(.compactAll,to:spaces,width:width)!
            verify(RowTools.apply(.expandAll,to:compact,width:width) == spaces)
        }
    }
    let raw = "a\tb\nx\ty\nz\tw"
    t.string = raw
    t.indentation.width = 4
    d.bookmarks = [0,4,8]
    t.setSelectedRange(NSRange(location:4,length:3))
    t.undoManager?.removeAllActions()
    t.runRows(.expandAll)
    verify(t.string == "a\tb\nx   y\nz\tw" && d.bookmarks == [0,4,10])
    t.undoManager?.undo()
    verify(t.string == raw && d.bookmarks == [0,4,8])
    d.clearBookmarks(nil)
    print("PASS TAB STOPS full rows, widths 2/4/8, Unicode, mixed endings, selection, bookmarks and undo")
    let originalIndent = "\tX\r\n\tA\r\n  \tB\r\n\tZ"
    t.string = originalIndent
    t.indentation.width = 4
    d.bookmarks = [0,4,8,14]
    t.setSelectedRange(NSRange(location:4,length:10))
    t.undoManager?.removeAllActions()
    t.runRows(.toSpaces)
    verify(t.string == "\tX\r\n    A\r\n    B\r\n\tZ" && d.bookmarks == [0,4,11,18])
    verify(t.selectedRange() == NSRange(location:4,length:14))
    t.undoManager?.undo()
    verify(t.string == originalIndent && d.bookmarks == [0,4,8,14])
    t.undoManager?.redo()
    verify(d.bookmarks == [0,4,11,18])
    d.clearBookmarks(nil)
    t.string = String(repeating:"\tA\n",count:12000)
    t.cursor(0)
    t.runRows(.toSpaces)
    verify(t.transforming)
    t.indentation.width = 2
    wait()
    verify(t.string == String(repeating:"\tA\n",count:12000))
    t.runRows(.toSpaces)
    wait()
    verify(t.string == String(repeating:"  A\n",count:12000))
    let sampleIndent = String(repeating:" \t🙂中\tdata\r\n",count:120000)
    let beforeIndent = DispatchTime.now().uptimeNanoseconds
    let converted = RowTools.apply(.toSpaces,to:sampleIndent)
    let elapsedIndent = Double(DispatchTime.now().uptimeNanoseconds-beforeIndent)/1e6
    verify(converted == String(repeating:"    🙂中\tdata\r\n",count:120000))
    print("PASS INDENT conversion 2/4/8, mixed separators, interior tabs, selection bookmarks undo/redo, stale width, 120k rows ms",elapsedIndent)
    t.string = big
    t.cursor(0)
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
