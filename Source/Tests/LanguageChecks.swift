import Cocoa

func testLanguageSupport() throws {
    let d = Note()
    d.makeWindowControllers()
    defer { d.close() }
    let t = d.editor!
    let cases:[(Language,String,String,String,String,String)] = [
        (.rust,"lib.rs","pub(crate) async fn parse_item() {}", "parse_item","trait","//"),
        (.go,"cache.go","func (c *Cache) Lookup() {}", "Lookup","defer","//"),
        (.java,"Index.java","public static String[] lookup(int i) {}", "lookup","interface","//"),
        (.kotlin,"Demo.kts","private suspend fun String.render() {}", "render","suspend","//"),
        (.lua,"init.lua","local function config.load() end","config.load","function","--"),
        (.ruby,"task.rb","def self.ready?", "self.ready?","unless","#")
    ]
    for (language,file,declaration,name,keyword,marker) in cases {
        verify(Language.detect(URL(fileURLWithPath:file.uppercased())) == language)
        d.language = language
        let comment = marker + " " + keyword
        let sample = keyword + " \"🙂\" " + comment
        var colors:[String:NSColor] = [:]
        language.highlight(sample) { range,color in colors[(sample as NSString).substring(with:range)] = color }
        verify(colors[keyword] == .systemPurple && colors["\"🙂\""] == .systemRed && colors[comment] == .systemGreen)
        t.string = String(keyword.prefix(2))
        t.cursor(t.backing.length)
        verify(CompletionRequest(t,automatic:false)?.matches().contains(where: { $0.word == keyword }) == true)
        t.string = declaration
        t.cursor(0)
        t.toggleLineComment(nil)
        verify(t.string == marker + " " + declaration)
        t.toggleLineComment(nil)
        verify(t.string == declaration)
        let source = marker + " 🙂\r\n" + declaration
        let server = MCPServer(snapshot:source,language:language)
        _ = server.handle(#"{"jsonrpc":"2.0","id":1,"method":"initialize"}"#)
        let response = server.handle(#"{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"document_symbols","arguments":{}}}"#)!
        let content = (response["result"] as! Object)["content"] as! [[String:String]]
        let result = try JSONSerialization.jsonObject(with:Data(content[0]["text"]!.utf8)) as! Object
        let symbols = result["symbols"] as! [Object]
        verify(symbols.count == 1 && symbols[0]["name"] as? String == name &&
               symbols[0]["line"] as? Int == 2 && symbols[0]["offset"] as? Int == (source as NSString).range(of:name).location)
        print("PASS LANG",language.rawValue,"detect + color + completion + comment roundtrip + MCP symbol")
    }
    for (lang,value) in [(Language.go,"☃"),(.lua,"☃"),(.java,"☃"),(.kotlin,"☃")] {
        let quote = lang == .go ? "\u{60}" : "\"\"\""
        let block = lang == .lua ? "[[" + value + "\n--]]" : quote + value + "\n//" + quote
        var tokens = 0
        lang.highlight(block) { range,color in
            verify(range == NSRange(location:0,length:block.utf16.count) && color == .systemRed)
            tokens += 1
        }
        verify(tokens == 1)
    }
}
