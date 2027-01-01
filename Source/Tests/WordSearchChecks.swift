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
    var exactChecks = 0
    for pattern in ["中","中文","🙂","🙂中","中🙂中","aaaab","é","e\u{301}","\u{301}","文\r\n","[x]",#"\n"#,"\u{0}"] {
        for mode in [SearchSpec.Mode.literal,.extended] {
            let spec = SearchSpec(query:pattern,mode:mode,sensitive:true)
            let reference = try spec.compile()
            let task = try SearchTask(spec)
            let count = try SearchTask(spec,countOnly:true)
            for padding in [0,1,16381,16382,16383,16384,32767] {
                let text = "x" + String(repeating:"a",count:padding) + "🙂中文\r\n中🙂中🙂中aaaabé e\u{301} [x]\u{0}"
                for start in [0,1] {
                    let range = NSRange(location:start,length:text.utf16.count-start)
                    let expected = reference.matches(in:text,options:[.withTransparentBounds,.withoutAnchoringBounds],range:range).map(\.range)
                    let before = task.result.hits.count
                    let input = SearchSource(text,range:range)
                    try task.scan(input)
                    try count.scan(input)
                    verify(task.result.hits.dropFirst(before).map(\.range) == expected)
                    verify(count.result.total == task.result.total && count.result.hits.isEmpty)
                    exactChecks += 1
                }
            }
        }
    }
    var foldedChecks = 0
    let samples = ["中文中文。中文？📖中👩‍💻𠀀", "k K K s S ſ ß SS Straße STRASSE Σ σ ς Ａ ａ",
                   "中a 中A 中文\t📖\r\n中文？", String(repeating:"中",count:16383)+"📖中中文"]
    for query in ["中文","中文？","📖中","中👩‍💻","𠀀","。","👩‍💻","中a","k","ss","s","straße","σ","Ａ",#"\t📖"#] {
        for words in [true,false] {
            let spec = SearchSpec(query:query,mode:.extended,sensitive:false,words:words)
            let reference = try spec.compile()
            let task = try SearchTask(spec)
            for text in samples {
                for start in [0,1] {
                    let area = NSRange(location:start,length:text.utf16.count-start)
                    let expected = reference.matches(in:text,options:[.withTransparentBounds,.withoutAnchoringBounds],range:area).map(\.range)
                    let before = task.result.hits.count
                    try task.scan(SearchSource(text,range:area))
                    verify(task.result.hits.dropFirst(before).map(\.range) == expected)
                    foldedChecks += 1
                }
            }
        }
    }
    verify(SearchTask.caseInvariantLiteral("中文 123，📖👩‍💻"))
    verify(!SearchTask.caseInvariantLiteral("中文ß") && !SearchTask.caseInvariantLiteral("中文k"))
    print("PASS DEFAULT UNICODE ICU comparisons",foldedChecks,"CJK, ZWJ, supplementary planes and case-fold fallback")
    let longQuery = String(repeating:"文",count:35000)+"中"
    let longTask = try SearchTask(SearchSpec(query:longQuery,sensitive:true))
    try longTask.scan(SearchSource("🙂"+longQuery))
    verify(longTask.result.hits.map(\.range) == [NSRange(location:2,length:35001)])
    print("PASS EXACT UTF16 ICU comparisons",exactChecks,"split surrogate, CRLF, combining marks, selection, count and multi-block needle")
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
