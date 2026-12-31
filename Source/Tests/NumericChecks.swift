import Cocoa

func testNumericSort() {
    let a = "A 9007199254740993", b = "B 9007199254740992"
    let huge = String(repeating:"9",count:256)
    let input = [a,"-0","N/A","-0012","0.00",b,"-1.01","-.2","-1.1","0.01","+.010","-1",huge,"中文🙂"]
    let expected = ["N/A","中文🙂","-0012","-1.1","-1.01","-1","-.2","-0","0.00","0.01","+.010",b,a,huge]
    verify(RowTools.apply(.decimal,to:input.joined(separator:"\r\n")) == expected.joined(separator:"\r\n"))
    verify(RowTools.apply(.integer,to:a+"\n"+b) == b+"\n"+a)
    verify(RowTools.apply(.integerDesc,to:"z -9\nx\nb 7\na 007") == "b 7\na 007\nz -9\nx")
    verify(RowTools.apply(.comma,to:"1,23\n-2,5\n1,3") == "-2,5\n1,23\n1,3")
    verify(RowTools.apply(.commaDesc,to:"1,23\n-2,5\n1,3") == "1,3\n1,23\n-2,5")
    verify(RowTools.apply(.decimalDesc,to:"2.2\r\n2.21\n2.20\r") == "2.21\r\n2.2\n2.20\r")
    let doc = Note()
    doc.makeWindowControllers()
    defer { doc.close() }
    doc.switchMode(1)
    let t = doc.editor!
    let original = "head\n3.1\n-4.2\n1.01\nend"
    t.string = original
    t.setSelectedRange(t.backing.range(of:"3.1\n-4.2\n1.01\n"))
    t.undoManager?.removeAllActions()
    t.executePrompt(":sort f",vim:true,doc:doc)
    verify(t.string == "head\n-4.2\n1.01\n3.1\nend")
    t.undoManager?.undo()
    verify(t.string == original)
    verify(numericSort.items.count == 6 && numericSort.items.allSatisfy { RowAction.allCases[$0.tag].numeric })
    let n = 100000
    let source = (0..<n).map { String(($0*7919)%n - 50000) }.joined(separator:"\n")
    let begin = ProcessInfo.processInfo.systemUptime
    let sorted = RowTools.apply(.integer,to:source)!
    let elapsed = (ProcessInfo.processInfo.systemUptime-begin)*1000
    verify(sorted == (-50000..<50000).map(String.init).joined(separator:"\n"))
    print("PASS NUMERIC 100000 rows ms",elapsed,"all rows checked, 256 digits, stable ties, mixed endings, Vim selection, undo, menu")
}
