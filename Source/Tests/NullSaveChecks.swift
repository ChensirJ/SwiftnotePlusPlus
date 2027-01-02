import Cocoa

func testNullSaveGuard() throws {
    let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+".txt")
    defer { try? FileManager.default.removeItem(at:file) }
    let sample = "a\r\n🙂中\u{0}tail"
    let original = String(repeating:"abc🙂\r\n",count:30)
    for encoding in Encoding.allCases {
        let data = try encoding.encode(original)
        try data.write(to:file)
        do { _ = try encoding.encode(sample); verify(false) }
        catch let error as NullTextError {
            verify(error.page == nil && error.line == 2 && error.column == 4)
            verify(error.recoverySuggestion?.contains("2:4") == true)
        }
        let pages = try PagedFile(url:file,block:32)
        let first = try pages.page(0)
        pages.modified()
        do { _ = try pages.switchTo(1,contents:sample); verify(false) }
        catch let error as NullTextError { verify(error.page == 1 && error.column == 4) }
        verify(pages.current == 0 && pages.dirty && pages.editedBytes == 0)
        let disk = try Data(contentsOf:file)
        verify(disk == data)
        _ = try pages.switchTo(1,contents:first+"改")
        let restored = try pages.switchTo(0,contents:pages.page(1))
        verify(restored == first+"改" && !pages.dirty)
    }
    let note = Note()
    note.makeWindowControllers()
    defer { note.close() }
    let before = try Data(contentsOf:file)
    note.editor.string = sample
    do { try note.write(to:file,ofType:"public.plain-text"); verify(false) }
    catch let error as NullTextError { verify(error.line == 2 && error.column == 4) }
    let after = try Data(contentsOf:file)
    verify(before == after && note.editor.string == sample)
    note.editor.replace(NSRange(location:6,length:1),with:"!")
    let valid = try note.data(ofType:"public.plain-text")
    let (_,text) = try Encoding.decode(valid)
    verify(text == "a\r\n🙂中!tail")
    print("PASS NUL SAVE six encodings, UTF16 column, page retention, untouched disk and corrected retry")
}
