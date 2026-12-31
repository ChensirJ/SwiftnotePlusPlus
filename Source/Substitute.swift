import Cocoa

struct Substitute {
    enum Part { case text(String), group(Int) }
    let range:String
    let pattern:NSRegularExpression
    let parts:[Part]
    let global:Bool
    let countOnly:Bool
    static let head = try! NSRegularExpression(pattern:#"^(%|'<,'>|(?:[0-9]+|[.$])(?:,(?:[0-9]+|[.$]))?)?s(?:ubstitute)?([/#|!:;@~])"#)
    init?(_ command:String,ending:String) {
        let raw = command as NSString
        guard raw.length <= 8192,let m = Self.head.firstMatch(in:command,range:NSRange(location:0,length:raw.length)) else { return nil }
        range = m.range(at:1).location == NSNotFound ? "" : raw.substring(with:m.range(at:1))
        let separator = Character(raw.substring(with:m.range(at:2)))
        var fields = [""], escaped = false
        for c in raw.substring(from:NSMaxRange(m.range)) {
            if escaped {
                if c != separator { fields[fields.count-1].append("\\") }
                else if fields.count == 1 { fields[0] += NSRegularExpression.escapedPattern(for:String(c)); escaped = false; continue }
                fields[fields.count-1].append(c)
                escaped = false
            } else if c == "\\" { escaped = true }
            else if c == separator { fields.append("") }
            else { fields[fields.count-1].append(c) }
        }
        guard !escaped, (2...3).contains(fields.count), !fields[0].isEmpty else { return nil }
        let flags = fields.count == 3 ? fields[2] : ""
        guard flags.allSatisfy({ "giIn".contains($0) }), !(flags.contains("i") && flags.contains("I")) else { return nil }
        global = flags.contains("g")
        countOnly = flags.contains("n")
        guard let regex = try? NSRegularExpression(pattern:fields[0],options:flags.contains("i") ? [.caseInsensitive] : []) else { return nil }
        pattern = regex
        var tokens:[Part] = [], literal = ""
        for c in fields[1] {
            if escaped {
                escaped = false
                if let n = Int(String(c)) {
                    guard n <= regex.numberOfCaptureGroups else { return nil }
                    if !literal.isEmpty { tokens.append(.text(literal)); literal = "" }
                    tokens.append(.group(n))
                } else if c == "r" { literal += ending }
                else if c == "t" { literal += "\t" }
                else if c == "&" || c == "\\" { literal.append(c) }
                else { return nil }
            } else if c == "\\" { escaped = true }
            else if c == "&" {
                if !literal.isEmpty { tokens.append(.text(literal)); literal = "" }
                tokens.append(.group(0))
            } else { literal.append(c) }
        }
        guard !escaped, tokens.count <= 128 else { return nil }
        if !literal.isEmpty { tokens.append(.text(literal)) }
        parts = tokens
    }

    func apply(_ source:String) -> (String,Int)? {
        let s = source as NSString
        let out = NSMutableString(capacity:s.length)
        var cursor = 0, count = 0, failed = false, i = 0
        let deadline = ProcessInfo.processInfo.systemUptime + 4
        func append(_ text:String) {
            if out.length + text.utf16.count > 16_777_216 { failed = true }
            else { out.append(text) }
        }
        repeat {
            var end = 0, body = 0
            if i < s.length { s.getLineStart(nil,end:&end,contentsEnd:&body,for:NSRange(location:i,length:0)) }
            let input = s.substring(with:NSRange(location:i,length:body-i))
            let line = NSRange(location:0,length:body-i)
            pattern.enumerateMatches(in:input,options:.reportProgress,range:line) { hit,flags,stop in
                if flags.contains(.internalError) || ProcessInfo.processInfo.systemUptime > deadline {
                    failed = true; stop.pointee = true; return
                }
                guard let hit else { return }
                count += 1
                if count > 500_000 { failed = true; stop.pointee = true; return }
                if !countOnly {
                    append(s.substring(with:NSRange(location:cursor,length:i+hit.range.location-cursor)))
                    for part in parts {
                        if failed { break }
                        switch part {
                        case .text(let value): append(value)
                        case .group(let index):
                            let r = hit.range(at:index)
                            if r.location != NSNotFound { append((input as NSString).substring(with:r)) }
                        }
                    }
                    cursor = i+NSMaxRange(hit.range)
                }
                if !global || failed { stop.pointee = true }
            }
            if failed || ProcessInfo.processInfo.systemUptime > deadline { return nil }
            i = end
        } while i < s.length
        if countOnly || count == 0 { return (source,count) }
        append(s.substring(from:cursor))
        return failed ? nil : (out as String,count)
    }
}

extension Editor {
    func substitute(_ command:String,doc:Note) {
        let selection = selectedRange()
        guard let plan = Substitute(command,ending:ending.text), isEditable, doc.pages == nil,
              multi.isEmpty, !transforming, !hasMarkedText(), !tape.playing, tape.recording == nil else {
            doc.statusMessage(ui("替换命令无效或文档不可用","Invalid substitution or unavailable document.")); return
        }
        let area:NSRange
        switch plan.range {
        case "%": area = span(0,backing.length)
        case "": area = row(at:selection.location).body
        case "'<,'>":
            guard selection.length > 0 else { NSSound.beep(); return }
            area = selectedRows(selection)
        default:
            func position(_ address:Substring) -> Int? {
                if address == "." { return row(at:selection.location).start }
                if address == "$" { return row(at:backing.length).start }
                guard let line = Int(address), line > 0 else { return nil }
                return doc.offset(line:line)
            }
            let bounds = plan.range.split(separator:",")
            guard let a = position(bounds.first!),let b = position(bounds.last!),a <= b else {
                doc.statusMessage(ui("行范围无效","Invalid line range.")); return
            }
            area = span(a,row(at:b).content)
        }
        guard area.length <= 8_388_608 else { doc.statusMessage(ui("请缩小替换范围","Choose a smaller range.")); return }
        let revision = doc.revision, source = backing.substring(with:area)
        transforming = true
        DispatchQueue.global(qos:.userInitiated).async { [weak self,weak doc] in
            let result = plan.apply(source)
            DispatchQueue.main.async { [weak self,weak doc] in
                guard let self,let doc else { return }
                self.transforming = false
                guard self.window != nil, self.isEditable, !self.hasMarkedText(), self.multi.isEmpty,
                      self.mode == 1, self.selectedRange() == selection, doc.revision == revision else {
                    doc.statusMessage(ui("文档或选区已改变，取消替换","Document or selection changed. Substitution cancelled.")); return
                }
                guard let (value,n) = result else {
                    doc.statusMessage(ui("替换超时或超出限制","Substitution timed out or exceeded limits.")); return
                }
                if !plan.countOnly && !source.utf8.elementsEqual(value.utf8) {
                    self.vim.reset()
                    self.replace(area,with:value,caret:area.location)
                    self.undoManager?.setActionName(ui("Vim 替换","Vim Substitute"))
                }
                doc.statusMessage(plan.countOnly ? ui("匹配：\(n)","Matches: \(n)") : ui("替换：\(n)","Substitutions: \(n)"))
            }
        }
    }
}
