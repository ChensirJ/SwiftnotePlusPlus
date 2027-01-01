import Cocoa

func testScriptPairs() {
    let doc = Note()
    doc.makeWindowControllers()
    defer { doc.close() }
    let t = doc.editor!
    let cases:[(Language,String)] = [
(.lisp,#"(list ?\; ?\) ?\" ?\C-\[ 42)"#),
(.lisp,#"(list ?\( ?\] ?\{)"#),
(.vim,"call Foo(\n  # ] }\n  'don''t')"),
(.vim,"call Foo(\n  \" ] }\n  1)"),
(.go,"f( /* ] */ 1)"),(.kotlin,"f( // ]\n 1)"),(.ruby,"f( # }\n 1)"),(.lua,"f( -- }\n 1)"),
    (.lisp,"(predicate?)"),(.lisp,"(foo ; ]\u{2028} value)"),
    (.vim,"vim9script\nvar a = (\n \"abc\" )"),
    (.lua,"f( --[[\n ]\n ]] 1)"),(.rust,"f(/* ] */x)"),(.java,"f(// ]\r\n 2)")]
    for (lang,raw) in cases {
        doc.language = lang
        t.string = raw
        let start = (raw as NSString).range(of:"(").location
        let end = raw.utf16.count - 1
        let area = NSRange(location:start,length:end-start+1)
        verify(t.matching(start,scanLine:false) == end)
        verify(t.matching(end,scanLine:false) == start)
        verify(t.expressionEnd(start,backward:false) == end+1)
        verify(t.expressionEnd(end+1,backward:true) == start)
        t.cursor(start)
        t.selectPair(nil)
        verify(t.selectedRange() == area)
        t.cursor(start)
        t.normal("%")
        verify(t.selectedRange().location == end && t.string == raw)
    }
    let literal = "'don''t # ]'"
    verify(PairMap(literal as NSString,at:0,language:.vim).ranges == [NSRange(location:0,length:literal.utf16.count)])
    print("PASS SCRIPT PAIRS Lisp character literals, Vim comments, escaped quotes, native selection, Vim % and Emacs motions")
}
