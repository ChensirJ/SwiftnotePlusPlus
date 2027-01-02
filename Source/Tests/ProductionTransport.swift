import Foundation

// Test the shipped executable, not a server instantiated inside this process.
func checkProductionTransport() throws {
    let args = CommandLine.arguments
    let binary = URL(fileURLWithPath:args[2]).standardizedFileURL
    let wire = try Data(contentsOf:URL(fileURLWithPath:args[3]))
    let fixture = Data("one\r\ntwo 中国\r\nthree\nfunc VerifySymbol() {}\n".utf8)
    let fm = FileManager.default
    let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try fm.createDirectory(at:root,withIntermediateDirectories:false)
    var retain = false
    defer { if !retain { try? fm.removeItem(at:root) } }
    let file = root.appendingPathComponent("shared.txt")
    let first = Data(wire.prefix(while:{ $0 != 10 })) + Data([10])
    let rounds = min(20,max(1,Int(ProcessInfo.processInfo.environment["SN_EOF_ROUNDS"] ?? "") ?? 1))
    for i in 0..<(1+3*rounds) {
        let mode = i == 0 ? "--mcp" : "--mcp-editor"
        let data = [wire,Data(),first][i%3]
        let expected = [11,0,1][i%3]
        try fixture.write(to:file)
        let output = root.appendingPathComponent("out")
        try Data().write(to:output)
        let sink = try FileHandle(forWritingTo:output)
        let child = Process(), pipe = Pipe()
        child.executableURL = binary
        child.arguments = [mode,file.path]
        child.standardInput = pipe
        child.standardOutput = sink
        let ended = DispatchSemaphore(value:0)
        child.terminationHandler = { _ in ended.signal() }
        try child.run()
        try sink.close()
        try pipe.fileHandleForWriting.write(contentsOf:data)
        try pipe.fileHandleForWriting.close()
        guard ended.wait(timeout:.now()+15) == .success else {
            retain = true
            throw NSError(domain:"MCP",code:1,userInfo:[NSLocalizedDescriptionKey:
                "EOF timeout pid=\(child.processIdentifier); preserved fixture: \(root.path)"])
        }
        let disk = try Data(contentsOf:file)
        verify(child.terminationStatus == 0 && disk == fixture)
        let replies = try Data(contentsOf:output).split(separator:10).map {
            try JSONSerialization.jsonObject(with:Data($0)) as! Object
        }
        verify(replies.count == expected)
        for (index,response) in replies.enumerated() {
            verify(response["id"] as? Int == index+1 && response["jsonrpc"] as? String == "2.0")
        }
        if expected > 0 { verify((replies[0]["result"] as? Object)?["protocolVersion"] as? String == "2025-06-18") }
        if expected == 11 {
            func body(_ id:Int) -> Object { replies[id-1]["result"] as! Object }
            func text(_ id:Int) -> String {
                verify(body(id)["isError"] as? Bool == false)
                return (body(id)["content"] as! [Object])[0]["text"] as! String
            }
            func payload(_ id:Int) throws -> Object {
                try JSONSerialization.jsonObject(with:Data(text(id).utf8)) as! Object
            }
            let names = (body(2)["tools"] as! [Object]).compactMap { $0["name"] as? String }
            verify(names.contains("count_text"))
            verify(names.contains("replace_selection") == (i != 0))
            verify(text(3) == "2: two 中国" && (replies[3]["error"] as? Object)?["code"] as? Int == -32602)
            let symbols = try payload(5)["symbols"] as! [Object]
            let exact = try payload(6)
            let hits = try payload(7)["matches"] as! [[String:Int]]
            verify(symbols.count == 1 && symbols[0]["name"] as? String == "VerifySymbol")
            verify(exact["text"] as? String == "中国" && exact["nextOffset"] as? Int == 11)
            let info = try payload(9), position = try payload(10)
            let stats = try payload(11)
            verify(names.contains("document_statistics"))
            verify(Set(stats.keys) == ["lineCount","words","characters","nonWhitespaceCharacters","totalUTF16","utf8Bytes","revision"])
            verify(stats["revision"] as? String == info["revision"] as? String)
            verify(stats["lineCount"] as? Int == 5 && stats["words"] as? Int == 6)
            verify(stats["utf8Bytes"] as? Int == fixture.count && stats["totalUTF16"] as? Int == fixture.count-4)
            verify(stats["characters"] as? Int == fixture.count-6 && stats["nonWhitespaceCharacters"] as? Int == fixture.count-13)
            verify(names.contains("document_info") && names.contains("resolve_position"))
            verify(info["mode"] as? String == (i == 0 ? "snapshot":"editor"))
            verify(info["lineCount"] as? Int == 5 && info["endsWithNewline"] as? Bool == true)
            verify(info["text"] == nil && info["path"] == nil && info["revision"] as? String == position["revision"] as? String)
            verify(position["offset"] as? Int == 9 && position["lineLength"] as? Int == 6 && position["endingLength"] as? Int == 2)
            let context = try payload(8)
            verify(names.contains("read_context") && context["text"] as? String == "two 中国\r\nthree\n")
            verify(context["offset"] as? Int == 5 && context["column"] as? Int == 5)
            verify(hits == [["line":2,"column":5,"offset":9,"length":2]])
        }
        print("PASS \(mode) replies=\(expected) EOF exit=0 disk unchanged")
    }
}
