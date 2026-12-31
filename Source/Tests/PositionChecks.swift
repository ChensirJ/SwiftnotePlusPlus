import Foundation

func testMCPPositions() throws {
    let doc = LineReader("中🙂\r\n\nA\u{2028}B\rC\u{85}")
    for (line,column,offset) in [(1,1,0),(1,4,3),(2,1,5),(3,2,7),(4,1,8),(5,1,10),(6,1,12)] {
        let point = try doc.resolve(line:line,column:column)
        verify(point["offset"] as? Int == offset)
        verify(doc.map.position(doc.text,at:offset) == (line,column))
    }
    let edge = LineReader(String(repeating:"x",count:16383)+"\r\n🙂")
    let value = try edge.resolve(line:2,column:3)
    verify(value["offset"] as? Int == 16387)
    let server = MCPServer(snapshot:doc.text as String)
    _ = server.handle(#"{"jsonrpc":"2.0","id":1,"method":"initialize"}"#)
    for arg in [Object(),["line":true],["line":1,"column":3],["line":1,"column":5],["line":7],["line":0],["line":1,"path":"other"]] {
        let req:Object = ["jsonrpc":"2.0","method":"tools/call","id":2,"params":["name":"resolve_position","arguments":arg] as Object]
        let data = try JSONSerialization.data(withJSONObject:req)
        let res = server.handle(String(decoding:data,as:UTF8.self))!
        verify((res["error"] as? Object)?["code"] as? Int == -32602)
    }
    print("PASS POSITIONS Unicode, CRLF block boundary, empty lines, EOF, forbidden path, invalid columns")
}
