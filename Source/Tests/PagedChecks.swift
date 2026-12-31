import Cocoa

private func waitUndo() {
    RunLoop.main.run(until:Date().addingTimeInterval(0.04))
}

func testPaged() throws {
    let fs = FileManager.default
    let dir = fs.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try fs.createDirectory(at:dir,withIntermediateDirectories:false)
    defer { try? fs.removeItem(at:dir) }
    let file = dir.appendingPathComponent("unicode.txt")
    let save = dir.appendingPathComponent("export.txt")
    for (n,sample) in [
        String(repeating:"中文🙂界👨‍👧",count:99),
        String(repeating:String(repeating:"x",count:31)+"\r\n",count:48),
        String(repeating:"\u{feff}ab日本語\n",count:89)
    ].enumerated() {
        let bytes = try Encoding.bom.encode(sample)
        try bytes.write(to:file)
        let reader = try PagedFile(url:file,block:32,allowClone:n != 1)
        verify(reader.bom)
        var combined = ""
        for i in 0..<reader.count {
            let text = try reader.page(i)
            verify(!(combined.last == "\r" && text.first == "\n"))
            combined.append(text)
        }
        verify(combined.utf8.elementsEqual(sample.utf8))
        let first = try reader.page(0)
        let last = try reader.switchTo(reader.count-1,contents:first)
        reader.modified()
        let changed = "改\n"+last
        let page = try reader.switchTo(0,contents:changed)
        verify(page == first)
        reader.modified()
        try reader.commit("NEW"+first)
        let start = try reader.interval(reader.count-1).lowerBound
        var expected = bytes
        expected.insert(contentsOf:Data("改\n".utf8),at:start)
        expected.insert(contentsOf:Data("NEW".utf8),at:3)
        try reader.write(to:save)
        let actual = try Data(contentsOf:save)
        verify(actual == expected)
        let untouched = try Data(contentsOf:file)
        verify(untouched == bytes)
        try reader.write(to:file)
        let overwritten = try Data(contentsOf:file)
        verify(overwritten == expected)
    }
    print("PASS paging: BOM, CRLF, UTF8 edges, copy fallback, sparse variable patches, Save As, repeated save")
    // UTF-16
    let wide = String(repeating:"0123456789abcde🙂中\u{feff}👨‍👧",count:200) + String(repeating:"long text 文字\r\n",count:80)
    for codec in [Encoding.le,.be,.le32,.be32] {
        let data = try codec.encode(wide)
        try data.write(to:file)
        let reader = try PagedFile(url:file,block:32)
        var combined = ""
        for n in 0..<reader.count {
            let page = try reader.page(n)
            verify(!(combined.last == "\r" && page.first == "\n"))
            combined += page
        }
        verify(wide.utf8.elementsEqual(combined.utf8))
        reader.modified()
        let start = try reader.page(0)
        try reader.commit("改🙂"+start)
        try reader.write(to:save)
        let expected = try codec.encode("改🙂"+wide)
        let bytes = try Data(contentsOf:save)
        verify(bytes == expected)
    }
    verify((try? Encoding.le.decodeBody(Data([0,216]))) == nil)
    print("PASS UTF16 LE and BE paging, surrogate pairs, CRLF, interior FEFF, variable edit, malformed rejected")
    for format in [Encoding.le32,.be32] {
        let source = "A🙂中\r\n\u{feff}\u{10FFFF}"
        let body = source.data(using:format.codec)!
        verify(format.body(source) == body)
        let (codec,text) = try Encoding.decode(Data(format.prefix)+body)
        verify(codec == format && text.utf8.elementsEqual(source.utf8))
        for value:UInt32 in [0,0xd800,0xdfff,0x110000,0xffffffff] {
            var word = format == .le32 ? value.littleEndian : value.bigEndian
            let bad = Data(format.prefix) + withUnsafeBytes(of:&word) { Data($0) }
            verify((try? Encoding.decode(bad)) == nil)
        }
        for n in 1...3 {
            let short = Data(format.prefix) + body.dropLast(n)
            try short.write(to:file)
            verify((try? Encoding.decode(short)) == nil && (try? PagedFile(url:file,block:32)) == nil)
        }
    }
    print("PASS UTF32 BOM priority, both byte orders, Foundation byte parity, paging, save, invalid scalars and truncation")
    var damaged = Data(repeating:65,count:96)
    damaged[71] = 255
    try damaged.write(to:file)
    let broken = try PagedFile(url:file,block:32)
    let first = try broken.page(0)
    verify((try? broken.switchTo(2,contents:first)) == nil)
    verify(broken.current == 0)
    print("PASS failed page decode leaves original page active")
    try testPagedDocument(dir)
}

private func testPagedDocument(_ dir:URL) throws {
    let url = dir.appendingPathComponent("paged.txt")
    let fs = FileManager.default
    let mb = ProcessInfo.processInfo.environment["SWIFTNOTE_GB_TEST"] == "1" ? 1024 : 65
    verify(fs.createFile(atPath:url.path,contents:nil))
    let block = Data(String(repeating:"0123456789abcde\n",count:65536).utf8)
    verify(block.count == 1048576)
    try fs.setAttributes([.posixPermissions:0o740],ofItemAtPath:url.path)
    let handle = try FileHandle(forWritingTo:url)
    for _ in 0..<mb { try handle.write(contentsOf:block) }
    try handle.synchronize()
    try handle.close()
    var stats = rusage()
    getrusage(RUSAGE_SELF,&stats)
    let baseline = stats.ru_maxrss
    let start = DispatchTime.now().uptimeNanoseconds
    let doc = try docs.makeDocument(withContentsOf:url,ofType:"public.plain-text") as! Note
    docs.addDocument(doc)
    defer { doc.close() }
    guard let pages = doc.pages else { verify(false); return }
    verify(pages.size == mb*block.count)
    let opened = DispatchTime.now().uptimeNanoseconds
    doc.makeWindowControllers()
    doc.paint()
    guard let t = doc.editor else { verify(false); return }
    verify(t.backing.length == PagedFile.standardSize)
    verify(doc.pageBar != nil && pages.count == 2*mb)
    verify(!doc.canCopyLocation(file.items.first { $0.action == #selector(Note.copyFileLocation(_:)) && $0.tag == FileLocation.point.rawValue }!))
    verify(!doc.isDocumentEdited)
    let ready = DispatchTime.now().uptimeNanoseconds
    t.replace(NSRange(location:0,length:1),with:"A")
    waitUndo()
    verify(doc.isDocumentEdited)
    let last = pages.count-1
    let jump = DispatchTime.now().uptimeNanoseconds
    try doc.showPage(last)
    let arrived = DispatchTime.now().uptimeNanoseconds
    verify(!t.string.hasPrefix("A") && doc.isDocumentEdited && !t.undoManager!.canUndo)
    verify(pages.editedBytes == PagedFile.standardSize)
    t.replace(NSRange(location:t.backing.length-2,length:1),with:"Z")
    let token = doc.contentVersion
    let frozen = pages.snapshot(t.string)
    let lookup = try SearchTask(SearchSpec(query:"dZ",sensitive:true))
    let timer = DispatchTime.now().uptimeNanoseconds
    try lookup.scanPages(frozen,identity:doc.documentID,version:token,title:"paged.txt")
    verify(lookup.result.total == 1 && lookup.result.hits.first?.page == last)
    verify(lookup.result.hits.first?.line == 32768)
    print("PASS unsaved search across",pages.count,"pages ms",Double(DispatchTime.now().uptimeNanoseconds-timer)/1e6)
    waitUndo()
    try doc.showPage(0)
    verify(t.string.hasPrefix("A") && doc.isDocumentEdited)
    verify(doc.contentVersion == token)
    try doc.showPage(last)
    verify(t.string.hasSuffix("Z\n"))
    verify(pages.editedBytes == 2*PagedFile.standardSize)
    getrusage(RUSAGE_SELF,&stats)
    print("Paged",mb,"MiB, clone:",pages.cloned,"pages:",pages.count,
          "open ms",Double(opened-start)/1e6,"through hidden UI ms",Double(ready-start)/1e6,
          "jump incl. dirty commit ms",Double(arrived-jump)/1e6,"peak RSS before/after",baseline,stats.ru_maxrss)
    var done = false
    var failure:Error?
    let writeStart = DispatchTime.now().uptimeNanoseconds
    doc.save(to:url,ofType:"public.plain-text",for:.saveOperation) { error in
        failure = error
        done = true
    }
    let timeout = Date().addingTimeInterval(30)
    while !done && Date() < timeout { RunLoop.main.run(until:Date().addingTimeInterval(0.01)) }
    if let failure { throw failure }
    verify(done && !doc.isDocumentEdited)
    print("NSDocument save ms",Double(DispatchTime.now().uptimeNanoseconds-writeStart)/1e6,"clone:",pages.clonedOutput)
    let data = try FileHandle(forReadingFrom:url)
    defer { try? data.close() }
    for i in 0..<mb {
        try autoreleasepool {
            var reference = block
            if i == 0 { reference[0] = 65 }
            if i == mb-1 { reference[reference.count-2] = 90 }
            let actual = try data.read(upToCount:block.count)
            verify(actual == reference)
        }
    }
    let trailing = try data.read(upToCount:1)
    verify(trailing == nil || trailing?.isEmpty == true)
    let reopened = try PagedFile(url:url)
    let beginning = try reopened.page(0), ending = try reopened.page(last)
    verify(beginning.hasPrefix("A") && ending.hasSuffix("Z\n"))
    print("PASS",mb,"MiB real file, all bytes checked, save and reopen, edits retained across page changes")
    if mb == 65 {
        // Unequal length insert exercises the streaming fallback, including
        // edits retained in pages that are no longer on screen.
        let extra = "第二次保存🙂\r\n"
        t.replace(NSRange(location:t.backing.length,length:0),with:extra)
        waitUndo()
        try doc.showPage(3)
        done = false
        doc.save(to:url,ofType:"public.plain-text",for:.saveOperation) { error in
            failure = error
            done = true
        }
        let deadline = Date().addingTimeInterval(15)
        while !done && Date() < deadline { RunLoop.main.run(until:Date().addingTimeInterval(0.01)) }
        if let failure { throw failure }
        verify(done && !doc.isDocumentEdited && !pages.clonedOutput)
        let altered = try FileHandle(forReadingFrom:url)
        defer { try? altered.close() }
        for i in 0..<mb {
            try autoreleasepool {
                var expected = block
                if i == 0 { expected[0] = 65 }
                if i == mb-1 { expected[expected.count-2] = 90 }
                let data = try altered.read(upToCount:expected.count)
                verify(data == expected)
            }
        }
        let suffix = try altered.readToEnd()
        verify(suffix == Data(extra.utf8))
        let mode = try fs.attributesOfItem(atPath:url.path)[.posixPermissions] as? Int
        print("PASS streaming NSDocument second save retains patches and appends exact Unicode; permissions",mode ?? -1)
        verify(mode == 0o740)
    }
}
