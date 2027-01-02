import Cocoa

func testSearch() throws {
    for s in ["aaaaaaa","ababaABaba","a.A_ \r\n.dot","AaABababABAa","Hello\r\nhello","abc🙂ABC"] {
        let count = s.utf16.count
        for query in ["a","aa","aba","ABAB","ababa","Hello",".","_","\r\n","ABC"] {
            for sensitive in [true,false] {
                let spec = SearchSpec(query:query,sensitive:sensitive)
                let input = SearchSource(s)
                let fast = try SearchTask(spec)
                try fast.scan(input)
                let baseline = try spec.compile().matches(in:s,range:NSRange(location:0,length:count)).map(\.range)
                verify(fast.result.hits.map(\.range) == baseline)
            }
        }
    }
    let restricted = try SearchTask(SearchSpec(query:"ab"))
    try restricted.scan(SearchSource("ab AB ab",range:NSRange(location:2,length:4)))
    verify(restricted.result.hits.map(\.range) == [NSRange(location:3,length:2)])
    print("PASS literal search: 120 comparisons against ICU + range restriction")
    let text = "one oneONE\r\nONE🙂\r\none.\n"
    let words = SearchSpec(query:"one",words:true)
    let task = try SearchTask(words)
    try task.scan(SearchSource(text))
    verify(task.result.hits.map(\.line) == [1,2,3])
    verify(task.result.hits.map(\.column) == [1,1,1])
    let ext = try SearchTask(SearchSpec(query:#"\r\n"#,mode:.extended))
    try ext.scan(SearchSource(text),replacement:#"\n"#)
    verify(ext.result.change == "one oneONE\nONE🙂\none.\n")
    let dollar = try SearchTask(SearchSpec(query:".",sensitive:true))
    try dollar.scan(SearchSource("a.b"),replacement:"$0")
    verify(dollar.result.change == "a$0b")
    let invalid = SearchSpec(query:"(",mode:.regex)
    verify((try? invalid.compile()) == nil)
    let zero = try SearchTask(SearchSpec(query:"(?=a)",mode:.regex))
    try zero.scan(SearchSource("aba"),replacement:"!")
    verify(zero.result.change == "!ab!a")
    let cancelled = try SearchTask(words)
    cancelled.job.cancel()
    do { try cancelled.scan(SearchSource(text)); verify(false) }
    catch is CancellationError {}
    let many = try SearchTask(SearchSpec(query:"x"))
    try many.scan(SearchSource(String(repeating:"x",count:5100)))
    verify(many.result.total == 5100 && many.result.hits.count == 5000)
    for spec in [SearchSpec(query:"x"),SearchSpec(query:"(?=x)",mode:.regex),SearchSpec(query:"🙂")] {
        let counter = try SearchTask(spec,countOnly:true)
        try counter.scan(SearchSource(String(repeating:"x🙂",count:5100)))
        verify(counter.result.total == 5100 && counter.result.hits.isEmpty && counter.result.change == nil)
    }
    print("PASS search literal, words, CRLF escapes, invalid regex, zero width, cancel, row cap")

    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let sub = dir.appendingPathComponent("sub")
    let fs = FileManager.default
    try fs.createDirectory(at:sub,withIntermediateDirectories:true)
    defer { try? fs.removeItem(at:dir) }
    let path = dir.appendingPathComponent("a.txt")
    try Data("one\r\nONE".utf8).write(to:path)
    try Encoding.le.encode("🙂one").write(to:sub.appendingPathComponent("b.md"))
    try Data("one".utf8).write(to:sub.appendingPathComponent("c.swift"))
    try Data([0,1,2]).write(to:dir.appendingPathComponent("bin.txt"))
    try fs.createSymbolicLink(at:dir.appendingPathComponent("link.txt"),withDestinationURL:path)
    let disk = try SearchTask(words)
    try disk.folder(dir,filters:"*.txt;*.md")
    verify(disk.result.total == 3 && disk.result.files == 2)
    verify(disk.result.hits.first(where:{$0.title == "sub/b.md"})?.column == 3)
    let folderCount = try SearchTask(words,countOnly:true)
    try folderCount.folder(dir,filters:"*.txt;*.md")
    verify(folderCount.result.total == disk.result.total && folderCount.result.hits.isEmpty &&
           folderCount.result.files == disk.result.files && folderCount.result.skipped == disk.result.skipped)
    let bytes = try Data(contentsOf:path)
    verify(bytes == Data("one\r\nONE".utf8))
    print("PASS folder search recursion, filters, UTF-16LE, emoji offsets, symlink/binary skipped, unchanged disk")

    let doc = try docs.makeUntitledDocument(ofType:"public.text") as! Note
    doc.makeWindowControllers()
    defer { doc.close() }
    let t = doc.editor!
    let original = "id:1\r\nid:2\r\nid:3"
    t.string = original
    t.undoManager?.removeAllActions()
    let src = doc.searchSource(NSRange(location:6,length:10))
    let pattern = SearchSpec(query:#"id:(\d+)"#,mode:.regex)
    let repl = try SearchTask(pattern)
    try repl.scan(src,replacement:"#$1")
    verify(repl.result.change == "#2\r\n#3")
    verify(doc.applySearch(repl.result,to:src))
    verify(t.string == "id:1\r\n#2\r\n#3")
    verify(!doc.applySearch(repl.result,to:src))
    RunLoop.main.run(until:Date().addingTimeInterval(0.06))
    t.undoManager?.undo()
    verify(t.string == original)
    var comparisons = 0
    for source in ["A aa aaa aA_ a\r\n","🙂中文a中🙂a e\u{301}","aa\u{0}a\r\n中文中文",
                   String(repeating:"-",count:16383)+"🙂中文"] {
        for needle in ["a","aa","🙂","中文",#"\r\n"#,"\u{301}","-x"] {
            for sensitive in [false,true] {
                for replacement in ["","$1🙂",#"\t"#] {
                    let input = SearchSource(source)
                    let spec = SearchSpec(query:needle,mode:.extended,sensitive:sensitive)
                    let task = try SearchTask(spec)
                    try task.scan(input,replacement:replacement)
                    let ref = try spec.compile()
                    let escaped = NSRegularExpression.escapedTemplate(for:SearchSpec.unescape(replacement))
                    let expected = ref.stringByReplacingMatches(in:source,range:input.range,withTemplate:escaped)
                    verify(task.result.change!.utf8.elementsEqual(expected.utf8))
                    verify(task.result.total == ref.numberOfMatches(in:source,range:input.range))
                    comparisons += 1
                }
            }
        }
    }
    let selected = doc.searchSource(NSRange(location:6,length:10))
    let literalTask = try SearchTask(SearchSpec(query:"id",words:true))
    try literalTask.scan(selected,replacement:"编号")
    verify(doc.applySearch(literalTask.result,to:selected))
    verify(t.string == "id:1\r\n编号:2\r\n编号:3")
    verify(!doc.applySearch(literalTask.result,to:selected))
    t.undoManager?.undo()
    verify(t.string == original)
    print("PASS FAST REPLACE ICU comparisons",comparisons,"deletion, literal dollar, Unicode, CRLF, selection, stale and undo")
    let marks = try SearchTask(pattern)
    try marks.scan(doc.searchSource())
    doc.markHits(marks.result.hits)
    verify(doc.bookmarks == [0,6,12])
    t.cursor(0)
    doc.toggleBookmark(nil)
    verify(doc.bookmarkedText() == "id:2\r\nid:3")
    t.replace(NSRange(location:0,length:0),with:"首行\r\n")
    verify(doc.bookmarks == [10,16])
    let item = NSMenuItem()
    t.cursor(0)
    doc.visitBookmark(item)
    verify(t.selectedRange().location == 10)
    item.tag = 1
    doc.visitBookmark(item)
    verify(t.selectedRange().location == 16)
    doc.clearBookmarks(nil)
    verify(doc.bookmarks.isEmpty)
    print("PASS selection capture substitution, stale revision rejection, single undo, bookmark movement + wrap")
    t.string = "A\r\n🙂\n中\rZ"
    doc.bookmarks = [0,6]
    doc.invertBookmarks(nil)
    verify(doc.bookmarks == [3,8])
    for mode in [0,1] {
        item.tag = mode
        t.undoManager?.removeAllActions()
        doc.filterBookmarks(item)
        let expected = mode == 0 ? "A\r\n中\r" : "🙂\nZ"
        let kept:Set<Int> = mode == 0 ? [] : [0,3]
        verify(t.string == expected && doc.bookmarks == kept)
        t.undoManager?.undo()
        verify(t.string == "A\r\n🙂\n中\rZ" && doc.bookmarks == [3,8])
        t.undoManager?.redo()
        verify(t.string == expected && doc.bookmarks == kept)
        t.undoManager?.undo()
    }
    doc.clearBookmarks(nil)
    doc.filterBookmarks(item)
    verify(t.string == "A\r\n🙂\n中\rZ")
    t.string = "A\rB\n\nZ"
    doc.bookmarks = [0,4,5]
    doc.filterBookmarks(item)
    verify(t.string == "A\r\nZ" && doc.bookmarks == [0,3])
    print("PASS bookmark inversion, remove/keep, mixed line endings, emoji, undo and redo with anchors")

    let large = SearchSource(String(repeating:"let value = 123 // sample\n",count:400000))
    let benchmark = try SearchTask(SearchSpec(query:"value",sensitive:true))
    let start = DispatchTime.now().uptimeNanoseconds
    try benchmark.scan(large)
    verify(benchmark.result.total == 400000)
    print("Search 10.4 MB / 400k matches (first 5000 previews) ms",Double(DispatchTime.now().uptimeNanoseconds-start)/1e6)
}

func testSearchDisplay() throws {
    let doc = try docs.makeUntitledDocument(ofType:"public.text") as! Note
    docs.addDocument(doc)
    doc.makeWindowControllers()
    defer { doc.close() }
    let t = doc.editor!
    t.string = "a = 1\nb = 2\nc = 3\n"
    let task = try SearchTask(SearchSpec(query:"="))
    let source = doc.searchSource()
    try task.scan(source)
    let panel = FindPanel.shared
    panel.finish(task.result,.list,source)
    verify(t.matches.count == 3)
    let root = t.window!.contentView!
    let bounds = root.bounds
    if let rep = root.bitmapImageRepForCachingDisplay(in:bounds) {
        root.cacheDisplay(in:bounds,to:rep)
        var count = 0
        for y in 0..<min(224,rep.pixelsHigh) {
            for x in 0..<min(360,rep.pixelsWide) {
                guard let color = rep.colorAt(x:x,y:y)?.usingColorSpace(.sRGB) else { continue }
                if color.redComponent-color.blueComponent > 0.08 && color.greenComponent > color.blueComponent { count += 1 }
            }
        }
        verify(count > 10)
        print("PASS visible highlight pixels",count)
    } else { verify(false) }
    t.cursor(0)
    let item = NSMenuItem()
    doc.nextMatch(item)
    verify(t.selectedRange() == NSRange(location:2,length:1))
    item.tag = 1
    doc.nextMatch(item)
    verify(t.selectedRange() == NSRange(location:14,length:1))
    t.replace(NSRange(location:0,length:1),with:"z")
    verify(t.matches.isEmpty)
    t.string = String(repeating:"let value = 123\n",count:6001)
    t.cursor(0)
    panel.present(doc,scope:0)
    panel.query.stringValue = "value"
    panel.mode.selectItem(at:0)
    panel.countButton.performClick(nil)
    let deadline = Date().addingTimeInterval(5)
    while panel.lastCount == nil && Date() < deadline {
        RunLoop.main.run(until:Date().addingTimeInterval(0.01))
    }
    verify(panel.lastCount == 6001 && panel.hits.isEmpty && t.matches.isEmpty && t.selectedRange().location == 0)
    if let path = ProcessInfo.processInfo.environment["SN_COUNT"], let host = panel.query.window?.contentView?.superview,
       let rep = host.bitmapImageRepForCachingDisplay(in:host.bounds) {
        host.layoutSubtreeIfNeeded()
        host.cacheDisplay(in:host.bounds,to:rep)
        try rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:path))
    }
    verify(panel.recent.first?.query == "value" && panel.history.isEnabled)
    panel.clearHistory()
    for i in 0..<23 { panel.remember(SearchSpec(query:String(i))) }
    verify(panel.recent.count == 20 && panel.recent.last?.query == "3")
    let spec = SearchSpec(query:"é",mode:.regex,sensitive:true,words:true,dotAll:true)
    panel.remember(spec)
    panel.remember(SearchSpec(query:"e\u{301}",mode:.regex,sensitive:true,words:true,dotAll:true))
    panel.remember(spec)
    panel.remember(SearchSpec(query:String(repeating:"a",count:4097)))
    verify(panel.recent[0].query.utf8.count == 2 && panel.recent[1].query.utf8.count == 3)
    verify(panel.recent[2].query == "22" && panel.history.numberOfItems == 23)
    panel.replacement.stringValue = "untouched"
    panel.history.menu!.performActionForItem(at:1)
    verify(panel.query.stringValue == "é" && panel.mode.indexOfSelectedItem == 2)
    verify(panel.sensitive.state == .on && panel.whole.state == .on && panel.dotAll.state == .on)
    verify(panel.replacement.stringValue == "untouched" && panel.scope.indexOfSelectedItem == 0)
    verify(panel.lastCount == nil && panel.hits.isEmpty)
    panel.history.menu!.performActionForItem(at:22)
    verify(panel.recent.isEmpty && !panel.history.isEnabled)
    panel.replacement.stringValue = ""
    panel.mode.selectItem(at:0)
    panel.sensitive.state = .off; panel.whole.state = .off; panel.dotAll.state = .off
    print("PASS SEARCH HISTORY native menu, bounds, exact Unicode, recall options, clear, scope isolation")
    panel.query.window?.close()
    print("PASS COUNT ONLY native button, 6001 results, zero previews, no editor mutation")
    print("PASS result navigation, wrap and highlight invalidation")
}
