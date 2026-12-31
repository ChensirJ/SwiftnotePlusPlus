import Cocoa
func testSaveAll() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
    var notes:[Note] = []
    defer {
        for note in notes { note.close() }
        try? FileManager.default.removeItem(at:dir)
        docs.closedFiles.clear()
    }
    let formats:[Encoding] = [.utf8,.le,.bom]
    let original = "🦊中文\r\n"
    for (index,format) in formats.enumerated() {
        let url = dir.appendingPathComponent("doc-\(index).txt")
        try format.encode(original).write(to:url)
        let doc = try docs.makeDocument(withContentsOf:url,ofType:"public.plain-text") as! Note
        docs.addDocument(doc)
        doc.makeWindowControllers()
        notes.append(doc)
    }
    let item = file.items.first { $0.action == #selector(SaveAll.saveChangedDocuments(_:)) }!
    let target = docs.saveAll
    verify(!target.available && item.shortcutLabel == "⌥⇧⌘S" && item.commandName == "save-all-buffers")
    let untouched = notes[2].fileURL!
    let stamp = try FileManager.default.attributesOfItem(atPath:untouched.path)[.modificationDate] as! Date
    func wait(_ condition:() -> Bool) {
        let end = Date().addingTimeInterval(4)
        while !condition() && Date() < end { RunLoop.main.run(until:Date().addingTimeInterval(0.02)) }
        verify(condition())
    }
    for (index,command) in ["menu",":wa",":wall"].enumerated() {
        for note in notes.prefix(2) { note.editor.replace(NSRange(location:0,length:0),with:"X") }
        wait { notes[0].isDocumentEdited && notes[1].isDocumentEdited }
        let shared = SharedEditor(notes[1])
        verify(!target.available)
        target.saveChangedDocuments(nil)
        verify(notes[0].isDocumentEdited && notes[1].isDocumentEdited)
        shared.stop()
        verify(target.available)
        guard docs.documents.allSatisfy({ doc in notes.contains(where:{ $0 === doc }) }) else { verify(false); return }
        if index == 0 {
            file.update()
            verify(item.isEnabled)
            file.performActionForItem(at:file.index(of:item))
        } else {
            notes[0].editor.executePrompt(command,vim:true,doc:notes[0])
        }
        wait { !notes.contains(where:{ $0.isDocumentEdited }) }
        for (n,note) in notes.enumerated() {
            let expected = try formats[n].encode(String(repeating:"X",count:n == 2 ? 0 : index+1)+original)
            let disk = try Data(contentsOf:note.fileURL!)
            verify(disk == expected)
        }
    }
    let after = try FileManager.default.attributesOfItem(atPath:untouched.path)[.modificationDate] as! Date
    verify(after == stamp && !target.available)
    print("PASS SAVE ALL menu, :wa, :wall, UTF-8, UTF-16 LE, untouched BOM, emoji, CRLF and sharing guard")
}
