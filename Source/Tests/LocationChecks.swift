import Cocoa

func testLocations() throws {
    let doc = Note()
    doc.makeWindowControllers()
    defer { doc.close() }
    let t = doc.editor!
    let source = "a\r\n旧🙂e\u{301}字\nlast\r"
    t.string = source
    t.cursor(0)
    t.undoManager?.removeAllActions()
    let version = doc.revision
    t.executePrompt(" 2:2 ",vim:false,doc:doc)
    verify(t.selectedRange() == NSRange(location:4,length:0))
    t.executePrompt(":+1:3",vim:true,doc:doc)
    verify(t.selectedRange().location == 12)
    t.executePrompt(":-1",vim:true,doc:doc)
    verify(t.selectedRange().location == 3)
    verify(doc.resolveLocation("2:7")?.location == 9)
    verify(doc.resolveLocation("4:1")?.location == source.utf16.count)
    verify(doc.navigateLocation("#4:4"))
    verify(t.backing.substring(with:t.selectedRange()) == "🙂e\u{301}")
    let previous = t.selectedRange()
    for bad in ["","0","1:3","2:3","2:5","2:8","5","2:0","-3","++1","1:1:1",":","#","#2","#5","#4:1","#6:1","#0:-1","#0:16","#16:0","-9223372036854775808","+9223372036854775807","#1:9223372036854775807"] {
        verify(!doc.navigateLocation(bad) && t.selectedRange() == previous)
    }
    doc.switchMode(2)
    verify(t.emacsKey("g",mods:.option,code:5) && t.emacs.gotoPrefix)
    verify(t.emacsKey("g",mods:.control,code:5) && !t.emacs.gotoPrefix)
    verify(doc.revision == version && source == t.string && t.undoManager?.canUndo == false)
    t.string = String(repeating:"let x = 42\n",count:400000)
    t.cursor(0)
    let start = DispatchTime.now().uptimeNanoseconds
    for i in 1...1000 {
        let line = (i*7919)%400000+1
        verify(doc.resolveLocation("\(line):5")?.location == (line-1)*11+4)
    }
    print("PASS LOCATION macOS/Vim, Emacs prefix cancel, CRLF, UTF16 ranges, overflow, grapheme boundaries, 1000 lookups on 400k lines ms",Double(DispatchTime.now().uptimeNanoseconds-start)/1e6)
}
