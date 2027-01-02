import Cocoa

typealias Object = [String:Any]

enum MCPError: String, Error {
    case stale = "Document changed. Restart reading with a new revision."
    case invalid = "Invalid tool or arguments"
    case closed = "Document is no longer shared"
    case changed = "Selection changed. Request get_selection again."
    case empty = "Select text in the editor first."
    case large = "Selection or document exceeds the limit"
    case busy = "Editor is busy"
}

func mcpFile() throws -> URL {
    guard CommandLine.arguments.count == 3 else { throw CocoaError(.fileNoSuchFile) }
    let file = URL(fileURLWithPath:CommandLine.arguments[2]).standardizedFileURL
    let meta = try file.resourceValues(forKeys:[.isRegularFileKey,.fileSizeKey])
    guard meta.isRegularFile == true, let size = meta.fileSize, size <= 32*1024*1024 else {
        throw CocoaError(.fileReadTooLarge)
    }
    return file
}

final class LineReader {
    let text: NSString
    let map = LineMap()
    // The serial MCP loop replaces this immutable reader on revision changes.
    lazy var statistics = TextCounts(text as String)

    init(_ source:String) { text = source as NSString }

    // Search the immutable snapshot directly, not the clipped read_lines preview.
    // Look ahead by one hit so the continuation never points at an empty page.
    func search(_ query:String,from offset:Int,limit:Int,caseSensitive:Bool = true,wholeWord:Bool = false) throws -> Object {
        guard !query.isEmpty, query.utf16.count <= 4096,
              offset >= 0, offset <= text.length, (1...100).contains(limit),
              offset == text.length || !(0xDC00...0xDFFF).contains(text.character(at:offset))
        else { throw MCPError.invalid }
        if wholeWord || !caseSensitive {
            // Transparent bounds let the left word check see the character before offset.
            let regex = try SearchSpec(query:query,sensitive:caseSensitive,words:wholeWord).compile()
            var ranges = [NSRange]()
            ranges.reserveCapacity(limit + 1)
            regex.enumerateMatches(in:text as String,options:.withTransparentBounds,
                range:NSRange(location:offset,length:text.length-offset)) { result,_,stop in
                guard let match = result else { return }
                ranges.append(match.range)
                if ranges.count > limit { stop.pointee = true }
            }
            let matches = ranges.prefix(limit).map { match -> [String:Int] in
                let (line,column) = map.position(text,at:match.location)
                return ["line":line,"column":column,"offset":match.location,"length":match.length]
            }
            var page:Object = ["matches":matches]
            if ranges.count > limit { page["nextOffset"] = ranges[limit].location }
            return page
        }
        var cursor = offset
        var hits = [[String:Int]]()
        hits.reserveCapacity(limit)
        while cursor < text.length {
            let match = text.range(of:query,options:.literal,range:NSRange(location:cursor,length:text.length-cursor))
            guard match.location != NSNotFound, match.length > 0 else { break }
            if hits.count == limit { return ["matches":hits,"nextOffset":match.location] }
            let (line,column) = map.position(text,at:match.location)
            hits.append(["line":line,"column":column,"offset":match.location,"length":match.length])
            cursor = NSMaxRange(match)
        }
        return ["matches":hits]
    }

    func read(start:Int, query:String) -> String {
        guard var cursor = map.offset(text,line:start) else { return "" }
        // Only search line bodies. Use the same separators as LineMap, not
        // CharacterSet.newlines (which also includes vertical tab and form feed).
        if query.utf16.contains(where:{ $0 == 10 || $0 == 13 || $0 == 0x85 || $0 == 0x2028 || $0 == 0x2029 }) { return "" }
        var found = [String]()
        var number = start
        while cursor <= text.length && found.count < 100 {
            var hit = cursor
            if !query.isEmpty {
                // Skip nonmatching lines in one literal search; resume after
                // the entire hit line, even when it contains repeated matches.
                hit = text.range(of:query,options:.literal,range:NSRange(location:cursor,length:text.length-cursor)).location
                if hit == NSNotFound { break }
            }
            var begin = 0, end = 0, contents = 0
            text.getLineStart(&begin,end:&end,contentsEnd:&contents,for:NSRange(location:hit,length:0))
            if begin != cursor { number = map.position(text,at:begin).0 }
            let row = text.substring(with:NSRange(location:begin,length:min(1024,contents-begin)))
            found.append("\(number): \(row.prefix(512))")
            if end == contents || end <= cursor { break }
            cursor = end
            number += 1
        }
        return found.joined(separator:"\n")
    }
}

final class MCPServer {
    private let live: SharedEditor?
    private var reader: LineReader?
    private var generation: UInt64?
    private var initialized = false

    private var language:Language = .common
    init(snapshot:String,language:Language = .common) {
        self.language = language
        live = nil
        reader = LineReader(snapshot)
    }

    init(session:SharedEditor) { live = session }

    private func tools() -> [Object] {
        func tool(_ name:String,_ description:String,_ properties:Object,_ required:[String] = []) -> Object {
            let schema:Object = ["type":"object","properties":properties,"additionalProperties":false,"required":required]
            return ["name":name,"description":description,"inputSchema":schema]
        }
        let string = ["type":"string"]
        var list = [tool("read_lines","Read up to 100 numbered lines from the shared document. Optional literal query and 1-based start. Lines truncated at 512 characters or 1024 UTF-16 units.",["start":["type":"integer","minimum":1] as Object,"query":string])]
        let positive:Object = ["type":"integer","minimum":1]
        let version = " Optional revision string rejects stale reads."
        list.append(tool("document_statistics","JSON: lineCount, words, characters (graphemes), nonWhitespaceCharacters, totalUTF16 and utf8Bytes of shared text, plus revision. Words are runs of letters, numbers or underscore. No text or path."+version,["revision":string]))
        list.append(tool("document_info","JSON: revision, totalUTF16, lineCount (including empty final line), endsWithNewline and mode. No path or text."+version,["revision":string]))
        list.append(tool("resolve_position","JSON: convert 1-based line and UTF-16 column (default 1) to zero-based offset and lineOffset; lineLength excludes endingLength. Rejects split surrogate pairs and columns beyond end of line."+version,["line":positive,"column":positive,"revision":string],["line"]))
        list.append(tool("document_symbols","JSON: declaration names, kind, 1-based line/column and 0-based UTF-16 offset/length. Up to 100; continue with nextStart. Filter by name (case insensitive)."+version,["start":positive,"query":string,"revision":string]))
        var searchFields:Object = [
            "caseSensitive":["type":"boolean","default":true] as Object,
            "wholeWord":["type":"boolean","default":false] as Object,
            "query":["type":"string","minLength":1,"maxLength":4096] as Object,
            "offset":["type":"integer","minimum":0] as Object,
            "revision":string]
        list.append(tool("count_text","Count non-overlapping literal matches from offset (zero-based UTF-16, default 0) to EOF. Same options as search_text. Returns count, revision and totalUTF16 only; no previews or pagination."+version,searchFields,["query"]))
        searchFields["limit"] = ["type":"integer","minimum":1,"maximum":100] as Object
        list.append(tool("search_text","Literal multiline search. Defaults: caseSensitive=true, wholeWord=false. Keep both options unchanged across pages. JSON non-overlapping matches: 1-based line and UTF-16 column, zero-based UTF-16 offset and length. Query: 1–4096 UTF-16 units. Continue with nextOffset as offset and the same query + revision. Read context with read_range."+version,searchFields,["query"]))
        let radius:Object = ["type":"integer","minimum":0,"maximum":50,"default":3]
        list.append(tool("read_context","JSON: original text around a search or symbol offset. Zero-based UTF-16 offset required. before/after count neighboring lines, 0–50 each, default 3. Includes line endings. line/column identify the anchor; startLine/startColumn identify the returned text (1-based). Up to 65536 UTF-16 units; clippedBefore/After flag partial windows."+version,["offset":["type":"integer","minimum":0] as Object,"before":radius,"after":radius,"revision":string],["offset"]))
        list.append(tool("read_range","JSON: exact unnumbered text starting at zero-based UTF-16 offset. Default 4096, max 65536 units. Continue at nextOffset; never split surrogate pairs."+version,["offset":["type":"integer","minimum":0] as Object,"length":["type":"integer","minimum":1,"maximum":65536] as Object,"revision":string]))
        if live != nil {
            list.append(tool("get_selection","Return JSON with the current nonempty selection and a one-use token. Changing the selection invalidates it.",[:]))
            list.append(tool("replace_selection","Replace only that selection in the editor without saving. Requires the token and exact original text. Undo with Cmd-Z.",["token":string,"expected":string,"text":string],["token","expected","text"]))
        }
        return list
    }

    private func onMain<T>(_ work:() throws -> T) rethrows -> T {
        if Thread.isMainThread { return try work() }
        return try DispatchQueue.main.sync(execute:work)
    }

    private func call(_ params:Object) throws -> String {
        guard let name = params["name"] as? String,
              params["arguments"] == nil || params["arguments"] is Object else { throw MCPError.invalid }
        let args = params["arguments"] as? Object ?? [:]
        switch name {
        case "document_statistics","document_info","resolve_position","read_lines","document_symbols","read_range","search_text","count_text","read_context":
            func boolean(_ key:String,_ fallback:Bool) throws -> Bool {
                guard let raw = args[key] else { return fallback }
                guard CFGetTypeID(raw as CFTypeRef) == CFBooleanGetTypeID(),
                      let flag = raw as? Bool else { throw MCPError.invalid }
                return flag
            }
            func integer(_ key:String,_ fallback:Int,_ min:Int,_ max:Int) throws -> Int {
                guard let raw = args[key] else { return fallback }
                guard let n = raw as? Int, n >= min, n <= max,
                      CFGetTypeID(raw as CFTypeRef) != CFBooleanGetTypeID() else { throw MCPError.invalid }
                return n
            }
            let allowed:Set<String> = (name == "document_info" || name == "document_statistics") ? ["revision"] :
                name == "resolve_position" ? ["line","column","revision"] :
                name == "count_text" ? ["query","offset","revision","caseSensitive","wholeWord"] :
                name == "search_text" ? ["query","offset","limit","revision","caseSensitive","wholeWord"] :
                name == "read_context" ? ["offset","before","after","revision"] :
                name == "read_range" ? ["offset","length","revision"] :
                name == "read_lines" ? ["start","query"] : ["start","query","revision"]
            guard Set(args.keys).isSubset(of:allowed),
                  args["query"] == nil || args["query"] is String,
                  args["revision"] == nil || args["revision"] is String else { throw MCPError.invalid }
            let start = try integer("start",1,1,Int(Int32.max))
            let query = args["query"] as? String ?? ""
            if let live {
                if let (current,text) = try onMain({ try live.snapshot(after:generation) }) {
                    generation = current
                    reader = LineReader(text)
                }
                if name == "document_symbols" { language = try onMain { try live.language() } }
            }
            guard let reader else { throw MCPError.closed }
            let version = String(generation ?? 0)
            if let expected = args["revision"] as? String, expected != version { throw MCPError.stale }
            let s = reader.text
            var response:Object = ["revision":version,"totalUTF16":s.length]
            let result:String
            if name == "read_lines" {
                result = reader.read(start:start,query:query)
            } else {
                if name == "document_statistics" {
                    let counts = reader.statistics
                    response["lineCount"] = counts.lines
                    response["words"] = counts.words
                    response["characters"] = counts.characters
                    response["nonWhitespaceCharacters"] = counts.visible
                    response["utf8Bytes"] = counts.bytes
                } else if name == "document_info" {
                    let (line,column) = reader.map.position(s,at:s.length)
                    response["lineCount"] = line
                    response["endsWithNewline"] = s.length > 0 && column == 1
                    response["mode"] = live == nil ? "snapshot" : "editor"
                } else if name == "resolve_position" {
                    let location = try reader.resolve(line:integer("line",0,1,Int(Int32.max)),
                                                      column:integer("column",1,1,Int(Int32.max)))
                    response.merge(location) { current,_ in current }
                } else if name == "count_text" {
                    let offset = try integer("offset",0,0,s.length)
                    guard !query.isEmpty, query.utf16.count <= 4096,
                          offset == s.length || !(0xDC00...0xDFFF).contains(s.character(at:offset))
                    else { throw MCPError.invalid }
                    let spec = try SearchSpec(query:query,sensitive:boolean("caseSensitive",true),
                                              words:boolean("wholeWord",false))
                    let task = try SearchTask(spec,countOnly:true)
                    try task.scan(SearchSource(s as String,range:NSRange(location:offset,length:s.length-offset)))
                    response["count"] = task.result.total
                } else if name == "search_text" {
                    let page = try reader.search(query,from:integer("offset",0,0,s.length),limit:integer("limit",100,1,100),
                        caseSensitive:boolean("caseSensitive",true),wholeWord:boolean("wholeWord",false))
                    response.merge(page) { current,_ in current }
                } else if name == "read_context" {
                    let window = try reader.context(at:integer("offset",-1,0,s.length),
                        before:integer("before",3,0,50),after:integer("after",3,0,50))
                    response.merge(window) { current,_ in current }
                } else if name == "read_range" {
                    let offset = try integer("offset",0,0,s.length)
                    let length = try integer("length",4096,1,65536)
                    func low(_ i:Int) -> Bool { i < s.length && (0xDC00...0xDFFF).contains(s.character(at:i)) }
                    guard !low(offset) else { throw MCPError.invalid }
                    var end = min(offset+length,s.length)
                    if low(end) { end -= 1 }
                    guard end > offset || offset == s.length else { throw MCPError.invalid }
                    var units = [UInt16](repeating:0,count:end-offset)
                    if !units.isEmpty { s.getCharacters(&units,range:NSRange(location:offset,length:end-offset)) }
                    response["text"] = String(decoding:units,as:UTF16.self)
                    response["offset"] = offset
                    if end < s.length { response["nextOffset"] = end }
                } else {
                    let hits = SymbolIndex.scan(s,language:language,query:query,start:start,limit:101,map:reader.map)
                    response["symbols"] = try JSONSerialization.jsonObject(with:JSONEncoder().encode(Array(hits.prefix(100))))
                    if hits.count > 100 { response["nextStart"] = hits[100].line }
                }
                result = String(decoding:try JSONSerialization.data(withJSONObject:response),as:UTF8.self)
            }
            if let live { try onMain { try live.validateVersion(generation) } }
            return result
        case "get_selection":
            guard let live, args.isEmpty else { throw MCPError.invalid }
            let selection = try onMain { try live.selection() }
            return String(decoding:try JSONSerialization.data(withJSONObject:selection),as:UTF8.self)
        case "replace_selection":
            guard let live, args.count == 3, let token = args["token"] as? String,
                  let expected = args["expected"] as? String, let text = args["text"] as? String,
                  !text.utf8.contains(0), text.utf16.count <= 65536 else { throw MCPError.invalid }
            try onMain { try live.replace(token:token,expected:expected,text:text) }
            return "Replaced selection in memory. Not saved."
        default: throw MCPError.invalid
        }
    }

    func handle(_ line:String) -> Object? {
        var id:Any = NSNull()
        func failure(_ code:Int,_ message:String) -> Object {
            ["jsonrpc":"2.0","id":id,"error":["code":code,"message":message] as Object]
        }
        func success(_ result:Object) -> Object { ["jsonrpc":"2.0","id":id,"result":result] }
        func content(_ value:String,_ error:Bool = false) -> Object {
            success(["content":[["type":"text","text":value]],"isError":error])
        }
        guard let raw = try? JSONSerialization.jsonObject(with:Data(line.utf8),options:.fragmentsAllowed) else {
            return failure(-32700,"Parse error")
        }
        guard let request = raw as? Object, request["jsonrpc"] as? String == "2.0",
              let method = request["method"] as? String else { return failure(-32600,"Invalid request") }
        guard let requestID = request["id"] else { return nil }
        id = requestID
        let params = request["params"] as? Object ?? [:]
        switch method {
        case "initialize":
            initialized = true
            return success(["protocolVersion":"2025-06-18","capabilities":["tools":Object()],"serverInfo":["name":"Swiftnote++","version":"0.25.0"]])
        case "ping": return success([:])
        default: break
        }
        guard initialized else { return failure(-32002,"Initialize first") }
        switch method {
        case "tools/list": return success(["tools":tools()])
        case "tools/call":
            do { return content(try call(params)) }
            catch MCPError.invalid { return failure(-32602,MCPError.invalid.rawValue) }
            catch let error as MCPError { return content(error.rawValue,true) }
            catch { return failure(-32603,"Internal error") }
        default: return failure(-32601,"Method not found")
        }
    }

    func serve() {
        signal(SIGPIPE,SIG_IGN)
        while let line = readLine() {
            let written:Bool = autoreleasepool {
                guard let response = handle(line), var bytes = try? JSONSerialization.data(withJSONObject:response) else { return true }
                bytes.append(10)
                do { try FileHandle.standardOutput.write(contentsOf:bytes); return true }
                catch { return false }
            }
            if !written { break }
        }
    }
}
