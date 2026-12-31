import Cocoa

extension Language {
    var markup:Bool { self == .html || self == .xml }
}

enum Markup {
    struct Tag {
        let range:NSRange
        let name:NSRange
        let closing:Bool
        let single:Bool
    }
    static let void:Set<String> = ["area","base","br","col","embed","hr","img","input","link","meta","param","source","track","wbr"]
    static let attributes = try! NSRegularExpression(pattern:#"("[^"]*"|'[^']*')|([\w:.-]+)(?=\s*=)"#)

    // One forward pass. Only quoted values can contain angle brackets.
    static func scan(_ s:NSString,comment:(NSRange)->Void = {_ in},tag:(Tag)->Bool) {
        var i = 0
        let length = s.length
        func has(_ prefix:String) -> Bool {
            let n = prefix.utf16.count
            return i+n <= length && s.range(of:prefix,options:.literal,range:NSRange(location:i,length:n)).location == i
        }
        while i < length {
            let open = s.range(of:"<",options:.literal,range:NSRange(location:i,length:length-i))
            guard open.location != NSNotFound else { return }
            i = open.location
            let start = i
            if has("<!--") || has("<![CDATA[") {
                let terminator = has("<!--") ? "-->" : "]]>"
                i += terminator == "-->" ? 4 : 9
                let end = s.range(of:terminator,options:.literal,range:NSRange(location:i,length:length-i))
                i = end.location == NSNotFound ? length : NSMaxRange(end)
                comment(NSRange(location:start,length:i-start))
                continue
            }
            i += 1
            let closing = i < length && s.character(at:i) == 47
            if closing { i += 1 }
            let name = i
            while i < length {
                let c = s.character(at:i)
                if c <= 32 || c == 47 || c == 62 || c == 60 { break }
                i += 1
            }
            if name == i { continue }
            let token = NSRange(location:name,length:i-name)
            var quote:UInt16 = 0
            while i < length {
                let c = s.character(at:i)
                if quote != 0 {
                    if c == quote { quote = 0 }
                } else if c == 34 || c == 39 { quote = c }
                else if c == 60 { break }
                else if c == 62 {
                    let single = s.character(at:i-1) == 47 || [33,63].contains(s.character(at:name))
                    i += 1
                    if !tag(Tag(range:NSRange(location:start,length:i-start),name:token,closing:closing,single:single)) { return }
                    break
                }
                i += 1
            }
        }
    }

    static func highlight(_ source:String,_ apply:(NSRange,NSColor)->Void) {
        let text = source as NSString
        scan(text,comment:{ apply($0,.systemGreen) }) { tag in
            apply(tag.name,.systemPurple)
            let start = NSMaxRange(tag.name)
            for m in attributes.matches(in:source,range:NSRange(location:start,length:NSMaxRange(tag.range)-start)) {
                apply(m.range,m.range(at:1).location == NSNotFound ? .systemBlue : .systemRed)
            }
            return true
        }
    }

    static func pair(_ text:NSString,point:Int,html:Bool,depth:Int = 0) -> (target:Int,area:NSRange,inner:NSRange)? {
        var remaining = depth
        guard point >= 0, point <= text.length, text.length <= 2_097_152 else { return nil }
        var stack:[(String,Tag)] = []
        var result:(Int,NSRange,NSRange)?
        scan(text) { tag in
            if tag.single || tag.name.length > 512 { return true }
            let raw = text.substring(with:tag.name)
            let name = html ? raw.lowercased() : raw
            if html && void.contains(name) { return true }
            if tag.closing {
                guard let (key,left) = stack.popLast(), key == name else { stack.removeAll(); return true }
                let area = NSUnionRange(left.range,tag.range)
                if depth > 0 {
                    guard NSLocationInRange(point,area) else { return true }
                    remaining -= 1
                    guard remaining == 0 else { return true }
                } else if !NSLocationInRange(point,left.range) && !NSLocationInRange(point,tag.range) {
                    return true
                }
                let start = NSMaxRange(left.range)
                result = (point < tag.range.location ? tag.range.location : left.range.location,
                          area,NSRange(location:start,length:tag.range.location-start))
                return false
            } else {
                guard stack.count < 4096 else { return false }
                stack.append((name,tag))
            }
            return true
        }
        return result
    }
}

extension Editor {
    func markupPair(_ point:Int,depth:Int = 0) -> (target:Int,area:NSRange,inner:NSRange)? {
        guard let doc = delegate as? Note, doc.active.markup else { return nil }
        return Markup.pair(backing,point:point,html:doc.active == .html,depth:depth)
    }
    func markupComment() {
        guard isEditable,!hasMarkedText(),multi.isEmpty,!transforming,!tape.playing else { return }
        let r = selectedRange()
        let area = r.length > 0 ? r : row(at:r.location).body
        let text = backing.substring(with:area)
        let value:String
        if text.hasPrefix("<!--"), text.hasSuffix("-->"), area.length >= 7 {
            value = (text as NSString).substring(with:NSRange(location:4,length:area.length-7))
            guard !value.contains("--") else { NSSound.beep(); return }
        } else {
            guard !text.contains("--"),!text.hasSuffix("-") else { NSSound.beep(); return }
            value = "<!--" + text + "-->"
        }
        replace(area,with:value,caret:area.location)
        if r.length > 0 { setSelectedRange(NSRange(location:area.location,length:value.utf16.count)) }
    }
}

extension Editor {
    // Restrict automatic edits to keyboard input and bounded, unambiguous contexts.
    func closeTypedTag() -> Bool {
        let r = selectedRange()
        guard isEditable, multi.isEmpty, !hasMarkedText(), tape.recording == nil,
              let lang = (delegate as? Note)?.active, lang.markup,
              r.length == 0, r.location >= 2, r.location <= 131072,
              r.location == backing.length || [10,13].contains(backing.character(at:r.location))
        else { return false }
        let prefix = (backing.substring(to:r.location) + ">") as NSString
        var closing:String?
        Markup.scan(prefix) { tag in
            guard NSMaxRange(tag.range) == prefix.length, !tag.closing, !tag.single,
                  tag.name.length <= 256 else { return true }
            let name = prefix.substring(with:tag.name)
            guard name.range(of:"^[a-zA-Z_:][a-zA-Z0-9_:.-]*$",options:.regularExpression) != nil,
                  !(lang == .html && Markup.void.contains(name.lowercased())) else { return false }
            closing = "</" + name + ">"
            return false
        }
        guard let closing else { return false }
        if r.location < backing.length {
            let rest = backing.substring(with:NSRange(location:r.location,length:min(1024,backing.length-r.location)))
                .trimmingCharacters(in:.whitespacesAndNewlines)
            if lang == .html ? rest.lowercased().hasPrefix(closing.lowercased()) : rest.hasPrefix(closing) { return false }
        }
        clearSuggestions()
        replace(r,with:">"+closing,caret:r.location+1)
        return true
    }
}
