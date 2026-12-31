import Cocoa

func testStatistics() throws {
    verify(TextCounts("").values == [1,0,0,0,0,0])
    verify(TextCounts("a_2 中🙂\r\n").values == [2,2,7,5,9,13])
    verify(TextCounts("e\u{301}\u{2028}🧑‍💻").characters == 3)
    let d = Note()
    docs.addDocument(d)
    d.makeWindowControllers()
    defer { d.close() }
    let t = d.editor!
    t.string = "Swiftnote++\r\nHello 世界 🌎\nlet count = 42\n"
    let range = t.backing.range(of:"Hello 世界 🌎")
    t.setSelectedRange(range)
    d.showWindows()
    let window = t.window!
    func settle() { RunLoop.main.run(until:Date().addingTimeInterval(0.5)) }
    d.showStatistics(nil)
    t.cursor(0)
    settle()
    verify(window.attachedSheet == nil && !d.counting)
    t.setSelectedRange(range)
    d.showStatistics(nil)
    settle()
    guard let sheet = window.attachedSheet else { verify(false); return }
    let root = sheet.contentView!.superview!
    root.layoutSubtreeIfNeeded()
    func labels(_ view:NSView) -> [String] {
        if let field = view as? NSTextField { return [field.stringValue] }
        return view.subviews.flatMap(labels)
    }
    let values = labels(root)
    for count in TextCounts("Hello 世界 🌎").values { verify(values.contains(count.formatted())) }
    if let path = ProcessInfo.processInfo.environment["SN_STATS"] {
        func findGrid(_ view:NSView) -> NSView? {
            if view.subviews.count == 7 && view.subviews.allSatisfy({ $0.subviews.count == 3 }) { return view }
            for child in view.subviews { if let grid = findGrid(child) { return grid } }
            return nil
        }
        guard let grid = findGrid(root) else { verify(false); return }
        grid.layoutSubtreeIfNeeded()
        for row in grid.subviews {
            for field in row.subviews { verify(abs(field.frame.midY-row.bounds.midY) <= 0.5) }
        }
        let rep = grid.bitmapImageRepForCachingDisplay(in:grid.bounds)!
        grid.cacheDisplay(in:grid.bounds,to:rep)
        try rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:path))
    }
    window.endSheet(sheet,returnCode:.alertFirstButtonReturn)
    settle()
    verify(t.selectedRange() == range && !d.isDocumentEdited)
    print("PASS STATS Unicode, CRLF, graphemes, snapshot cancellation, selection and native sheet")
}
