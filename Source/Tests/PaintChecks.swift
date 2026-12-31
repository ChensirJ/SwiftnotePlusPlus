import Cocoa
func testPaintReuse() throws {
    let doc = Note()
    doc.makeWindowControllers()
    defer { doc.close() }
    let t = doc.editor!
    doc.language = .swift
    let line = "let item = 120 // Swift example\n"
    t.string = String(repeating:line,count:4000)
    t.cursor(0)
    let lm = t.layoutManager!
    func color(_ i:Int) -> NSColor? {
        lm.temporaryAttribute(.foregroundColor,atCharacterIndex:i,effectiveRange:nil) as? NSColor
    }
    doc.paint()
    verify(color(0) == .systemPurple && color(11) == .systemOrange)
    let runs = 150
    let start = DispatchTime.now().uptimeNanoseconds
    for _ in 0..<runs { doc.paint() }
    let ms = Double(DispatchTime.now().uptimeNanoseconds-start)/1e6
    print("PAINT 4000 Swift lines, 150 unchanged viewport calls ms",ms)
    verify(color(0) == .systemPurple)
    doc.language = .plain
    doc.paint()
    verify(color(0) == nil && color(11) == nil)
    doc.language = .swift
    doc.paint()
    t.replace(NSRange(location:0,length:3),with:"abc",caret:0)
    doc.paint()
    verify(color(0) == nil && color(11) == .systemOrange)
    t.undoManager?.undo()
    doc.paint()
    verify(color(0) == .systemPurple)
    let end = t.backing.length-line.utf16.count
    t.scrollRangeToVisible(NSRange(location:end,length:3))
    doc.paint()
    verify(color(end) == .systemPurple)
    t.scrollRangeToVisible(NSRange(location:0,length:3))
    doc.paint()
    verify(color(0) == .systemPurple)
    print("PASS PAINT viewport repetition, syntax switch, same-length edit, undo, scroll to end and back")
}
