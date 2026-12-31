import Cocoa
func testMarkup() throws {
    let doc = Note()
    doc.makeWindowControllers()
    defer { doc.close() }
    let t = doc.editor!
    let source = "<DIV title=\"a > b\">\r\n  <!-- </DIV> -->\n  <div>中文🙂</div>\n  <br>\n</div>"
    let s = source as NSString
    verify(Language.detect(URL(fileURLWithPath:"x.HTML")) == .html)
    verify(Language.detect(URL(fileURLWithPath:"x.svg")) == .xml)
    var tokens:[String:NSColor] = [:]
    Language.html.highlight(source) { range,color in tokens[s.substring(with:range)] = color }
    verify(tokens["DIV"] == .systemPurple && tokens["title"] == .systemBlue && tokens["\"a > b\""] == .systemRed && tokens["<!-- </DIV> -->"] == .systemGreen)
    doc.language = .html
    t.string = source
    t.cursor(1)
    t.matchPair(nil)
    verify(t.selectedRange().location == s.range(of:"</div>",options:.backwards).location)
    t.selectPair(nil)
    verify(t.selectedRange().length == s.length)
    t.toggleLineComment(nil)
    verify(t.string == source)
    t.setSelectedRange(s.range(of:"中文🙂"))
    t.toggleLineComment(nil)
    verify(t.string.contains("<!--中文🙂-->"))
    t.toggleLineComment(nil)
    verify(t.string == source)
    doc.switchMode(1)
    t.cursor(s.range(of:"<div>").location)
    t.undoManager?.removeAllActions()
    t.normal("d"); t.normal("%")
    verify(t.string == source.replacingOccurrences(of:"<div>中文🙂</div>",with:""))
    t.undoManager?.undo()
    verify(t.string == source)
    let xml = "<ns:root>\n<![CDATA[</ns:root>]]>\n<item a='>'/>\n</ns:root>" as NSString
    verify(Markup.pair(xml,point:2,html:false)?.area.length == xml.length)
    verify(Markup.pair("<A></a>",point:0,html:false) == nil)
    let symbols = SymbolIndex.scan(xml,language:.xml)
    verify(symbols.map(\.name) == ["ns:root","item"] && symbols.last?.line == 3)
    let server = MCPServer(snapshot:source,language:.html)
    _ = server.handle(#"{"jsonrpc":"2.0","id":1,"method":"initialize"}"#)
    let response = server.handle(#"{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"document_symbols","arguments":{"start":3,"query":"div"}}}"#)!
    let content = (response["result"] as! Object)["content"] as! [[String:String]]
    let result = try JSONSerialization.jsonObject(with:Data(content[0]["text"]!.utf8)) as! Object
    let hits = result["symbols"] as! [Object]
    verify(hits.count == 1 && hits[0]["line"] as? Int == 3)
    doc.switchMode(0)
    t.string = "<sec"
    t.cursor(4)
    verify(CompletionRequest(t,automatic:false)?.matches().contains(where:{ $0.word == "section" }) == true)
    print("PASS MARKUP HTML, XML/SVG detection, colors, quoted >, nested tags, CDATA, comments, completion, Vim d%, undo, MCP symbols")
}

func testTypedTags() {
    let d = Note()
    d.makeWindowControllers()
    defer { d.close() }
    let t = d.editor!
    d.language = .html
    let e = NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:.shift,timestamp:0,windowNumber:t.window!.windowNumber,context:nil,characters:">",charactersIgnoringModifiers:">",isARepeat:false,keyCode:47)!
    let start = "<Section title='a > b'"
    t.string = start
    t.cursor(t.backing.length)
    t.undoManager?.removeAllActions()
    t.keyDown(with:e)
    verify(t.string == start + "></Section>" && t.selectedRange().location == start.utf16.count+1)
    t.undoManager?.undo()
    verify(t.string == start)
    for value in ["<BR","<item/","<!-- <test","</a","<p title='","<![CDATA[<test"] {
        t.string = value
        t.cursor(t.backing.length)
        verify(!t.closeTypedTag() && t.string == value)
    }
    t.string = "<p\n  </P>"
    t.cursor(2)
    verify(!t.closeTypedTag())
    d.language = .xml
    t.string = "<ns:item"
    t.cursor(t.backing.length)
    t.keyDown(with:e)
    verify(t.string == "<ns:item></ns:item>")
    t.string = "<root"
    t.insertText(">",replacementRange:NSRange(location:5,length:0))
    verify(t.string == "<root>")
    print("PASS TAG INPUT keyboard, caret, undo, HTML void, XML namespace, existing closer, comments, CDATA, literal edits")
}

func testTagObjects() {
    let d = Note()
    d.fileURL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".html")
    d.makeWindowControllers()
    defer { d.close() }
    let t = d.editor!
    t.string = "<section"
    t.cursor(8)
    verify(d.language == .automatic && t.closeTypedTag() && t.string == "<section></section>")
    d.switchMode(1)
    let inner = "<div title='>'>文字🙂</DIV>"
    let source = "<DIV>\r\n" + inner + "<br></div>"
    func run(_ keys:String) {
        t.vim.reset()
        t.string = source
        t.cursor((source as NSString).range(of:"文字").location)
        t.undoManager?.removeAllActions()
        for key in keys { t.normal(String(key)) }
    }
    run("vit")
    verify(t.backing.substring(with:t.selectedRange()) == "文字🙂")
    run("vat")
    verify(t.backing.substring(with:t.selectedRange()) == inner)
    run("dit")
    verify(t.string == source.replacingOccurrences(of:"文字🙂",with:""))
    t.undoManager?.undo()
    verify(t.string == source)
    run("dat")
    verify(t.string == "<DIV>\r\n<br></div>")
    run("2dit")
    verify(t.string == "<DIV></div>")
    run("3dat")
    verify(t.string == source)
    t.string = "<b></b>"
    t.cursor(3)
    for key in "cit" { t.normal(String(key)) }
    verify(t.vim.insert && t.selectedRange().location == 3 && t.string == "<b></b>")
    print("PASS TAG OBJECTS automatic HTML, vit/vat, dit/dat, count, undo, empty cit")
}
