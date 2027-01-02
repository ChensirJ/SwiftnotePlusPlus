import Cocoa
func testSymbols() throws {
    let cases:[(Language,String,String)] = [
        (.vim,"function! s:LocalName(x)","s:LocalName"),(.vim,"export def Parse()","Parse"),
        (.lisp,"(defun my-test/text (x)","my-test/text"),(.swift,"  public final class 示例 {","示例"),
        (.swift,"mutating func append()","append"),(.python,"async def hello():","hello"),
        (.js,"export async function readIt()","readIt"),(.shell,"listen() {","listen"),
        (.sql,"CREATE TABLE IF NOT EXISTS demo (","demo"),(.c,"static int run(int x) {","run")]
    for (lang,text,name) in cases {
        let s = ("//🙂\r\n"+text) as NSString
        let result = SymbolIndex.scan(s,language:lang)
        if result.first?.name != name { print("symbol error",text,result) }
        verify(result.first?.name == name && result.first?.line == 2 && result.first?.range == s.range(of:name))
    }
    let scripts:[(Language,[String],[String])] = [
        (.vim,["# class Fake","export abstract class Buffer","export interface Reader","export enum Kind",
               "  static def Parse()","  :command! -nargs=1 Build echo <args>","function! s:Old()"],
              ["Buffer","Reader","Kind","Parse","Build","s:Old"]),
        (.lisp,["; (defun fake ())","(cl-defmacro with-note (x))","(defalias 'sn-open #'open)",
                "(cl-defstruct (sn-note (:constructor create)) body)","(define-globalized-minor-mode sn-all sn-on setup)",
                "(defface sn-face nil \"x\")","(defun 示例 () nil)"],
               ["with-note","sn-open","sn-note","sn-all","sn-face","示例"])
    ]
    for (lang,lines,names) in scripts {
        let text = ("🙂\r\n"+lines.joined(separator:"\r\n")) as NSString
        let entries = SymbolIndex.scan(text,language:lang)
        verify(entries.map(\.name) == names)
        for (index,entry) in entries.enumerated() {
            verify(entry.line == index+3 && text.substring(with:entry.range) == names[index])
            verify(entry.column == (lines[index+1] as NSString).range(of:names[index]).location+1)
        }
        let page = SymbolIndex.scan(text,language:lang,query:names[2].uppercased(),start:5,limit:1)
        verify(page.first?.offset == entries[2].offset)
        verify(SymbolIndex.scan(text,language:lang,start:9).isEmpty)
    }
    print("PASS SCRIPT INDEX Vim9 classes, commands and methods, Lisp aliases and structures, UTF16, filtering and resume")
    let source = String(repeating:"x",count:1800)+"🙂中文\r\n"+(1...105).map{"func demo\($0)() {}"}.joined(separator:"\n")
    let server = MCPServer(snapshot:source,language:.swift)
    _ = server.handle(#"{"jsonrpc":"2.0","id":1,"method":"initialize"}"#)
    func call(_ name:String,_ args:Object,invalid:Bool = false) throws -> Object {
        let msg:Object = ["jsonrpc":"2.0","id":3,"method":"tools/call","params":["name":name,"arguments":args] as Object]
        let data = try JSONSerialization.data(withJSONObject:msg)
        let response = server.handle(String(decoding:data,as:UTF8.self))!
        if invalid {
            verify((response["error"] as? Object)?["code"] as? Int == -32602)
            return [:]
        }
        let result = response["result"] as! Object
        let raw = (result["content"] as! [[String:String]])[0]["text"]!
        return try JSONSerialization.jsonObject(with:Data(raw.utf8)) as! Object
    }
    let page = try call("document_symbols",[:])
    verify((page["symbols"] as! [Object]).count == 100 && page["nextStart"] as? Int == 102)
    let rest = try call("document_symbols",["start":102,"query":"DEMO"])
    verify((rest["symbols"] as! [Object]).count == 5 && rest["nextStart"] == nil)
    let part = try call("read_range",["offset":1799,"length":2])
    verify(part["nextOffset"] as? Int == 1800 && part["text"] as? String == "x")
    let tail = try call("read_range",["offset":1800,"length":6,"revision":"0"])
    verify(tail["text"] as? String == "🙂中文\r\n")
    for a:Object in [["offset":1801],["length":0],["length":65537],["offset":true],["path":"other"]] {
        _ = try call("read_range",a,invalid:true)
    }
    let cross = try call("search_text",["query":"🙂中文\r\nfunc"])
    verify((cross["matches"] as! [[String:Int]]) == [["line":1,"column":1801,"offset":1800,"length":10]])
    let first = try call("search_text",["query":"demo"])
    verify((first["matches"] as! [Object]).count == 100 && first["revision"] as? String == "0")
    let next = first["nextOffset"] as! Int
    let final = try call("search_text",["query":"demo","offset":next,"revision":"0"])
    let matches = final["matches"] as! [[String:Int]]
    verify(matches.count == 5 && matches.first?["line"] == 102 && matches.first?["offset"] == next && final["nextOffset"] == nil)
    for a:Object in [[:],["query":""],["query":"x","offset":1801],["query":"x","offset":true],
                     ["query":"x","limit":101],["query":"x","limit":0],["query":"x","path":"other"],
                     ["query":String(repeating:"🙂",count:2049)]] {
        _ = try call("search_text",a,invalid:true)
    }
    let none = try call("search_text",["query":"demo","wholeWord":true])
    verify((none["matches"] as! [Object]).isEmpty)
    let folded = try call("search_text",["query":"DEMO1","wholeWord":true,"caseSensitive":false])
    verify((folded["matches"] as! [[String:Int]]) == [["line":2,"column":6,"offset":1811,"length":5]])
    for a:Object in [["query":"x","caseSensitive":0],["query":"x","wholeWord":1],
                     ["query":"x","wholeWord":"true"],["query":"x","caseSensitive":NSNull()]] {
        _ = try call("search_text",a,invalid:true)
    }
    let fixture = LineReader("xfoo FOO foo_ foo中 🙂foo Foo")
    let filtered = try fixture.search("foo",from:1,limit:1,caseSensitive:false,wholeWord:true)
    verify((filtered["matches"] as! [[String:Int]]).first?["offset"] == 5)
    let resume = filtered["nextOffset"] as! Int
    verify(resume == 21)
    let last = try fixture.search("foo",from:resume,limit:2,caseSensitive:false,wholeWord:true)
    verify((last["matches"] as! [[String:Int]]).map { $0["offset"]! } == [21,25] && last["nextOffset"] == nil)
    let literal = try LineReader("a+b AAB").search("A+B",from:0,limit:2,caseSensitive:false)
    verify((literal["matches"] as! [Object]).count == 1)
    print("PASS MCP FILTERS case, whole words, offset lookbehind, UTF16, pagination, escaped literal and strict booleans")
    let sparse = LineReader(String(repeating:"no\r\n",count:5000)+"hit hit\u{85}🙂hit\u{2028}hit\u{2029}\n")
    verify(sparse.read(start:1,query:"hit") == "5001: hit hit\n5002: 🙂hit\n5003: hit")
    verify(sparse.read(start:5002,query:"hit") == "5002: 🙂hit\n5003: hit")
    verify(sparse.read(start:5004,query:"hit").isEmpty)
    verify(sparse.read(start:1,query:"hit\u{85}🙂").isEmpty)
    verify(sparse.read(start:5004,query:"") == "5004: \n5005: ")
    let many = LineReader(String(repeating:"miss\nhit hit\n",count:105))
    verify(many.read(start:1,query:"hit") == (1...100).map { "\($0*2): hit hit" }.joined(separator:"\n"))
    print("PASS MCP SPARSE skipped lines, start, distinct rows, 100 row cap, mixed endings and final empty line")
    let totals = try call("count_text",["query":"DEMO","caseSensitive":false,"revision":"0"])
    verify(totals["count"] as? Int == 105 && Set(totals.keys) == ["count","revision","totalUTF16"])
    let remaining = try call("count_text",["query":"demo","offset":next])
    verify(remaining["count"] as? Int == matches.count)
    let wholeCount = try call("count_text",["query":"demo","wholeWord":true])
    verify(wholeCount["count"] as? Int == 0)
    let pairs = try call("count_text",["query":"xx"])
    verify(pairs["count"] as? Int == 900)
    for bad:Object in [[:],["query":""],["query":"x","offset":1801],["query":"x","offset":false],
                       ["query":"x","limit":10],["query":"x","path":"other"],["query":"x","wholeWord":0],
                       ["query":String(repeating:"🙂",count:2049)]] {
        _ = try call("count_text",bad,invalid:true)
    }
    print("PASS MCP COUNT non-overlap, paging parity, whole words, privacy and strict argument validation")
    let dense = try LineReader("aaaaa").search("aa",from:0,limit:1)
    verify(dense["nextOffset"] as? Int == 2)
    print("PASS MCP search_text exact UTF16 positions, multiline, 100+5 pagination, scope, bounds")
    let doc = Note()
    doc.makeWindowControllers()
    defer { doc.close() }
    doc.editor.string = source
    let sheet = SymbolSheet(doc)
    sheet.entries = SymbolIndex.scan(source as NSString,language:.swift)
    sheet.search.stringValue = "DEMO103"
    sheet.filter()
    verify(sheet.hits.count == 1)
    sheet.jump()
    verify(doc.editor.selectedRange() == (source as NSString).range(of:"demo103"))
    doc.editor.string = "changed"
    sheet.jump()
    verify(sheet.info.stringValue.contains(ui("已更改","changed")))
    print("PASS SYMBOLS 8 languages, UI filter + jump + stale rejection; MCP pagination 100+5, long line, emoji boundary, invalid args")
}
