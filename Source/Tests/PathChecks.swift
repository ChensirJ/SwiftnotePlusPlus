import Cocoa

func testFileLocations() {
    let d = Note()
    docs.addDocument(d)
    d.makeWindowControllers()
    defer { d.close() }
    let board = NSPasteboard.withUniqueName()
    defer { board.releaseGlobally() }
    let commands = file.items.filter { $0.action == #selector(Note.copyFileLocation(_:)) }
    let reveal = file.items.first { $0.action == #selector(Note.revealFile(_:)) }!
    verify(commands.count == 4 && !d.validateMenuItem(reveal))
    board.setString("unchanged",forType:.string)
    for item in commands {
        verify(!d.validateMenuItem(item) && !d.copyLocation(item,to:board))
    }
    verify(board.string(forType:.string) == "unchanged")
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(String(repeating:"a",count:72))
    let url = dir.appendingPathComponent("中文: 100% #🍎.swift")
    d.fileURL = url
    let t = d.editor!
    t.string = "line\r\n🍎中abc"
    t.setSelectedRange(NSRange(location:9,length:2))
    let expected = [url.path,url.lastPathComponent,dir.path,url.path+":2:4"]
    for item in commands {
        verify(d.validateMenuItem(item) && d.copyLocation(item,to:board))
        verify(board.string(forType:.string) == expected[item.tag])
    }
    verify(d.validateMenuItem(reveal))
    verify(t.selectedRange() == NSRange(location:9,length:2))
    t.cursor(0)
    verify(d.navigateLocation(expected[3]) && t.selectedRange().location == 9)
    for invalid in [url.path+":2:2",url.path+":#3:1",url.path+":2:1:2","/other:2:4"] {
        verify(d.resolveLocation(invalid) == nil)
    }
    verify(!d.isDocumentEdited)
    verify(commands[0].shortcutLabel == "⌥⌘C" && reveal.shortcutLabel == "⌥⌘R")
    print("PASS PATHS unnamed guard, isolated clipboard, long Unicode path, CRLF, emoji, same-document round trip, shortcuts")
}
