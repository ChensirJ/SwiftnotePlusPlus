import Foundation
func testContext() throws {
    let sample = LineReader("first\r\n中文🙂\u{2028}last\n")
    let row = try sample.context(at:9,before:0,after:0)
    verify(row["text"] as? String == "中文🙂\u{2028}" && row["column"] as? Int == 3)
    let eof = try sample.context(at:sample.text.length,before:0,after:2)
    verify(eof["text"] as? String == "" && eof["line"] as? Int == 4)
    let empty = try LineReader("").context(at:0,before:50,after:50)
    verify(empty["length"] as? Int == 0)
    let long = LineReader("a"+String(repeating:"🙂",count:70000)+"z")
    let page = try long.context(at:140001,before:1,after:1)
    verify(page["clippedBefore"] as? Bool == true && page["clippedAfter"] as? Bool == false)
    verify((page["text"] as! String).hasSuffix("🙂z"))
    let center = try long.context(at:70001,before:0,after:0)
    verify(center["length"] as? Int == 65536 && center["clippedAfter"] as? Bool == true)
    let server = MCPServer(snapshot:sample.text as String)
    _ = server.handle(#"{"jsonrpc":"2.0","id":1,"method":"initialize"}"#)
    for arg in [Object(),["offset":10],["offset":false],["offset":2,"after":51],["offset":1,"before":-1],["offset":0,"path":"other"]] {
        let req:Object = ["jsonrpc":"2.0","method":"tools/call","id":2,"params":["name":"read_context","arguments":arg] as Object]
        let wire = try JSONSerialization.data(withJSONObject:req)
        let res = server.handle(String(decoding:wire,as:UTF8.self))!
        verify((res["error"] as? Object)?["code"] as? Int == -32602)
    }
    print("PASS CONTEXT Unicode, EOF, long line, bounded text, forbidden path, invalid arguments")
}
