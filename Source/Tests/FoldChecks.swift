import Cocoa
func testFold() throws {
    for sep in ["\n","\r\n"] {
        let d = Note()
        d.makeWindowControllers()
        defer { d.close() }
        let t = d.editor!
        let source = ["func f() {","    x(🙂)","    y(中文)","}","next"].joined(separator:sep)
        t.string = source
        let lm = t.layoutManager!
        func rows() -> [(Int,CGFloat)] {
            lm.ensureLayout(for:t.textContainer!)
            return d.gutter.rows()
        }
        let before = rows()
        let data = try d.data(ofType:"public.text")
        verify(before.count == 5 && d.foldMarker(1) == false)
        t.cursor(0)
        d.toggleFold(nil)
        let after = rows()
        print("FOLD",after)
        verify(after.map{$0.0} == [1,4,5] && abs(after[1].1-before[1].1) < 0.01)
        let saved = try d.data(ofType:"public.text")
        verify(data == saved && !d.isDocumentEdited && d.foldMarker(1) == true)
        t.setSelectedRange(t.backing.range(of:"中文"))
        verify(rows().count == 5 && d.folds.spans.isEmpty)
        t.setSelectedRange(NSRange(location:0,length:d.offset(line:4)!))
        d.toggleFold(nil)
        verify(rows().map{$0.0} == [1,4,5])
        t.insertText("a",replacementRange:t.selectedRange())
        verify(t.string == "a"+source && rows().count == 5)
        t.undoManager?.undo()
        verify(t.string == source)
        d.foldBlock(NSRange(location:0,length:0))
        t.string = "reset"
        verify(d.folds.spans.isEmpty && rows().count == 1)
        t.string = ["outer","  one","  two","next","  three","  four","end"].joined(separator:sep)
        d.foldBlock(NSRange(location:0,length:0))
        d.foldBlock(NSRange(location:d.offset(line:4)!,length:0))
        verify(rows().map{$0.0} == [1,4,7])
        t.textStorage!.replaceCharacters(in:NSRange(location:t.backing.length,length:0),with:"!")
        verify(rows().count == 7)
        t.string = "start"+sep+String(repeating:"    body"+sep,count:1000)+"stop"
        d.foldBlock(NSRange(location:0,length:0))
        print("FOLD LARGE",d.folds.spans,rows().prefix(5),lm.usedRect(for:t.textContainer!),lm.lineFragmentRect(forGlyphAt:lm.numberOfGlyphs-1,effectiveRange:nil))
        verify(rows().map{$0.0} == [1,1002])
        d.expandFolds(nil)
        verify(rows().count > 2)
        t.string = "header"+sep+"  "+String(repeating:"x",count:9000)+sep+"tail"
        d.foldBlock(NSRange(location:0,length:0))
        print("FOLD long",rows().prefix(4))
        verify(rows().map{$0.0} == [1,3])
    }
    print("PASS FOLD LF + CRLF, physical rows, selection, save bytes, reveal, edit, undo, reset")
}
