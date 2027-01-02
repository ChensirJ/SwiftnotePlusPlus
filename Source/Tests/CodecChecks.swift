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
    verify(items.count == 8 && items.allSatisfy { $0.commandName != nil })
    let hex = SelectionCodec.hex.convert(s)!
    let json = SelectionCodec.json.convert(s)!
    verify(SelectionCodec.fromHex.convert("e4 B8\tad\r\nF09F9982") == "中🙂")
    verify(SelectionCodec.hex.convert("中🙂") == "E4B8ADF09F9982")
    verify(SelectionCodec.fromJSON.convert(#""\ud83d\ude42""#) == "🙂")
    let escaped = "\"\\/\n\t\r\n🙂"
    verify(SelectionCodec.fromJSON.convert(SelectionCodec.json.convert(escaped)!) == escaped)
    for bad in ["0","00","ff","gg"," ", "C080"] { verify(SelectionCodec.fromHex.convert(bad) == nil) }
    for bad in [#"["a"]"#,"null","3",#""\ud800""#,#""\u0000""#] { verify(SelectionCodec.fromJSON.convert(bad) == nil) }
    for (i,input) in [(1,"AA=="),(3,"%00"),(5,"410042"),(7,#""a\u0000b""#)] {
        t.string = input
        t.setSelectedRange(NSRange(location:0,length:input.utf16.count))
        t.undoManager?.removeAllActions()
        d.convertSelection(items[i])
        verify(t.string == input && t.selectedRange().length == input.utf16.count && t.undoManager?.canUndo != true)
    }
    print("PASS SELECTION HEX JSON escapes, surrogate pairs, bad UTF8, NUL rejection and no invalid undo")
    t.string = "["+s+"]"
    t.cursor(0)
    verify(!d.validateMenuItem(items[0]))
    t.setSelectedRange(NSRange(location:1,length:s.utf16.count))
    verify(d.validateMenuItem(items[0]))
    d.convertSelection(items[1])
    verify(t.string == "["+s+"]" && t.selectedRange().length == s.utf16.count)
    for (i,encoded) in [(0,b),(2,u),(4,hex),(6,json)] {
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
