import Cocoa
func testSelectionCodec() {
    let s = "中文🦉 +/=&%~\r\n"
    let b = SelectionCodec.base64.convert(s)!
    let u = SelectionCodec.percent.convert(s)!
    verify(SelectionCodec.fromBase64.convert("  "+b+"\n") == s)
    verify(SelectionCodec.fromPercent.convert(u) == s)
    verify(SelectionCodec.base64.convert("hello") == "aGVsbG8=")
    verify(u.hasSuffix("%20%2B%2F%3D%26%25~%0D%0A"))
    verify(SelectionCodec.fromPercent.convert("a+b") == "a+b")
    for bad in ["%%%","a===","/w==","AB=="," ","abcd!"] {
        verify(SelectionCodec.fromBase64.convert(bad) == nil)
    }
    for bad in ["%","%xy","%FF"] { verify(SelectionCodec.fromPercent.convert(bad) == nil) }
    let sample = String(repeating:"汉",count:120000)
    let d = Note()
    docs.addDocument(d)
    d.makeWindowControllers()
    defer { d.close() }
    let t = d.editor!
    let items = format.items.filter { $0.action == #selector(Note.convertSelection(_:)) }
    verify(items.count == 4)
    t.string = "["+s+"]"
    t.cursor(0)
    verify(!d.validateMenuItem(items[0]))
    t.setSelectedRange(NSRange(location:1,length:s.utf16.count))
    verify(d.validateMenuItem(items[0]))
    d.convertSelection(items[1])
    verify(t.string == "["+s+"]" && t.selectedRange().length == s.utf16.count)
    for (i,encoded) in [(0,b),(2,u)] {
        t.setSelectedRange(NSRange(location:1,length:s.utf16.count))
        d.convertSelection(items[i])
        verify(t.string == "["+encoded+"]" && t.selectedRange() == NSRange(location:1,length:encoded.utf16.count))
        t.undoManager?.undo()
        verify(t.string == "["+s+"]")
        t.setSelectedRange(NSRange(location:1,length:s.utf16.count))
        d.convertSelection(items[i])
        d.convertSelection(items[i+1])
        verify(t.string == "["+s+"]")
    }
    t.string = sample
    t.setSelectedRange(NSRange(location:0,length:sample.utf16.count))
    d.convertSelection(items[2])
    verify(t.string == sample)
    t.isEditable = false
    verify(!d.validateMenuItem(items[0]))
    print("PASS CODEC Base64, percent, Unicode, CRLF, malformed, selection, menu and undo")
}
