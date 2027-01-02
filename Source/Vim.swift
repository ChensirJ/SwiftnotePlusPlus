import Cocoa

final class VimState {
    var insert = false
    var marks:[String:Int] = [:]
    var anchor:Int?
    var head = 0
    var linewise = false
    var argument:String?
    var lastFind:(String,String)?
    var pending = ""
    var count = 0
    var outer = 0
    static let clipBudget = 8 * 1024 * 1024
    var register:Clip?
    var selectedRegister:String?
    var clips:[String:Clip] = [:]
    var clipOrder:[String] = []
    var clipUnits = 0
    var label:String {
        if insert { return "INSERT" }
        let base = anchor == nil ? "NORMAL" : linewise ? "V-LINE" : "VISUAL"
        let prefix = selectedRegister.map { "\"" + $0 } ?? ""
        let digits = prefix + (outer == 0 ? "" : String(outer))+pending+(count == 0 ? "" : String(count))
        if let argument { return base+" · "+digits+argument }
        return digits.isEmpty ? base : "\(base) · \(digits)"
    }
    func reset() {
        selectedRegister = nil
        insert = false
        anchor = nil
        linewise = false
        argument = nil
        pending = ""
        count = 0
        outer = 0
    }
}

extension Editor {
    // Vim small words distinguish punctuation runs; W/B treat them as part of a WORD.
    private func kind(_ index:Int,wide:Bool) -> Int {
        let u = backing.character(at:index)
        if u == 95 { return 1 }
        guard let scalar = Unicode.Scalar(u) else { return 2 }
        if CharacterSet.whitespacesAndNewlines.contains(scalar) { return 0 }
        return wide || CharacterSet.alphanumerics.contains(scalar) ? 1 : 2
    }

    func word(_ from:Int,_ key:String) -> Int {
        var i = from
        let n = backing.length, wide = key == key.uppercased()
        if key == "ge" || key == "gE" {
            let whole = key == "gE"
            if i < n {
                let current = kind(i,wide:whole)
                while i > 0 && kind(previous(i),wide:whole) == current { i = previous(i) }
            }
            while i > 0 {
                i = previous(i)
                if kind(i,wide:whole) != 0 { break }
            }
        } else if key.lowercased() == "b" {
            while i > 0 && kind(previous(i),wide:wide) == 0 { i = previous(i) }
            guard i > 0 else { return i }
            let first = kind(previous(i),wide:wide)
            while i > 0 && kind(previous(i),wide:wide) == first { i = previous(i) }
        } else if key.lowercased() == "e" {
            i = next(i)
            while i < n && kind(i,wide:wide) == 0 { i = next(i) }
            guard i < n else { return i }
            let first = kind(i,wide:wide)
            while next(i) < n && kind(next(i),wide:wide) == first { i = next(i) }
        } else if i < n {
            let first = kind(i,wide:wide)
            while i < n && kind(i,wide:wide) == first { i = next(i) }
            while i < n && kind(i,wide:wide) == 0 { i = next(i) }
        }
        return i
    }

    private func nonblank(_ line:Row) -> Int {
        let range = backing.rangeOfCharacter(from:.whitespaces.inverted,options:[],range:line.body)
        return range.location == NSNotFound ? line.content : range.location
    }

    private func vimMotion(_ key:String,from p:Int,count:Int,explicit:Bool,operating:Bool) -> Int? {
        let line = row(at:p)
        var q = p
        switch key {
        case "{","}": return paragraphBoundary(p,backward:key == "{",count:count)
        case "h","l":
            for _ in 0..<count {
                if key == "h" && q > line.start { q = previous(q) }
                else if key == "l" && q < line.content { q = next(q) }
                else { break }
            }
        case "j","k": q = vertical(p,by:key == "j" ? count : -count)
        case "+","-","_":
            let delta = key == "_" ? count - 1 : (key == "+" ? count : -count)
            q = nonblank(row(at:vertical(p,by:delta)))
        case "g_":
            let target = row(at:vertical(p,by:count-1))
            q = target.content
            while q > target.start {
                q = previous(q)
                if kind(q,wide:false) != 0 { break }
            }
        case "0": q = line.start
        case "^": q = nonblank(line)
        case "$": q = row(at:vertical(p,by:count-1)).content
        case "gg","G":
            if explicit, let document = window?.windowController?.document as? Note {
                q = document.offset(line:count) ?? backing.length
            } else { q = key == "gg" ? 0 : backing.length }
            q = nonblank(row(at:q))
        case "w","b","e","W","B","E","ge","gE":
            for _ in 0..<count {
                let dest = word(q,key)
                if dest == q {
                    if operating && (key == "ge" || key == "gE") { cursor(q); return nil }
                    break
                }
                q = dest
            }
        default: return nil
        }
        return q
    }

    private func visual(_ position:Int) {
        guard let anchor = vim.anchor else { return }
        let a = min(anchor,position), b = max(anchor,position)
        vim.head = position
        let range = vim.linewise ? span(row(at:a).start,row(at:b).end) : span(a,next(b))
        setSelectedRange(range)
        scrollRangeToVisible(NSRange(location:position,length:0))
    }

    private func operate(_ op:String,_ selection:NSRange,lines:Bool,origin:Int) {
        let s = backing
        guard selection.location <= s.length, selection.length <= s.length-selection.location else { return }
        if ["gu","gU","g~"].contains(op) {
            convertCase(op == "gu" ? .lower : op == "gU" ? .upper : .swap,selection,landing:.start)
            return
        }
        let name = vim.selectedRegister
        let text = name == "_" ? "" : s.substring(with:selection)
        let terminated = lines && selection.length > 0 && [10,13,133,8232,8233].contains(s.character(at:NSMaxRange(selection)-1))
        vim.reset()
        if op == ">" || op == "<" {
            indent(selection,reverse:op == "<")
            return
        }
        if (selection.length > 0 || lines) && !vim.saveClip((text,lines),operation:op,name:name,ending:ending.text) {
            (delegate as? Note)?.statusMessage(ui("寄存器容量不足，未编辑","Register too large. No edit applied."))
            return
        }
        if op == "y" { cursor(origin); return }
        var removal = selection
        if lines && op == "d" && NSMaxRange(selection) == s.length &&
            selection.location > 0 && !terminated {
            removal = span(previous(selection.location),s.length)
        }
        let replacement = lines && op == "c" && terminated ? ending.text : ""
        if removal.length > 0 { replace(removal,with:replacement,caret:removal.location) }
        if op == "c" { vim.insert = true }
    }

    private func put(before:Bool,count:Int,position:Int) {
        guard let register = vim.clip(vim.selectedRegister) else { NSSound.beep(); return }
        var value = register.text
        guard count == 1 || value.utf16.count+2 <= 16*1024*1024/count else { NSSound.beep(); return }
        let line = row(at:position)
        var at = before ? position : min(next(position),line.content)
        var caret = at
        if register.linewise {
            if value.last?.isNewline != true { value += ending.text }
            value = String(repeating:value,count:count)
            at = before ? line.start : line.end
            caret = at
            if !before && line.content == line.end {
                if value.last?.isNewline == true { value.removeLast() }
                value = ending.text+value
                caret += ending.text.utf16.count
            }
        } else {
            value = String(repeating:value,count:count)
            caret = at+value.utf16.count-(value.last.map { String($0).utf16.count } ?? 0)
        }
        replace(NSRange(location:at,length:0),with:value,caret:caret)
    }

    func normal(_ key:String) {
        defer { refresh() }
        let v = vim
        let selected = selectedRange()
        let p = v.anchor == nil ? selected.location : min(v.head,backing.length)
        let isVisual = v.anchor != nil
        let n = min(99999,max(1,v.outer)*max(1,v.count))
        if vimTape(key,count:n) { return }
        if v.argument == "\"" {
            v.argument = nil
            guard VimState.validRegister(key) else { v.reset(); NSSound.beep(); return }
            v.selectedRegister = key
            return
        }
        if key == "\"" && v.pending.isEmpty && v.argument == nil {
            v.argument = key
            return
        }
        defer {
            if v.pending.isEmpty && v.argument == nil && v.count == 0 { v.selectedRegister = nil }
        }
        if v.argument == nil && ["u","U","~"].contains(key) {
            if isVisual && (v.pending.isEmpty || v.pending == "g") {
                operate("g"+key,selected,lines:v.linewise,origin:p)
                return
            }
            if v.pending == "g" {
                v.pending += key; v.outer = v.count; v.count = 0
                return
            }
            if v.pending.isEmpty && key == "~" {
                v.reset()
                let limit = row(at:p).content
                var end = p
                for _ in 0..<n { if end >= limit { break }; end = next(end) }
                convertCase(.swap,span(p,end),landing:.normal)
                return
            }
        }
        if v.pending == "g" && key == "c" {
            if isVisual { v.reset(); toggleLineComment(nil) } else { v.pending = "gc" }
            return
        }
        if v.pending == "gc" {
            v.reset()
            if key == "c" {
                if n > 1 { setSelectedRange(span(row(at:p).start,row(at:vertical(p,by:n-1)).end)) }
                toggleLineComment(nil)
            }
            return
        }
        if let prefix = v.argument {
            let op = v.pending
            v.argument = nil; v.pending = ""; v.count = 0; v.outer = 0
            if prefix == "m" || prefix == "'" || prefix == "`" {
                if prefix == "m" {
                    if VimState.localMark(key) { v.marks[key] = p }
                    else { NSSound.beep() }
                    return
                }
                let name = (key == "'" || key == "`") ? "'" : key
                guard let target = v.marks[name], target <= backing.length else {
                    if tape.playing { tape.error = true } else { NSSound.beep() }
                    return
                }
                let linewise = prefix == "'"
                let q = linewise ? nonblank(row(at:target)) : target
                if isVisual { visual(q) }
                else if op.isEmpty {
                    v.marks["'"] = p
                    cursor(q)
                } else {
                    let area = linewise ? span(row(at:min(p,q)).start,row(at:max(p,q)).end) : span(p,q)
                    if area.length > 0 { operate(op,area,lines:linewise,origin:p) }
                }
                return
            }
            if prefix == "z" {
                guard let doc = delegate as? Note else { return }
                if key == "M" { doc.foldAll(); return }
                if key == "R" { doc.expandFolds(nil); return }
                let header = row(at:p).content
                let folded = doc.folds.contains(header)
                if key == "a" || (key == "o" && folded) || (key == "c" && !folded) {
                    v.reset()
                    doc.foldBlock(selected)
                }
                return
            }
            if prefix == "i" || prefix == "a" {
                guard let r = textObject(at:p,key:key,around:prefix == "a",count:n) else { return }
                if isVisual {
                    v.linewise = key == "p"; v.anchor = r.location
                    v.head = r.length > 0 ? previous(NSMaxRange(r)) : r.location
                    setSelectedRange(r); scrollRangeToVisible(r)
                } else {
                    if r.length == 0 && op == "c" { cursor(r.location) }
                    operate(op,r,lines:key == "p",origin:p)
                }
            } else if prefix == "r" {
                guard key.count == 1, key.first?.isNewline == false,
                      key.utf16.count <= 16*1024*1024/n,
                      let scalar = key.unicodeScalars.first, scalar.value >= 32,
                      !(0xF700...0xF8FF).contains(scalar.value), scalar.value != 127 else { return }
                var end = p
                let limit = row(at:p).content
                for _ in 0..<n { guard end < limit else { return }; end = next(end) }
                replace(span(p,end),with:String(repeating:key,count:n),caret:p+(n-1)*key.utf16.count)
            } else {
                v.lastFind = (prefix,key)
                seek(prefix,key,at:p,count:n,op:op,repeating:false)
            }
            return
        }
        if (key == "m" && v.pending.isEmpty) || (["'","`"].contains(key) && ["","d","c","y",">","<","gu","gU","g~"].contains(v.pending)) {
            v.argument = key
            return
        }
        if (key == "z" && v.pending.isEmpty) || ["f","F","t","T"].contains(key) || (key == "r" && v.pending.isEmpty && !isVisual) ||
            (["i","a"].contains(key) && (isVisual || ["c","d","y","gu","gU","g~"].contains(v.pending))) {
            if !v.pending.hasSuffix("g") { v.argument = key }
            return
        }
        if key == ";" || key == "," || key == "%" {
            let op = v.pending
            v.pending = ""; v.outer = 0; v.count = 0
            guard !op.hasSuffix("g") else { return }
            if key == "%" {
                let markup = markupPair(p)
                if !op.isEmpty, let area = markup?.area {
                    operate(op,area,lines:false,origin:p)
                    return
                }
                guard let q = markup?.target ?? matching(p,scanLine:true) else { return }
                if isVisual { visual(q) }
                else if op.isEmpty { cursor(q) }
                else { operate(op,span(min(p,q),next(max(p,q))),lines:false,origin:p) }
            } else if let (prefix,target) = v.lastFind {
                let reverse = ["f":"F","F":"f","t":"T","T":"t"]
                seek(key == "," ? reverse[prefix] ?? prefix : prefix,target,at:p,count:n,op:op,repeating:true)
            }
            return
        }
        if let digit = Int(key), (0...9).contains(digit), digit > 0 || v.count > 0 {
            v.count = min(99999,v.count*10+digit)
            return
        }
        if !isVisual && v.pending.isEmpty && ["d","c","y",">","<"].contains(key) {
            v.pending = key
            v.outer = v.count
            v.count = 0
            return
        }
        if key == "g" && !v.pending.hasSuffix("g") { v.pending += "g"; return }
        let explicit = v.count > 0 || v.outer > 0
        let motion = v.pending.hasSuffix("g") ? "g"+key : key
        let op = v.pending.hasSuffix("g") ? String(v.pending.dropLast()) : v.pending
        v.pending = ""
        v.count = 0
        v.outer = 0
        let line = row(at:p)
        if op.isEmpty && (motion == "J" || motion == "gJ") {
            joinRows(count:max(2,n),raw:motion == "gJ",selection:isVisual)
            return
        }
        if isVisual && ["y","d","c","x",">","<"].contains(key) {
            operate(key == "x" ? "d" : key,selected,lines:v.linewise,origin:selected.location)
            return
        }
        if !op.isEmpty && (op == motion || (["gu","gU","g~"].contains(op) && op == "g"+motion)) {
            let last = row(at:vertical(p,by:n-1))
            operate(op,span(line.start,last.end),lines:true,origin:p)
            return
        }
        if var q = vimMotion(motion,from:p,count:n,explicit:explicit,operating:!op.isEmpty) {
            if !op.isEmpty {
                if ["j","k","G","gg","+","-","_"].contains(motion) {
                    let range = span(row(at:min(p,q)).start,row(at:max(p,q)).end)
                    operate(op,range,lines:true,origin:p)
                } else if ["ge","gE","g_"].contains(motion) {
                    let high = max(p,q)
                    let end = high < row(at:high).content ? next(high) : high
                    if end > min(p,q) { operate(op,span(min(p,q),end),lines:false,origin:p) }
                } else {
                    if motion == "e" || motion == "E" { q = next(q) }
                    if (motion == "w" || motion == "W") && q > p {
                        if q > line.content && n == 1 { q = line.content }
                        if op == "c" && p < line.content && kind(p,wide:false) != 0 {
                            while q > p && kind(previous(q),wide:false) == 0 { q = previous(q) }
                        }
                    }
                    operate(op,span(p,q),lines:false,origin:p)
                }
            } else {
                let goal = row(at:q)
                if q == goal.content && q > goal.start { q = previous(q) }
                if isVisual { visual(q) } else { cursor(q) }
            }
            return
        }
        guard op.isEmpty else { return }
        if key == "v" || key == "V" {
            if isVisual && v.linewise == (key == "V") { v.reset(); cursor(p); return }
            if !isVisual { v.anchor = p }
            v.linewise = key == "V"
            visual(p)
            return
        }
        if isVisual {
            if key == ":" && !tape.playing { commandPrompt() }
            return
        }
        switch key {
        case "i": v.insert = true
        case "a": cursor(min(line.content,next(p))); v.insert = true
        case "A": cursor(line.content); v.insert = true
        case "I": cursor(nonblank(line)); v.insert = true
        case "o","O":
            openVimLine(line,below:key == "o")
        case "D","C": operate(key == "C" ? "c" : "d",span(p,line.content),lines:false,origin:p)
        case "x","X","s":
            var q = p
            for _ in 0..<n {
                if key == "X" && q > line.start { q = previous(q) }
                else if key != "X" && q < line.content { q = next(q) }
                else { break }
            }
            operate(key == "s" ? "c" : "d",selected.length > 0 ? selected : span(p,q),lines:false,origin:p)
        case "p","P": put(before:key == "P",count:n,position:p)
        case "u": undoManager?.undo()
        case "/": showFind()
        case "n": findAction(2)
        case "N": findAction(3)
        case ":": commandPrompt()
        default: break
        }
    }
}

extension Editor {
    private func seek(_ prefix:String,_ key:String,at p:Int,count:Int,op:String,repeating:Bool) {
        guard key.count == 1 else { return }
        let forward = prefix == "f" || prefix == "t"
        let till = prefix == "t" || prefix == "T"
        let line = row(at:p)
        var q = p, remaining = count
        while remaining > 0 {
            guard forward ? q < line.content : q > line.start else { return }
            q = forward ? next(q) : previous(q)
            guard q < line.content else { return }
            if backing.substring(with:span(q,next(q))) == key {
                if till && repeating && (forward ? previous(q) : next(q)) == p { continue }
                remaining -= 1
            }
        }
        if till { q = forward ? previous(q) : next(q) }
        if vim.anchor != nil { visual(q) }
        else if op.isEmpty { cursor(q) }
        else { operate(op,forward ? span(p,next(q)) : span(q,p),lines:false,origin:p) }
    }
    private func textObject(at p:Int,key:String,around:Bool,count:Int) -> NSRange? {
        if key == "p" { return paragraphObject(p,around:around,count:count) }
        if key == "t" {
            guard let tag = markupPair(p,depth:count) else { return nil }
            return around ? tag.area : tag.inner
        }
        if key == "w" || key == "W" {
            let line = row(at:p), wide = key == "W"
            guard p < line.content else { return nil }
            var a = p, b = p
            let k = kind(p,wide:wide)
            while a > line.start && kind(previous(a),wide:wide) == k { a = previous(a) }
            for i in 0..<count {
                if i > 0 || (around && k == 0) {
                    while b < line.content && kind(b,wide:wide) == 0 { b = next(b) }
                }
                guard b < line.content else { return nil }
                let group = kind(b,wide:wide)
                while b < line.content && kind(b,wide:wide) == group { b = next(b) }
            }
            if around && k != 0 {
                let old = b
                while b < line.content && kind(b,wide:wide) == 0 { b = next(b) }
                if b == old {
                    while a > line.start && kind(previous(a),wide:wide) == 0 { a = previous(a) }
                }
            }
            return span(a,b)
        }
        let opens:[String:UInt16] = ["(":40,")":40,"b":40,"[":91,"]":91,"{":123,"}":123,"B":123,"\"":34,"'":39,"\u{60}":96]
        guard let open = opens[key], let r = pairs(at:p).enclosing(p,opening:open,depth:count) else { return nil }
        return around ? r : NSRange(location:r.location+1,length:r.length-2)
    }
}

enum ExAddress {
    static let atom = #"(?:[0-9]+|[.$])(?:[+-][0-9]*)?|[+-][0-9]*"#
    static let prefix = #"^(%|'<,'>|(?:\#(atom))(?:,(?:\#(atom)))?)?"#
}

extension Editor {
    // Resolve both comma-separated addresses relative to the original point.
    // Never treat the empty position after a final newline as an extra Ex line.
    func exOffset(_ token:Substring,current:Int,doc:Note) -> Int? {
        guard token.utf8.count <= 64 else { return nil }
        let base = token.prefix { $0 != "+" && $0 != "-" }
        let suffix = token.dropFirst(base.count)
        let offset:Int
        if base == "$" || base == "." || base.isEmpty {
            let limit = backing.length == 0 ? 0 : previous(backing.length)
            offset = row(at:base == "$" ? limit : min(current,limit)).start
        } else {
            guard let n = Int(base), n > 0, n <= backing.length || n == 1,
                  let start = doc.offset(line:n), start == 0 || start < backing.length else { return nil }
            offset = start
        }
        guard let sign = suffix.first else { return offset }
        let digits = suffix.dropFirst()
        guard let delta = digits.isEmpty ? 1 : Int(digits), delta <= backing.length else { return nil }
        let line = doc.position(offset).0
        let target = line + (sign == "-" ? -delta : delta)
        guard target > 0, let start = doc.offset(line:target),
              start == 0 || start < backing.length else { return nil }
        return start
    }
}

extension Editor {
    private static let lineCommand = try! NSRegularExpression(pattern:
        #"\#(ExAddress.prefix)\h*(d(?:elete)?|y(?:ank)?)(?:\h+([a-zA-Z_]))?(?:\h+([0-9]+))?\z"#)

    private static let transferCommand = try! NSRegularExpression(pattern:
        #"\#(ExAddress.prefix)\h*(m(?:ove)?|co(?:py)?|t)\h*(\#(ExAddress.atom))\z"#)

    // One contiguous edit. Rotate the two blocks around the separator
    // between them; the final terminator (or its absence) stays in place.
    private func transferExRows(first:Int,last:Row,after:Int,move:Bool) {
        let destination = after == 0 ? nil : row(at:previous(after))
        let target:NSRange, output:String, start:Int
        func text(_ a:Int,_ b:Int) -> String { backing.substring(with:span(a,b)) }
        if move {
            let down = after > last.end
            let left = min(after,first)
            let middle = down ? last : row(at:previous(first))
            let right = down ? destination! : last
            let second = text(middle.end,right.content)
            let gap = text(middle.content,middle.end)
            target = span(left,right.content)
            output = second + gap + text(left,middle.content)
            start = down ? left + second.utf16.count + gap.utf16.count : left
        } else {
            let body = text(first,last.content)
            let separator = last.content == last.end ? ending.text : text(last.content,last.end)
            let append = destination.map { $0.content == $0.end } ?? false
            target = span(after,after)
            output = append ? separator + body : body + separator
            start = after + (append ? separator.utf16.count : 0)
        }
        vim.reset()
        if !output.utf8.elementsEqual(backing.substring(with:target).utf8) {
            replace(target,with:output)
        }
        cursor(nonblank(row(at:start + (last.start-first))))
        refresh()
    }

    func executeLineCommand(_ input:String,doc:Note) -> Bool {
        let raw = input as NSString
        guard raw.length <= 256 else { return false }
        let range = span(0,raw.length)
        let transfer = Self.transferCommand.firstMatch(in:input,range:range)
        guard let match = transfer ?? Self.lineCommand.firstMatch(in:input,range:range) else { return false }
        func field(_ n:Int) -> String? {
            let r = match.range(at:n)
            return r.location == NSNotFound ? nil : raw.substring(with:r)
        }
        func invalid() -> Bool {
            doc.statusMessage(ui("行范围无效或文档正忙，未执行","Invalid line range or document busy. No action taken."))
            return true
        }
        let deleting = field(2)!.hasPrefix("d")
        guard doc.pages == nil, multi.isEmpty, !transforming, !hasMarkedText(),
              !tape.playing, (!deleting && transfer == nil) || isEditable else { return invalid() }
        let selection = selectedRange()
        let length = backing.length
        guard length > 0 else { return true }
        // A terminal newline belongs to the preceding line, not a new Ex address.
        let last = row(at:previous(length)).start
        let current = min(last,row(at:selection.location).start)
        func position(_ token:Substring) -> Int? {
            exOffset(token,current:selection.location,doc:doc)
        }
        var first = current, end = current
        switch field(1) ?? (vim.anchor == nil ? "." : "'<,'>") {
        case "%": first = 0; end = last
        case "'<,'>":
            guard selection.length > 0 else { return invalid() }
            first = row(at:selection.location).start
            end = row(at:previous(NSMaxRange(selection))).start
        case let address:
            let parts = address.split(separator:",")
            guard let a = position(parts[0]), let b = position(parts.last!), a <= b else { return invalid() }
            first = a; end = b
        }
        if transfer != nil, let address = field(3) {
            let move = field(2)!.hasPrefix("m")
            let after:Int
            if address == "0" { after = 0 }
            else if let destination = position(address[...]) { after = row(at:destination).end }
            else { return invalid() }
            let tail = row(at:end)
            if move {
                if after == first || after == tail.end { return true }
                if after > first && after < tail.end { return invalid() }
            }
            transferExRows(first:first,last:tail,after:after,move:move)
            return true
        }
        if let count = field(4) {
            guard let n = Int(count), n > 0, n <= Int32.max else { return invalid() }
            first = end
            end = min(last,doc.offset(line:doc.position(first).0+n-1) ?? last)
        }
        let area = span(first,row(at:end).end)
        vim.selectedRegister = field(3)
        operate(deleting ? "d" : "y",area,lines:true,origin:selection.location)
        if deleting && backing.length < length && backing.length > 0 {
            cursor(nonblank(row(at:min(first,previous(backing.length)))))
        }
        refresh()
        return true
    }
}
