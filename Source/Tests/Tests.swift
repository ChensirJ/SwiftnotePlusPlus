import Cocoa
func testEditor() throws {
    testSelectionCodec()
    testRangeSort()
    testExLines()
    testVimMotions()
    testJoinCommands()
    testBookmarkEditing()
    testMap()
    testSyntax()
    testScriptLiterals()
    testScriptPairs()
    try testOpenTypes()
    try testRecentMenu()
    try testReopen()
    try testDuplicateBuffer()
    try testSaveAll()
    testFileLocations()
    try testSwitcher()
    try testPrinting()
    try testFormats()
    try testNullSaveGuard()
    try testTransportEOF()
    try testContext()
    try testStatistics()
    testFastCounts()
    try testMCPPositions()
    try testMCP()
    try testSmartHighlight()
    try testInvisibles()
    try testPaintReuse()
    try testLocations()
    try testVimOptions()
    testSubstitute()
    testVimMarks()
    try testEmacsArguments()
    try testSettings()
    try testRegisters()
    try testTranspose()
    try testParagraphs()
    try testEditing()
    try testWriteQuit()
    try testSearch()
    try testWordSearch()
    try testFolderFilters()
    try testSearchDisplay()
    try testResultTable()
    try testMulti()
    try testRectangle()
    try testSeries()
    try testExplorer()
    try testFold()
    try testFoldAll()
    try testObjects()
    try testSymbols()
    try testLanguageSupport()
    try testMarkup()
    try testMarkdown()
    testReaderNavigation()
    testPanelIndex()
    testMarkdownTasks()
    testLists()
    testTypedTags()
    testTagObjects()
    try testRowTools()
    testNumericSort()
    testColumnSort()
    try testBoundarySearch()
    try testWorkspace()
    try testMacros()
    try testMacroFiles()
    try testIndentation()
    try testCompletion()
    try testPaged()
    let doc = try NSDocumentController.shared.makeUntitledDocument(ofType:"public.text") as! Note
    let input = Data("\u{feff}中文🙂\r\nabc".utf8)
    try doc.read(from:input,ofType:"public.text")
    doc.makeWindowControllers()
    let result = try doc.data(ofType:"public.text")
    verify(result == input)
    let t = doc.windowControllers.first!.window!.firstResponder as! Editor
    print("Geometry",t.frame,t.visibleRect,t.textContainerOrigin,t.textContainer!.containerSize)
    let root = t.window!.contentView!
    let viewport = t.convert(t.visibleRect,to:root)
    let crop = NSRect(x:viewport.minX,y:viewport.maxY-100,width:220,height:100)
    let rep = root.bitmapImageRepForCachingDisplay(in:crop)!
    root.cacheDisplay(in:crop,to:rep)
    var ink = 0
    let background = rep.colorAt(x:2,y:2)!
    for y in 0..<rep.pixelsHigh {
        for x in 0..<rep.pixelsWide where rep.colorAt(x:x,y:y)! != background { ink += 1 }
    }
    print("Rendered glyph pixels",ink)
    verify(ink > 100)
    let rows = doc.gutter.rows().map { $0.0 }
    verify(rows == [1,2])
    print("PASS visible gutter rows",rows)
    t.setSelectedRange(NSRange(location:0,length:0))
    verify(doc.offset(line:2) == 6)
    t.normal("x")
    verify(doc.offset(line:2) == 5)
    print("PASS incremental line index")
    verify(t.string.hasPrefix("文"))
    t.mode = 2
    let event = NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:.control,timestamp:0,windowNumber:t.window!.windowNumber,context:nil,characters:"\u{5}",charactersIgnoringModifiers:"e",isARepeat:false,keyCode:14)!
    t.keyDown(with:event)
    verify(t.selectedRange().location == 3)
    print("PASS Emacs C-e")
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+".txt")
    try doc.write(to:url,ofType:"public.text")
    defer { try? FileManager.default.removeItem(at:url) }
    let check = try Data(contentsOf:url)
    verify(check == Data("\u{feff}文🙂\r\nabc".utf8))
    print("PASS disk write")
    print("PASS UTF8 BOM CRLF + Vim x")
    let sample = Data(String(repeating:"let value = 123 // sample\n",count:400000).utf8)
    let start = CFAbsoluteTimeGetCurrent()
    let reused = SharedEditor(doc)
    verify(reused.disconnect(documents:[doc],openedHere:false) == nil && reused.preserved == .reused)
    let other = Note()
    try other.read(from:sample,ofType:"public.text")
    let decoded = CFAbsoluteTimeGetCurrent()
    other.makeWindowControllers()
    other.paint()
    print(sample.count,"bytes; decode ms",(decoded-start)*1000,"through initial layout + paint ms",(CFAbsoluteTimeGetCurrent()-start)*1000)
    let timer = DispatchTime.now().uptimeNanoseconds
    verify(other.offset(line:400001) == sample.count)
    let indexed = DispatchTime.now().uptimeNanoseconds
    let large = other.windowControllers.first!.window!.firstResponder as! Editor
    for i in 0..<10 {
        large.textStorage!.replaceCharacters(in:NSRange(location:0,length:0),with:"中🙂\r\n")
        verify(other.offset(line:400002+i) == sample.count+5*(i+1))
    }
    print("index 400k ms",Double(indexed-timer)/1e6,"10 prepend + last-line lookups ms",Double(DispatchTime.now().uptimeNanoseconds-indexed)/1e6)
}

func testMap() {
    let map = LineMap()
    let s = NSMutableString(string:String(repeating:"a",count:16383)+"\r\n🙂\n"+String(repeating:"中\nab\r",count:9000))
    var seed: UInt64 = 17
    func pick(_ n:Int) -> Int {
        seed = seed &* 6364136223846793005 &+ 1
        return Int((seed >> 32) % UInt64(n))
    }
    func check() {
        let units = Array((s as String).utf16)
        var expected = [0]
        for (i,u) in units.enumerated() {
            if u == 13 && i+1 < units.count && units[i+1] == 10 { continue }
            if [10,13,0x85,0x2028,0x2029].contains(u) { expected.append(i+1) }
        }
        verify(map.offset(s,line:expected.count+1) == nil)
        for _ in 0..<100 {
            let i = pick(expected.count)
            verify(map.offset(s,line:i+1) == expected[i])
            verify(map.position(s,at:expected[i]) == (i+1,1))
            let end = i+1 < expected.count ? expected[i+1]-1 : units.count
            verify(map.position(s,at:end) == (i+1,end-expected[i]+1))
        }
    }
    check()
    for step in 0..<300 {
        let pos = step == 0 ? 16384 : pick(s.length+1)
        let length = min(s.length-pos,pick(50))
        let range = s.rangeOfComposedCharacterSequences(for:NSRange(location:pos,length:length))
        let value = ["\r","\n","中🙂\r\n","","\u{85}","\u{2028}","abc"][pick(7)]
        s.replaceCharacters(in:range,with:value)
        map.edited(s,range:NSRange(location:range.location,length:value.utf16.count),delta:value.utf16.count-range.length)
        check()
    }
    let size = s.length
    s.setString("")
    map.edited(s,range:NSRange(location:0,length:0),delta:-size)
    check()
    print("PASS line map: 300 differential edits, CRLF boundary, clear")
}

func testSyntax() {
    for language in Language.allCases {
        language.highlight("if let x = 12 // abc") { _,_ in }
    }
    for (name,expected,code,word) in [
        (".vimrc",Language.vim,"\" let\nset number\nlet x = 'a'","set"),
        ("init.el",Language.lisp,"; defun\n(defun hi () (message \"hello\"))","defun"),
        ("demo.sql",Language.sql,"-- from\nSELECT 'hello'","SELECT")
    ] {
        let lang = Language.detect(URL(fileURLWithPath:name))
        verify(lang == expected)
        var tokens = [(String,NSColor)]()
        lang.highlight(code) { r,c in tokens.append(((code as NSString).substring(with:r),c)) }
        verify(tokens.first?.1 == .systemGreen && tokens[1].0 == word && tokens[1].1 == .systemPurple)
        verify(tokens.last?.1 == .systemRed)
    }
    print("PASS language detection and tokens: .vimrc, init.el, SQL")
}

func testOpenTypes() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:false)
    defer { try? FileManager.default.removeItem(at:dir) }
    for name in [".vimrc","test.vim","init.el","demo.swift","README.md","test.py","data.json","hello.txt"] {
        let url = dir.appendingPathComponent(name)
        let bytes = Data("abc\n".utf8)
        try bytes.write(to:url)
        let controller = NSDocumentController.shared
        let type = try controller.typeForContents(of:url)
        let supported = controller.documentClass(forType:type) != nil
        verify(supported)
        print(name,type,supported)
        if supported {
            let note = try controller.makeDocument(withContentsOf:url,ofType:type)
            let back = try note.data(ofType:type)
            verify(bytes == back)
            note.close()
        }
    }
}

func testFormats() throws {
    let sample = "abc🙂\r\n中文\r\n"
    for format in Encoding.allCases {
        let encoded = try format.encode(sample)
        let (actual,value) = try Encoding.decode(encoded)
        verify(format == actual && sample == value)
    }
    for invalid in [Data([255,254,0]), Data([0,0]), Data([0xff])] {
        verify((try? Encoding.decode(invalid)) == nil)
    }
    let note = Note()
    try note.read(from:Encoding.le.encode(sample),ofType:"public.text")
    note.makeWindowControllers()
    let editor = note.windowControllers[0].window!.firstResponder as! Editor
    editor.setSelectedRange(NSRange(location:0,length:0))
    editor.insertNewline(nil)
    verify(editor.string == "\r\n"+sample)
    let item = NSMenuItem()
    item.tag = 0
    note.chooseEnding(item)
    note.chooseEncoding(item)
    let saved = try note.data(ofType:"public.text")
    verify(saved == Data("\nabc🙂\n中文\n".utf8))
    print("PASS UTF-8/BOM, UTF-16LE/BE, CRLF Return, LF conversion, malformed input")
}

func testMCP() throws {
    let path = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+".txt")
    let original = Data("alpha\r\n旧🙂\r\nbeta".utf8)
    try original.write(to:path)
    defer { try? FileManager.default.removeItem(at:path) }
    let doc = try docs.makeDocument(withContentsOf:path,ofType:"public.plain-text") as! Note
    doc.makeWindowControllers()
    let editor = doc.editor!
    func disconnect(_ all:[NSDocument],owned:Bool = true) -> Note? {
        SharedEditor(doc).disconnect(documents:all,openedHere:owned)
    }
    verify(disconnect([doc]) === doc && doc.sharing == nil)
    verify(disconnect([doc],owned:false) == nil)
    let other = Note()
    verify(disconnect([doc,other]) == nil && disconnect([other]) == nil)
    let multiple = SharedEditor(doc)
    verify(multiple.disconnect(documents:[doc,other],openedHere:true) == nil && multiple.preserved == .otherDocuments)
    other.close()
    let revoked = SharedEditor(doc)
    doc.stopSharing(nil)
    verify(revoked.disconnect(documents:[doc],openedHere:true) == nil)
    verify(revoked.preserved == .revoked)
    let old = SharedEditor(doc)
    let current = SharedEditor(doc)
    verify(old.disconnect(documents:[doc],openedHere:true) == nil && doc.sharing === current)
    verify(old.preserved == .replaced)
    current.stop()
    doc.updateChangeCount(.changeDone)
    let dirty = SharedEditor(doc)
    verify(dirty.disconnect(documents:[doc],openedHere:true) == nil && dirty.preserved == .unsaved)
    doc.updateChangeCount(.changeCleared)
    let session = SharedEditor(doc)
    let server = MCPServer(session:session)
    func request(_ method:String, _ params:Object = [:]) -> Object {
        let msg:Object = ["jsonrpc":"2.0","id":17,"method":method,"params":params]
        let data = try! JSONSerialization.data(withJSONObject:msg)
        return server.handle(String(decoding:data,as:UTF8.self))!
    }
    func call(_ name:String,_ arguments:Object = [:],error:Bool = false) -> String {
        let response = request("tools/call",["name":name,"arguments":arguments])
        let result = response["result"] as! Object
        verify((result["isError"] as? Bool) == error)
        return (result["content"] as! [[String:String]])[0]["text"]!
    }
    func replacement() -> Object {
        let result = call("get_selection")
        let selection = try! JSONSerialization.jsonObject(with:Data(result.utf8)) as! Object
        verify(selection["text"] as? String == "旧🙂")
        return ["token":selection["token"]!,"expected":"旧🙂","text":"新📝"]
    }
    verify(request("tools/list")["error"] != nil)
    _ = request("initialize")
    verify(server.handle(#"{"jsonrpc":"2.0","method":"notifications/initialized"}"#) == nil)
    let listed = request("tools/list")["result"] as! Object
    let tools = listed["tools"] as! [Object]
    verify(tools.count == 11 && tools.contains { $0["name"] as? String == "count_text" })
    func stats() -> Object {
        try! JSONSerialization.jsonObject(with:Data(call("document_statistics").utf8)) as! Object
    }
    let initialStats = stats()
    verify(initialStats["revision"] as? String == "0")
    verify(request("tools/call",["name":"document_statistics","arguments":["path":"other"]])["error"] != nil)
    verify(call("read_lines",["start":2]) == "2: 旧🙂\n3: beta")
    for invalid in [["start":true] as Object,["path":"other.txt"],["start":0]] {
        verify(request("tools/call",["name":"read_lines","arguments":invalid])["error"] != nil)
    }
    _ = call("get_selection",error:true)
    let range = NSRange(location:7,length:3)
    editor.setSelectedRange(range)
    let stale = replacement()
    editor.setSelectedRange(NSRange(location:0,length:1))
    editor.setSelectedRange(range)
    _ = call("replace_selection",stale,error:true)
    var wrong = replacement()
    wrong["expected"] = "wrong"
    _ = call("replace_selection",wrong,error:true)
    let edit = replacement()
    let manager = doc.undoManager!
    verify(editor.undoManager === manager)
    _ = call("replace_selection",edit)
    // NSDocument marks changes when the event undo group closes.
    let deadline = Date().addingTimeInterval(0.3)
    while manager.groupingLevel > 0 && Date() < deadline {
        RunLoop.main.run(until:Date().addingTimeInterval(0.01))
    }
    verify(manager.groupingLevel == 0)
    verify(doc.isDocumentEdited)
    verify(call("read_lines",["query":"新"]) == "2: 新📝")
    _ = call("search_text",["query":"旧","revision":"0"],error:true)
    _ = call("count_text",["query":"旧","revision":"0"],error:true)
    let counted = try! JSONSerialization.jsonObject(with:Data(call("count_text",["query":"新📝"]).utf8)) as! Object
    verify(counted["count"] as? Int == 1 && Set(counted.keys) == ["count","revision","totalUTF16"])
    let fresh = try! JSONSerialization.jsonObject(with:Data(call("search_text",["query":"新📝","wholeWord":true,"caseSensitive":false]).utf8)) as! Object
    verify((fresh["matches"] as! [[String:Int]]) == [["line":2,"column":1,"offset":7,"length":3]])
    _ = call("document_statistics",["revision":"0"],error:true)
    let updatedStats = stats()
    verify(updatedStats["revision"] as? String != initialStats["revision"] as? String)
    verify(updatedStats["characters"] as? Int == editor.string.count)
    _ = call("document_info",["revision":"0"],error:true)
    _ = call("resolve_position",["line":2,"revision":"0"],error:true)
    _ = call("read_context",["offset":7,"revision":"0"],error:true)
    verify(call("read_context",["offset":7,"before":0,"after":0]).contains("新📝"))
    _ = call("read_range",["revision":"0"],error:true)
    verify(call("read_range",["offset":7,"length":3]).contains("新📝"))
    editor.setSelectedRange(range)
    _ = call("replace_selection",edit,error:true)
    let disk = try Data(contentsOf:path)
    verify(original == disk)
    editor.undoManager?.undo()
    verify(call("read_lines",["query":"旧"]) == "2: 旧🙂")
    verify(session.disconnect(documents:[doc],openedHere:true) == nil)
    verify(session.preserved == .changed)
    print("PASS MCP EOF: owned clean window only; preserve reused, multiple, revoked, replaced, dirty and edited-then-undone sessions")
    _ = call("read_lines",error:true)
    _ = call("read_context",["offset":0],error:true)
    _ = call("read_range",error:true)
    _ = call("document_symbols",error:true)
    verify(doc.sharing == nil)
    doc.close()
    print("PASS MCP: handshake, read, scope, stale token, exact selection, replacement, replay, no disk write, undo, stop")
}

func verify(_ passed:Bool, file:StaticString = #fileID, line:UInt = #line) {
    guard passed else {
        fputs("FAIL \(file):\(line)\n",stderr)
        exit(1)
    }
}
