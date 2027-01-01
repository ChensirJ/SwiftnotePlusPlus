import Foundation

struct SearchSpec: Equatable {
    enum Mode: Int { case literal, extended, regex }
    var query: String
    var mode: Mode = .literal
    var sensitive = false
    var words = false
    var dotAll = false

    static func unescape(_ source: String) -> String {
        var result = "", escaped = false
        for c in source {
            if escaped {
                switch c {
                case "t": result += "\t"
                case "n": result += "\n"
                case "r": result += "\r"
                case "\\": result += "\\"
                default: result += "\\"; result.append(c)
                }
                escaped = false
            } else if c == "\\" { escaped = true }
            else { result.append(c) }
        }
        if escaped { result += "\\" }
        return result
    }

    func compile() throws -> NSRegularExpression {
        guard !query.isEmpty else { throw SearchProblem(ui("请输入查找内容","Enter a search term.")) }
        var pattern = query
        if mode != .regex {
            pattern = NSRegularExpression.escapedPattern(for:mode == .extended ? Self.unescape(query) : query)
        }
        if words { pattern = #"(?<!\w)(?:"# + pattern + #")(?!\w)"# }
        var flags: NSRegularExpression.Options = [.anchorsMatchLines]
        if dotAll && mode == .regex { flags.insert(.dotMatchesLineSeparators) }
        if !sensitive { flags.insert(.caseInsensitive) }
        do { return try NSRegularExpression(pattern:pattern,options:flags) }
        catch { throw SearchProblem(ui("正则表达式无效，请检查括号和转义","Invalid regex. Check parentheses and escapes.")) }
    }
}

struct SearchProblem: LocalizedError {
    let message:String
    init(_ s:String) { message = s }
    var errorDescription:String? { message }
}

struct SearchSource {
    // Half-open interval owned by this page within the lookaround buffer.
    var owned:NSRange?

    var page:Int?
    let identity:UUID?
    let revision:UInt64
    let title:String
    let url:URL?
    let text:String
    let range:NSRange
    let date:Date?

    init(_ text:String, title:String = "", url:URL? = nil, identity:UUID? = nil,
         revision:UInt64 = 0, range:NSRange? = nil, date:Date? = nil) {
        self.text = text
        self.title = title
        self.url = url
        self.identity = identity
        self.revision = revision
        self.range = range ?? NSRange(location:0,length:text.utf16.count)
        self.date = date
    }
}

struct SearchHit {
    var continuation:Int = 0

    var page:Int?
    let identity:UUID?
    let revision:UInt64
    let url:URL?
    let date:Date?
    let title:String
    let line:Int
    let column:Int
    let range:NSRange
    let preview:String
}

struct SearchOutput {
    var hits:[SearchHit] = []
    var total = 0
    var files = 0
    var skipped = 0
    var change:String?
}

// Each job owns its regex, local line index and immutable snapshots.
// No AppKit references or user document mutations on this queue.
final class SearchTask {
    let options:SearchSpec
    let expression:NSRegularExpression
    let job:Operation
    let maxRows:Int
    var result = SearchOutput()
    private var consumed = 0

    init(_ options:SearchSpec,job:Operation = Operation(),countOnly:Bool = false) throws {
        maxRows = countOnly ? 0 : 5000
        self.options = options
        self.expression = try options.compile()
        self.job = job
    }

    // fast search
    private func record(_ raw:NSRange,_ source:SearchSource,_ text:NSString,_ map:LineMap) {
        var range = raw
        var continuation = 0
        if let owner = source.owned {
            guard raw.location < NSMaxRange(owner) else { return }
            continuation = max(0,NSMaxRange(raw)-NSMaxRange(owner))
            consumed = continuation
            range = NSRange(location:raw.location-owner.location,length:raw.length-continuation)
        }
        result.total += 1
        guard result.hits.count < maxRows else { return }
        let (rawLine,rawColumn) = map.position(text,at:raw.location)
        let prefix = source.owned?.location ?? 0
        let (baseLine,baseColumn) = prefix > 0 ? map.position(text,at:prefix) : (1,1)
        let line = rawLine-baseLine+1
        let column = rawLine == baseLine ? rawColumn-baseColumn+1 : rawColumn
        let left = raw.location-min(48,column-1)
        let part = text.substring(with:NSRange(location:left,length:min(text.length-left,160)))
        let snippet = String(part.prefix(while:{ !$0.isNewline }))
        result.hits.append(SearchHit(continuation:continuation,page:source.page,identity:source.identity,revision:source.revision,url:source.url,
            date:source.date,title:(continuation > 0 ? ui("跨区块 · ","Across pages · ") : "") + source.title,line:line,column:column,range:range,preview:snippet))
    }

    // For ASCII only, UTF-8 offsets equal TextKit's UTF-16 offsets. KMP avoids
    // per-match Foundation objects, even for repeated-prefix needles.
    private lazy var asciiPlan:([UInt8],[Int])? = {
        guard options.mode != .regex else { return nil }
        let query = options.mode == .extended ? SearchSpec.unescape(options.query) : options.query
        guard !query.isEmpty, query.utf8.count <= 65536, query.utf8.allSatisfy({ $0 < 128 }) else { return nil }
        let needle = query.utf8.map { b in !options.sensitive && b >= 65 && b <= 90 ? b+32 : b }
        return (needle,Self.prefixTable(needle))
    }()

    private static func prefixTable<T:Equatable>(_ needle:[T]) -> [Int] {
        var fail = Array(repeating:0,count:needle.count)
        var j = 0
        for i in 1..<needle.count {
            while j > 0 && needle[j] != needle[i] { j = fail[j-1] }
            if needle[j] == needle[i] { j += 1 }
            fail[i] = j
        }
        return fail
    }

    // A query containing only these uncased scalars has the same matches
    // with or without case folding. Do not infer this from lowercased() alone:
    // e.g. "ss" can also match ß. Mixed scripts stay on ICU.
    static func caseInvariantLiteral(_ query:String) -> Bool {
        query.unicodeScalars.allSatisfy { scalar in
            switch scalar.value {
            case 0...64,91...96,123...127,0x200D,0x3000...0x303F,
                 0x3400...0x4DBF,0x4E00...0x9FFF,0xFE0E...0xFE0F,
                 0xFF01...0xFF20,0xFF3B...0xFF40,0xFF5B...0xFF65,
                 0x1F300...0x1FAFF,0x20000...0x2A6DF:
                return true
            default: return false
            }
        }
    }

    // NSString ranges, page ownership and the line map use UTF-16 offsets.
    // Carry the partial match across blocks, including split surrogate pairs.
    private lazy var exactPlan:([UInt16],[Int])? = {
        guard options.mode != .regex, !options.words else { return nil }
        let query = options.mode == .extended ? SearchSpec.unescape(options.query) : options.query
        guard !query.isEmpty, query.utf16.count <= 65536,
              options.sensitive || Self.caseInvariantLiteral(query) else { return nil }
        let needle = Array(query.utf16)
        return (needle,Self.prefixTable(needle))
    }()

    // Only materialize a replacement after a literal scanner accepts the job.
    // Copy untouched spans straight from NSString without per-hit substrings.
    private final class LiteralOutput {
        let text:NSString
        let replacement:String
        lazy var value = Array(replacement.utf16)
        lazy var replacementLength = replacement.utf16.count
        var cursor:Int
        private var output = [UInt16]()
        private var scratch = [UInt16](repeating:0,count:8192)
        init(_ text:NSString,_ start:Int,_ replacement:String) {
            self.text = text
            cursor = start
            self.replacement = replacement
        }
        func append(until end:Int,replacing length:Int) throws {
            let limit = 64*1024*1024
            guard end >= cursor, end-cursor <= limit-output.count-(length > 0 ? replacementLength : 0) else {
                throw SearchProblem(ui("替换结果超过 64 Mi 个 UTF-16 单元，未修改原文","Replacement exceeds 64 Mi UTF-16 units. No changes."))
            }
            while cursor < end {
                let n = min(end-cursor,scratch.count)
                text.getCharacters(&scratch,range:NSRange(location:cursor,length:n))
                output.append(contentsOf:scratch.prefix(n))
                cursor += n
            }
            if length > 0 { output.append(contentsOf:value); cursor += length }
        }
        func finish(_ end:Int) throws -> String {
            if output.isEmpty && cursor == end { return "" }
            try append(until:end,replacing:0)
            return String(decoding:output,as:UTF16.self)
        }
    }

    private var units = [UInt16]()
    private func exact(_ source:SearchSource,_ text:NSString,_ map:LineMap,_ sink:LiteralOutput?) throws -> Bool {
        guard let (needle,fail) = exactPlan else { return false }
        guard source.range.length >= needle.count else { return true }
        let end = NSMaxRange(source.range)
        var cursor = source.range.location, matched = 0
        let size = min(16384,source.range.length)
        if units.count < size { units = [UInt16](repeating:0,count:size) }
        while cursor < end {
            if job.isCancelled { throw CancellationError() }
            let n = min(size,end-cursor)
            text.getCharacters(&units,range:NSRange(location:cursor,length:n))
            try units.withUnsafeBufferPointer { buffer in
                for i in 0..<n {
                    let u = buffer[i]
                    while matched > 0 && needle[matched] != u { matched = fail[matched-1] }
                    if needle[matched] == u { matched += 1 }
                    if matched == needle.count {
                        try sink?.append(until:cursor+i+1-matched,replacing:matched)
                        record(NSRange(location:cursor+i+1-matched,length:matched),source,text,map)
                        matched = 0
                    }
                }
            }
            cursor += n
        }
        return true
    }

    private func ascii(_ source:SearchSource,_ text:NSString,_ map:LineMap,_ sink:LiteralOutput?) throws -> Bool {
        guard let (needle,fail) = asciiPlan, source.text.utf8.count == text.length else { return false }
        guard needle.count <= source.range.length else { return true }
        let sensitive = options.sensitive, words = options.words
        @inline(__always) func folded(_ b:UInt8) -> UInt8 {
            !sensitive && b >= 65 && b <= 90 ? b+32 : b
        }
        @inline(__always) func word(_ b:UInt8) -> Bool {
            (b | 32) &- 97 < 26 || b &- 48 < 10 || b == 95
        }
        return try source.text.utf8.withContiguousStorageIfAvailable { bytes -> Bool in
            // A match needs its final byte. libc scans large negative ranges
            // without running the scalar KMP state machine on each character.
            if source.range.length >= 4096, let base = bytes.baseAddress, let last = needle.last {
                let p = base.advanced(by:source.range.location)
                if memchr(p,Int32(last),source.range.length) == nil,
                   sensitive || !(97...122).contains(last) || memchr(p,Int32(last-32),source.range.length) == nil {
                    return true
                }
            }
            var matched = 0
            for i in source.range.location..<NSMaxRange(source.range) {
                if i & 0xffff == 0 && job.isCancelled { throw CancellationError() }
                let b = folded(bytes[i])
                while matched > 0 && needle[matched] != b { matched = fail[matched-1] }
                if needle[matched] == b { matched += 1 }
                if matched == needle.count {
                    let start = i+1-matched
                    // Transparent boundaries inspect the document, not just the selection.
                    if words && ((start > 0 && word(bytes[start-1])) || (i+1 < bytes.count && word(bytes[i+1]))) {
                        // A rejected candidate may overlap a later valid one.
                        matched = fail[matched-1]
                        continue
                    }
                    try sink?.append(until:start,replacing:matched)
                    record(NSRange(location:start,length:matched),source,text,map)
                    matched = 0
                }
            }
            return true
        } ?? false
    }

    func scan(_ source:SearchSource, replacement:String? = nil) throws {
        if job.isCancelled { throw CancellationError() }
        let text = source.text as NSString
        let area = source.range
        guard area.location >= 0, area.length >= 0, area.location <= text.length, area.length <= text.length-area.location else {
            throw SearchProblem(ui("选区已失效，请重新选择","Select the text again."))
        }
        let map = LineMap()
        let template = replacement.map { options.mode == .extended ? SearchSpec.unescape($0) : $0 }
        if source.owned == nil || template == nil {
            let sink = options.mode == .regex ? nil : template.map { LiteralOutput(text,area.location,$0) }
            if try ascii(source,text,map,sink) || exact(source,text,map,sink) {
                if job.isCancelled { throw CancellationError() }
                if let sink { result.change = try sink.finish(NSMaxRange(area)) }
                result.files += 1
                return
            }
        }
        let output = template == nil ? nil : NSMutableString(capacity:min(area.length,1_048_576))
        var cursor = area.location
        var problem:SearchProblem?
        let start = DispatchTime.now().uptimeNanoseconds
        let flags:NSRegularExpression.MatchingOptions = [.reportProgress,.reportCompletion,.withTransparentBounds,.withoutAnchoringBounds]
        expression.enumerateMatches(in:source.text,options:flags,range:area) { [self] match,state,stop in
            if job.isCancelled { stop.pointee = true; return }
            if state.contains(.internalError) || DispatchTime.now().uptimeNanoseconds-start > 10_000_000_000 {
                problem = SearchProblem(ui("搜索超时或表达式过于复杂，未执行替换","Search timed out or pattern too complex. Nothing replaced."))
                stop.pointee = true
                return
            }
            guard let match else { return }
            let r = match.range
            record(r,source,text,map)
            if let template, let output {
                let value = options.mode == .regex
                    ? expression.replacementString(for:match,in:source.text,offset:0,template:template)
                    : template
                if output.length + (r.location-cursor) + value.utf16.count > 64*1024*1024 {
                    problem = SearchProblem(ui("替换结果超过 64 Mi 个 UTF-16 单元，未修改原文","Replacement exceeds 64 Mi UTF-16 units. No changes."))
                    stop.pointee = true
                    return
                }
                output.append(text.substring(with:NSRange(location:cursor,length:r.location-cursor)))
                output.append(value)
                cursor = NSMaxRange(r)
            }
        }
        if job.isCancelled { throw CancellationError() }
        if let problem { throw problem }
        if let output {
            let tail = NSMaxRange(area)-cursor
            guard output.length+tail <= 64*1024*1024 else { throw SearchProblem(ui("替换结果太长，未修改原文","Replacement too long. No changes.")) }
            output.append(text.substring(with:NSRange(location:cursor,length:tail)))
            result.change = output as String
        }
        result.files += 1
    }

    func scanPages(_ file:PagedFile,identity:UUID,version:UInt64,title:String) throws {
        let needle = options.mode == .extended ? SearchSpec.unescape(options.query) : options.query
        let width = needle.utf16.count
        guard options.mode == .regex || width <= 65536 else { throw SearchProblem(ui("跨区块查找内容最多 65,536 个 UTF-16 单元","Cross-page queries are limited to 65,536 UTF-16 units.")) }
        // A folded Unicode character may expand. Include one extra scalar
        // on either side for whole-word checks, but never trim by grapheme.
        let ahead = options.mode == .regex ? 0 : (options.sensitive ? width : 6*width) + (options.words ? 2 : 0)
        let finalByte = options.sensitive && !options.words ? needle.utf8.last : nil
        let bytesNeeded = needle.utf8.count
        func missing(_ byte:UInt8,_ text:String,limit:Int) -> Bool {
            text.utf8.withContiguousStorageIfAvailable { data in
                guard let ptr = data.baseAddress else { return true }
                return memchr(ptr,Int32(byte),min(limit,data.count)) == nil
            } ?? false
        }
        var cached:[Int:String] = [:]
        func fetch(_ page:Int) throws -> String {
            if let value = cached[page] { return value }
            let value = try file.page(page)
            cached[page] = value
            return value
        }
        var prefix = ""
        consumed = 0
        for index in 0..<file.count {
            if job.isCancelled { throw CancellationError() }
            try autoreleasepool {
                let current = try fetch(index)
                cached[index] = nil
                let size = current.utf16.count
                let label = ui("区块 \(index+1) · ","Page \(index+1) · ")+title
                if options.mode == .regex {
                    var input = SearchSource(current,title:label,identity:identity,revision:version)
                    input.page = index
                    try scan(input)
                    return
                }
                defer {
                    if options.words, let scalar = current.unicodeScalars.last { prefix = String(scalar) }
                }
                if size <= consumed {
                    consumed -= size
                    result.files += 1
                    return
                }
                // Prove absence before allocating a joined buffer. A match
                // starting in this page ends in this page or within needle-1
                // bytes of following text, including when a scalar spans units.
                if let byte = finalByte, size >= 4096, missing(byte,current,limit:Int.max) {
                    var remaining = bytesNeeded-1, k = index+1, absent = true
                    while remaining > 0 && k < file.count {
                        if job.isCancelled { throw CancellationError() }
                        let t = try fetch(k)
                        if !missing(byte,t,limit:remaining) { absent = false; break }
                        remaining -= t.utf8.count
                        k += 1
                    }
                    if absent { consumed = 0; result.files += 1; return }
                }
                let left = prefix.utf16.count
                var text = prefix.isEmpty ? current : prefix+current
                var needed = ahead, next = index+1
                while needed > 0 && next < file.count {
                    if job.isCancelled { throw CancellationError() }
                    let tail = try fetch(next)
                    let length = tail.utf16.count
                    if length <= needed { text += tail }
                    else {
                        // Native UTF-16 view avoids copying an entire NSString
                        // just to take the next few characters.
                        let u = tail.utf16
                        var end = u.index(u.startIndex,offsetBy:needed)
                        if (0xdc00...0xdfff).contains(u[end]) { end = u.index(after:end) }
                        text += String(decoding:u[..<end],as:UTF16.self)
                    }
                    needed -= length
                    next += 1
                }
                let skip = left+consumed
                consumed = 0
                var input = SearchSource(text,title:label,identity:identity,revision:version,
                                         range:NSRange(location:skip,length:text.utf16.count-skip))
                input.page = index
                input.owned = NSRange(location:left,length:size)
                try scan(input)
            }
        }
    }
    func folder(_ root:URL,filters:String) throws {
        let keys:Set<URLResourceKey> = [.isDirectoryKey,.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey,.contentModificationDateKey]
        let rules = try FolderFilter(filters)
        let fs = FileManager.default
        guard let files = fs.enumerator(at:root,includingPropertiesForKeys:Array(keys),
                                         options:[.skipsHiddenFiles,.skipsPackageDescendants],
                                         errorHandler:{ [weak self] _,_ in self?.result.skipped += 1; return true }) else {
            throw SearchProblem(ui("无法读取文件夹","Cannot read folder"))
        }
        for case let url as URL in files {
            if job.isCancelled { throw CancellationError() }
            try autoreleasepool {
                guard let meta = try? url.resourceValues(forKeys:keys), meta.isSymbolicLink != true else {
                    result.skipped += 1
                    return
                }
                if meta.isDirectory == true {
                    if rules.hasFolderRules && rules.prune(url.pathComponents.suffix(files.level)) {
                        files.skipDescendants()
                    }
                    return
                }
                guard meta.isRegularFile == true else { return }
                let relative = url.pathComponents.suffix(files.level)
                guard rules.accepts(relative) else { return }
                guard let size = meta.fileSize, size <= 32*1024*1024,
                      let data = try? Data(contentsOf:url), let (_,text) = try? Encoding.decode(data) else {
                    result.skipped += 1
                    return
                }
                let title = relative.joined(separator:"/")
                try scan(SearchSource(text,title:title,url:url,date:meta.contentModificationDate))
            }
        }
    }
}
