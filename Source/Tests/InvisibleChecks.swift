import Cocoa
func testInvisibles() throws {
    let doc = Note()
    doc.makeWindowControllers()
    defer { doc.close() }
    let t = doc.editor!
    doc.language = .swift
    let sample = "// Swiftnote++  ·  Show Invisibles\r\nstruct Notebook {\n\tlet title = \"你好 🙂\"  \n    var lines: [String] = []\n\n    func preview() {\n\t\tprint(title, lines.count)\n    }\n}\n"
    t.string = sample
    t.cursor(0)
    t.undoManager?.removeAllActions()
    doc.paint()
    let revision = doc.revision
    let before = try doc.data(ofType:"public.text")
    let root = t.window!.contentView!
    root.layoutSubtreeIfNeeded()
    let crop = NSRect(x:0,y:root.bounds.height-270,width:640,height:270)
    func capture() -> Data {
        let rep = root.bitmapImageRepForCachingDisplay(in:crop)!
        root.cacheDisplay(in:crop,to:rep)
        return rep.representation(using:.png,properties:[:])!
    }
    let off = capture()
    let item = NSMenuItem(title:"",action:#selector(Note.toggleInvisibles(_:)),keyEquivalent:"")
    verify(doc.validateMenuItem(item) && item.state == .off)
    doc.toggleInvisibles(nil)
    verify(doc.validateMenuItem(item) && item.state == .on)
    let on = capture()
    verify(on != off)
    if let path = ProcessInfo.processInfo.environment["SN_INVIS"] {
        try on.write(to:URL(fileURLWithPath:path))
    }
    doc.toggleInvisibles(nil)
    verify(capture() == off)
    let after = try doc.data(ofType:"public.text")
    verify(before == after && t.string == sample && revision == doc.revision && t.undoManager?.canUndo == false)
    print("PASS INVIS native render off/on/off, menu validation, unchanged bytes, revision and undo")
}
