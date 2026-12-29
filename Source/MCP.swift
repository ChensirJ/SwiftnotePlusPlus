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

    init(_ source:String) { text = source as NSString }

    func read(start:Int, query:String) -> String {
        guard var cursor = map.offset(text,line:start) else { return "" }
        var found = [String]()
        var number = start
        while cursor <= text.length && found.count < 100 {
            var end = 0, contents = 0
            text.getLineStart(nil,end:&end,contentsEnd:&contents,for:NSRange(location:cursor,length:0))
            let range = NSRange(location:cursor,length:contents-cursor)
            if query.isEmpty || text.range(of:query,options:.literal,range:range).location != NSNotFound {
                let row = text.substring(with:NSRange(location:cursor,length:min(1024,range.length)))
                found.append("\(number): \(row.prefix(512))")
            }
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
        list.append(tool("document_symbols","JSON: declaration names, kind, 1-based line/column and 0-based UTF-16 offset/length. Up to 100; continue with nextStart. Filter by name (case insensitive)."+version,["start":positive,"query":string,"revision":string]))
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
        case "read_lines","document_symbols","read_range":
            func integer(_ key:String,_ fallback:Int,_ min:Int,_ max:Int) throws -> Int {
                guard let raw = args[key] else { return fallback }
                guard let n = raw as? Int, n >= min, n <= max,
                      CFGetTypeID(raw as CFTypeRef) != CFBooleanGetTypeID() else { throw MCPError.invalid }
                return n
            }
            let allowed:Set<String> = name == "read_range" ? ["offset","length","revision"] :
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
                if name == "read_range" {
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
            return success(["protocolVersion":"2025-06-18","capabilities":["tools":Object()],"serverInfo":["name":"Swiftnote++","version":"0.18"]])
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
