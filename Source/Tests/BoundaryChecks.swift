import Cocoa

func testBoundarySearch() throws {
    let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at:file) }
    var checked = 0, crossed = 0
    func compare(_ pages:PagedFile,_ spec:SearchSpec) throws {
        var all = "",starts = [Int](),parts = [String]()
        for i in 0..<pages.count {
            let s = try pages.page(i)
            parts.append(s)
            starts.append(all.utf16.count)
            all += s
        }
        let expected = try spec.compile().matches(in:all,range:NSRange(location:0,length:all.utf16.count)).map(\.range)
        let task = try SearchTask(spec)
        try task.scanPages(pages,identity:UUID(),version:123,title:"sample")
        let actual = task.result.hits.map { h -> NSRange in
            let i = h.page!
            verify(NSMaxRange(h.range) <= parts[i].utf16.count && h.range.length > 0)
            let pos = LineMap().position(parts[i] as NSString,at:h.range.location)
            verify(pos.0 == h.line && pos.1 == h.column)
            if h.continuation > 0 { crossed += 1 }
            return NSRange(location:starts[i]+h.range.location,length:h.range.length+h.continuation)
        }
        if expected != actual { print("BOUNDARY mismatch",spec,expected.prefix(4),actual.prefix(4)) }
        verify(expected == actual && expected.count == task.result.total && task.result.files == pages.count)
        checked += 1
    }
    for enc in Encoding.allCases {
        for text in [String(repeating:"a",count:257),String(repeating:"ab🙂日本 abc DEF Straße x\r\n",count:17)] {
            try enc.encode(text).write(to:file)
            let pages = try PagedFile(url:file,block:32)
            for query in ["aaa",String(repeating:"a",count:73),"x\r\nab🙂","日本","STRASSE","abc","a","def","ab🙂日本 abc DEF Straße x\r\nab"] {
                for sensitive in [true,false] {
                    for words in [true,false] {
                        try compare(pages,SearchSpec(query:query,sensitive:sensitive,words:words))
                    }
                }
            }
            try compare(pages,SearchSpec(query:"x\\r\\nab",mode:.extended))
            pages.modified()
            _ = try pages.switchTo(1,contents:"first prefix ")
            pages.modified()
            _ = try pages.switchTo(2,contents:"")
            pages.modified()
            try compare(pages.snapshot("suffix END " ),SearchSpec(query:"prefix suffix",words:true))
        }
    }
    let big = String(repeating:"a",count:65536)+"AB"
    for sensitive in [true,false] {
        let task = try SearchTask(SearchSpec(query:"ab",sensitive:sensitive))
        try task.scan(SearchSource(big))
        verify(task.result.total == (sensitive ? 0:1))
    }
    let boundary = String(repeating:"a",count:8191)+"A"+"Z"+String(repeating:"b",count:8192)
    try Encoding.utf8.encode(boundary).write(to:file)
    let fast = try PagedFile(url:file,block:8192)
    try compare(fast,SearchSpec(query:"AZ",sensitive:true))
    try compare(fast,SearchSpec(query:"ZZ",sensitive:true))
    try compare(fast,SearchSpec(query:"az"))
    verify(crossed > 20)
    print("PASS BOUNDARY",checked,"full ICU differential searches;",crossed,"cross-page hits, UTF8/BOM/LE/BE, empty patch, unsaved pages")
}
