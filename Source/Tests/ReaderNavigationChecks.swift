import Cocoa

func testReaderNavigation() {
    let doc = Note()
    doc.makeWindowControllers()
    defer { doc.close() }
    let t = doc.editor!
    let table = "# 中文🙂\r\n|Name|Value|\r\n|---|---|\r\n|abc|**42**|\r\n"
    let source = table + (1...120).map { "## Section \($0)\nText \($0)\n" }.joined()
    t.string = source
    t.cursor(0)
    doc.toggleReader(nil)
    let reader = doc.reader!
    let deadline = Date().addingTimeInterval(4)
    while !reader.printable && Date() < deadline {
        RunLoop.main.run(until:Date().addingTimeInterval(0.03))
    }
    verify(reader.printable)
    let formatted = reader.text.string as NSString
    let row = t.backing.range(of:"|abc").location
    let cell = formatted.range(of:"42").location
    verify(reader.map.source(cell) == row)
    verify(reader.map.preview(row) == formatted.range(of:"abc").location)
    let e = NSEvent.mouseEvent(with:.leftMouseDown,location:reader.text.convert(NSPoint(x:30,y:22),to:nil),modifierFlags:.option,timestamp:0,windowNumber:t.window!.windowNumber,context:nil,eventNumber:1,clickCount:1,pressure:1)!
    reader.jump(cell)
    verify(t.selectedRange().location == row)
    reader.text.mouseDown(with:e)
    verify(t.selectedRange().location == 0)
    let scroll = t.enclosingScrollView!
    let clip = scroll.contentView
    t.layoutManager?.ensureLayout(for:t.textContainer!)
    clip.scroll(to:NSPoint(x:0,y:1000))
    scroll.reflectScrolledClipView(clip)
    doc.scrolled()
    let before = reader.pane.contentView.bounds.minY
    verify(before > 50 && t.selectedRange().location == 0)
    doc.toggleReaderFollow(nil)
    clip.scroll(to:.zero)
    doc.scrolled()
    verify(reader.pane.contentView.bounds.minY == before)
    doc.toggleReaderFollow(nil)
    verify(reader.pane.contentView.bounds.minY == 0)
    t.string = "changed"
    t.cursor(1)
    reader.jump(cell)
    verify(t.selectedRange().location == 1 && t.string == "changed")
    print("PASS LINKED PREVIEW UTF16 table row, Option-click, long scroll, independent scroll, stale jump blocked")
}
