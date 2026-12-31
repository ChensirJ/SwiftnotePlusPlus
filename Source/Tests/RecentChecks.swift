import Cocoa

func testRecentMenu() throws {
    let menu = NSMenu()
    docs.populateRecent(menu,urls:[])
    verify(menu.items.count == 1 && !menu.items[0].isEnabled)
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
    defer { try? FileManager.default.removeItem(at:folder) }
    let file = folder.appendingPathComponent("测试.swift")
    let other = folder.appendingPathComponent("Other/测试.swift")
    let bytes = Data("let sample = 42".utf8)
    try bytes.write(to:file)
    docs.populateRecent(menu,urls:[file,other,URL(string:"https://example.invalid/")!])
    verify(menu.items.count == 4 && menu.items[0].title != menu.items[1].title)
    verify(menu.items[0].representedObject as? URL == file)
    verify(menu.items[3].action == #selector(NSDocumentController.clearRecentDocuments(_:)))
    menu.performActionForItem(at:0)
    let end = Date().addingTimeInterval(3)
    while docs.document(for:file) == nil && Date() < end {
        RunLoop.main.run(until:Date().addingTimeInterval(0.01))
    }
    guard let note = docs.document(for:file) as? Note else { verify(false); return }
    defer { note.close() }
    verify(note.editor.string == "let sample = 42" && !note.isDocumentEdited)
    let after = try Data(contentsOf:file)
    verify(bytes == after)
    print("PASS RECENT menu empty, duplicate names, local files only, clear selector, real document open")
}
