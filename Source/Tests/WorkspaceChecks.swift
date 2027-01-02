import Cocoa

func testWorkspace() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
    defer { try? FileManager.default.removeItem(at:dir) }
    verify(NSApp is SwiftnoteApp)
    let url = dir.appendingPathComponent("测试.swift")
    let data = Data("secret-unshared-body\r\n🙂hello\n".utf8)
    try data.write(to:url)
    let doc = try docs.makeDocument(withContentsOf:url,ofType:"public.plain-text") as! Note
    doc.makeWindowControllers()
    doc.switchMode(2)
    doc.editor.indentation.width = 2
    doc.toggleSmartHighlight(nil)
    doc.toggleInvisibles(nil)
    doc.toggleBrackets(nil)
    doc.toggleNumbers(nil)
    doc.toggleWrap(nil)
    doc.zoom(3)
    doc.language = .lisp
    doc.showFolder(dir)
    doc.editor.setSelectedRange(doc.editor.backing.range(of:"hello"))
    doc.toggleBookmark(nil)
    guard let entry = Workspace.Entry(doc) else { verify(false); return }
    let payload = try Workspace(version:1,entries:[entry],active:0).encoded()
    verify(!String(decoding:payload,as:UTF8.self).contains("secret-unshared-body"))
    let workspace = try Workspace.decode(payload)
    let share = SharedEditor(doc)
    verify(Workspace.Entry(doc) == nil)
    share.stop()
    doc.editor.insertText("changed",replacementRange:doc.editor.selectedRange())
    RunLoop.main.run(until:Date().addingTimeInterval(0.05))
    verify(Workspace.Entry(doc) == nil)
    doc.editor.undoManager?.undo()
    doc.close()
    var json = try JSONSerialization.jsonObject(with:payload) as! Object
    let original = (json["entries"] as! [Object])[0]
    for (key,value) in [("mode",99 as Any),("start",-1),("length",Int.max),("path","/bad\nname"),("path","../foo"),("page",-1)] {
        var record = original
        record[key] = value
        json["entries"] = [record]
        let bad = try JSONSerialization.data(withJSONObject:json)
        verify((try? Workspace.decode(bad)) == nil)
    }
    func restore(_ session:Workspace) -> Int {
        var result:Int?
        docs.restore(session) { result = $0 }
        let end = Date().addingTimeInterval(4)
        while result == nil && Date() < end { RunLoop.main.run(until:Date().addingTimeInterval(0.015)) }
        return result ?? -1
    }
    verify(restore(workspace) == 0)
    guard let opened = docs.document(for:url) as? Note else { verify(false); return }
    verify(!opened.editor.smartHighlight)
    verify(opened.editor.showInvisibles)
    verify(opened.editor.autoBrackets && opened.editor.typedPairs.isEmpty)
    verify(opened.editor.indentation.width == 2)
    verify(opened.editor.mode == 2 && opened.gutter.isHidden && opened.language == .lisp)
    verify(opened.editor.font?.pointSize == 18 && opened.editor.textContainer?.widthTracksTextView == false)
    verify(opened.editor.selectedRange() == opened.editor.backing.range(of:"hello"))
    verify(opened.bookmarks == [opened.offset(line:2)!] && opened.explorer?.root.url.path == dir.path)
    verify(opened.sharing == nil && !opened.isDocumentEdited)
    verify(Workspace.capture().entries.contains { $0.path == url.path })
    opened.editor.cursor(0)
    verify(restore(workspace) == 0 && opened.editor.selectedRange().location == 0)
    opened.close()
    try Data("🙂".utf8).write(to:url)
    verify(restore(workspace) == 0)
    let shorter = docs.document(for:url) as! Note
    verify(shorter.editor.selectedRange().location == 2)
    shorter.close()
    try FileManager.default.removeItem(at:url)
    verify(restore(workspace) == 1)
    print("PASS WORKSPACE native reopen, mode/zoom/wrap/marks/selection/sidebar, existing + shortened + missing, malformed state, no body or MCP")
}
