import Foundation

func testWordSearch() throws {
    let cases = ["a... .ab...A", "xx aa AA aa_ 1aa aa1\r\naa", "a\tb\r\n\t\r\n\r\n", "ab ab ab abc.ab ab","_9.a.\u{0}a .", "中文 a AA ß a"]
    var compared = 0
    for mode in [SearchSpec.Mode.literal,.extended] {
        for pattern in ["a","aa","..","ab ab","_",#"\t"#,#"\r\n"#,".","9"] {
            for sensitive in [true,false] {
                let spec = SearchSpec(query:pattern,mode:mode,sensitive:sensitive,words:true)
                let reference = try spec.compile()
                let task = try SearchTask(spec)
                for text in cases {
                    let n = text.utf16.count
                    for start in 0...min(n,4) {
                        let area = NSRange(location:start,length:max(0,n-2*start))
                        let expected = reference.matches(in:text,options:[.withTransparentBounds,.withoutAnchoringBounds],range:area).map(\.range)
                        let before = task.result.hits.count
                        try task.scan(SearchSource(text,range:area))
                        verify(task.result.hits.dropFirst(before).map(\.range) == expected)
                        compared += 1
                    }
                }
            }
        }
    }
    let source = SearchSource(String(repeating:"let value = value_1 + VALUE;\n",count:200000))
    var results:[SearchOutput] = []
    var elapsed:[Double] = []
    for mode in [SearchSpec.Mode.regex,.literal] {
        let task = try SearchTask(SearchSpec(query:"value",mode:mode,words:true))
        let start = ProcessInfo.processInfo.systemUptime
        try task.scan(source)
        elapsed.append((ProcessInfo.processInfo.systemUptime-start)*1000)
        results.append(task.result)
    }
    verify(results.allSatisfy { $0.total == 400000 })
    verify(results[0].hits.map(\.range) == results[1].hits.map(\.range))
    print("PASS WORD SEARCH ICU comparisons",compared,"bytes",source.text.utf8.count,"400k hits, ICU ms",elapsed[0],"fast ms",elapsed[1])
}
