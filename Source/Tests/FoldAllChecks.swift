import Cocoa

func testFoldAll() throws {
    let d = Note()
    d.makeWindowControllers()
    defer { d.close() }
    let t = d.editor!
    let lines = ["outer","\tfirst","\t  child","","\tsecond","\t  child2","next","    leaf","end"]
    for sep in ["\n","\r\n","\r","\u{2028}"] {
        let source = lines.joined(separator:sep)
        t.string = source
        let version = d.revision
        t.cursor(t.backing.range(of:"child2").location)
        d.foldAll()
        verify(d.folds.spans.count == 2 && t.selectedRange().location == 0)
        verify(d.folds.spans.map { t.backing.substring(with:$0) } == [
            sep+lines[1...5].joined(separator:sep),sep+lines[7]])
        d.foldAll(level:2)
        verify(d.folds.spans.map { t.backing.substring(with:$0) } == [sep+lines[2],sep+lines[5]])
        t.cursor(t.backing.range(of:"child2").location)
        verify(d.folds.spans.count == 1)
        t.normal("z"); t.normal("M")
        verify(d.folds.spans.count == 2)
        t.normal("z"); t.normal("R")
        verify(d.folds.spans.isEmpty && d.revision == version && t.string == source)
    }
    let big = String(repeating:"outer\n  entry\n    detail\n  tail\n",count:2400)
    t.string = big
    t.cursor(0)
    d.foldAll()
    guard let first = d.folds.scan else { verify(false); return }
    d.expandFolds(nil)
    verify(first.isCancelled && d.folds.scan == nil)
    d.foldAll()
    t.insertText("!",replacementRange:t.selectedRange())
    verify(d.folds.scan == nil && d.folds.spans.isEmpty)
    let start = DispatchTime.now().uptimeNanoseconds
    d.foldAll(level:2)
    let deadline = Date().addingTimeInterval(5)
    while d.folds.scan != nil && Date() < deadline { RunLoop.main.run(until:Date().addingTimeInterval(0.005)) }
    verify(d.folds.spans.count == 2400 && t.string == "!"+big)
    let duration = Double(DispatchTime.now().uptimeNanoseconds-start)/1e6
    verify(FoldIndex.ranges(String(repeating:"a\n b\n",count:8193) as NSString,width:4,level:1) == nil)
    print("PASS ALLFOLDS levels, tabs, blanks, LF/CRLF/CR/LS, reveal, zM/zR, cancel on edit/unfold, 2400 folds ms",duration)
}
