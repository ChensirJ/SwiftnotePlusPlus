import Cocoa

func testColumnSort() {
    let doc = Note()
    doc.makeWindowControllers()
    defer { doc.close() }
    let t = doc.editor!
    let input = "header\n01  10 A🙂\r\n02  -2 B中\n03  -2 C\r04   3 D\nfooter"
    t.string = input
    let start = t.backing.range(of:" 10").location
    let stop = t.backing.range(of:" D").location
    t.selectRectangle(from:stop,to:start)
    verify(t.columnMode && t.multi.map { t.backing.substring(with:$0) } == ["  3"," -2"," -2"," 10"])
    t.undoManager?.removeAllActions()
    let item = numericSort.items.first { RowAction.allCases[$0.tag] == .integer }!
    t.processRows(item)
    verify(t.string == "header\n02  -2 B中\r\n03  -2 C\n04   3 D\r01  10 A🙂\nfooter")
    verify(!t.columnMode && t.backing.substring(with:t.selectedRange()).hasSuffix("A🙂\n"))
    t.undoManager?.undo()
    verify(t.string == input)
    t.string = "🙂  z9\nX\n甲  z2\n"
    t.selectRectangle(from:4,to:t.backing.length-1)
    t.runRows(.natural)
    verify(t.string == "X\n甲  z2\n🙂  z9\n")
    verify(RowTools.apply(.folded,to:"z B\ny a\nx A",columns:["B","a","A"]) == "y a\nx A\nz B")
    verify(RowTools.apply(.asc,to:"a\nb",columns:["z","a"]) == "b\na")
    verify(RowTools.apply(.short,to:"one\ntwo",columns:["abc","甲"]) == "two\none")
    verify(RowTools.apply(.integer,to:"a\nb",columns:["2"]) == nil)
    let big = (0..<2000).map { String(format:"%04d   %04d payload\n",$0,2000-$0) }.joined()
    t.string = big
    t.selectRectangle(from:7,to:t.backing.range(of:"0001 payload",options:.backwards).location+4)
    t.runRows(.integer)
    verify(t.transforming)
    t.endMulti()
    let end = Date().addingTimeInterval(3)
    while t.transforming && Date() < end { RunLoop.main.run(until:Date().addingTimeInterval(0.02)) }
    verify(!t.transforming && t.string == big)
    print("PASS COLUMN SORT reversed rectangle, full rows, mixed endings, emoji, short rows, stable ties, undo, stale selection")
}
