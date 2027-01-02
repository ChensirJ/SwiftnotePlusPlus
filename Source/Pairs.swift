import Cocoa

// Scan only on demand, never on every keystroke. Offsets are absolute UTF-16.
struct PairMap {
    var ranges:[NSRange] = []
    let base:Int
    let units:[UInt16]
    init(_ s:NSString, at point:Int, language:Language) {
        base = max(0,point-262144)
        let limit = min(s.length,point+262144)
        var data = [UInt16](repeating:0,count:limit-base)
        if !data.isEmpty { s.getCharacters(&data,range:NSRange(location:base,length:data.count)) }
        units = data
        let cStyle = [Language.swift,.c,.js,.common,.java,.kotlin,.go,.rust].contains(language)
        let hash = language == .python || language == .shell || language == .ruby
        let vim = language == .vim
        let vim9 = vim && s.hasPrefix("vim9script")
        let dash = language == .sql || language == .lua
        @inline(__always) func newline(_ u:UInt16) -> Bool {
            u == 10 || u == 13 || u == 133 || u == 8232 || u == 8233
        }
        var onlyIndent = base == 0 || newline(s.character(at:base-1))
        var stack:[(UInt16,Int)] = []
        var i = 0
        while i < data.count {
            let u = data[i], v = i+1 < data.count ? data[i+1] : 0
            if newline(u) { onlyIndent = true; i += 1; continue }
            if u == 32 || u == 9 { i += 1; continue }
            let vimComment = vim && ((u == 35 && (onlyIndent || (i > 0 && (data[i-1] == 32 || data[i-1] == 9)))) ||
                                    (!vim9 && u == 34 && onlyIndent))
            onlyIndent = false
            // In Lisp, ?\\; and ?\\) are character data, not syntax. Do not
            // swallow the delimiter after a predicate name ending in '?'.
            if language == .lisp && u == 63 && i+1 < data.count &&
                (i == 0 || newline(data[i-1]) || [9,32,40,91,39,96,44].contains(data[i-1])) {
                var j = i+1
                while j+2 < data.count && data[j] == 92 && data[j+2] == 45 &&
                    [67,77,83,65,72,115].contains(data[j+1]) { j += 3 }
                if j < data.count && data[j] == 92 { j += 1 }
                if j < data.count && !newline(data[j]) && data[j] != 32 && data[j] != 9 {
                    i = j+1
                    continue
                }
            }
            if language == .lisp && u == 92 && i+1 < data.count && !newline(v) {
                i += 2; continue
            }
            if language == .lua && u == 45 && v == 45 && i+3 < data.count &&
                data[i+2] == 91 && data[i+3] == 91 {
                i += 4
                while i+1 < data.count && !(data[i] == 93 && data[i+1] == 93) { i += 1 }
                i += 2
                continue
            }
            if vimComment || (cStyle && u == 47 && v == 47) || (hash && u == 35) ||
                (language == .lisp && u == 59) || (dash && u == 45 && v == 45) {
                while i < data.count && !newline(data[i]) { i += 1 }
                continue
            }
            if (cStyle || language == .sql) && u == 47 && v == 42 {
                i += 2
                while i+1 < data.count && !(data[i] == 42 && data[i+1] == 47) { i += 1 }
                i += 2
                continue
            }
            if u == 34 || (language != .lisp && (u == 39 || u == 96)) {
                let start = i
                i += 1
                while i < data.count && !newline(data[i]) {
                    if data[i] == u {
                        if vim && u == 39 && i+1 < data.count && data[i+1] == u { i += 2; continue }
                        ranges.append(NSRange(location:base+start,length:i-start+1))
                        i += 1
                        break
                    }
                    i += data[i] == 92 && !(vim && u == 39) ? 2 : 1
                }
                continue
            }
            switch u {
            case 40,91,123: stack.append((u,i))
            case 41,93,125:
                if let (open,start) = stack.last, open == (u == 41 ? 40 : u-2) {
                    ranges.append(NSRange(location:base+start,length:i-start+1))
                    stack.removeLast()
                } else { stack.removeAll() }
            default: break
            }
            i += 1
        }
    }
    func enclosing(_ p:Int, opening:UInt16? = nil, depth:Int = 1) -> NSRange? {
        var n = depth
        for r in ranges where NSLocationInRange(p,r) {
            let u = units[r.location-base]
            if let opening { if u != opening { continue } }
            else if u != 40 && u != 91 && u != 123 { continue }
            n -= 1
            if n == 0 { return r }
        }
        return nil
    }
}
extension Editor {
    func pairs(at p:Int) -> PairMap {
        PairMap(backing,at:p,language:(delegate as? Note)?.active ?? .common)
    }
    func matching(_ p:Int,scanLine:Bool) -> Int? {
        let map = pairs(at:p)
        var first = Int.max, match:Int?
        let end = scanLine ? row(at:p).content : p+1
        for r in map.ranges {
            let u = map.units[r.location-map.base]
            if u != 40 && u != 91 && u != 123 { continue }
            let a = r.location,b = NSMaxRange(r)-1
            if a >= p && a < end && a < first { first = a; match = b }
            if b >= p && b < end && b < first { first = b; match = a }
        }
        return match
    }
    @objc func matchPair(_ sender:Any?) {
        let p = selectedRange().location
        guard let q = markupPair(p)?.target ?? matching(p,scanLine:false) ?? (p > 0 ? matching(previous(p),scanLine:false) : nil) else { NSSound.beep(); return }
        endMulti(); vim.reset(); emacs.cancel(); cursor(q); refresh()
    }
    @objc func selectPair(_ sender:Any?) {
        let p = selectedRange().location
        if let range = markupPair(p)?.area {
            endMulti(); vim.reset(); emacs.cancel()
            setSelectedRange(range); scrollRangeToVisible(range); refresh()
            return
        }
        let map = pairs(at:p)
        guard let r = map.enclosing(p) ?? (p > 0 ? map.enclosing(previous(p)) : nil) else { NSSound.beep(); return }
        endMulti(); vim.reset(); emacs.cancel()
        setSelectedRange(r); scrollRangeToVisible(r); refresh()
    }
    func expressionEnd(_ point:Int,backward:Bool) -> Int? {
        var p = point
        while backward ? p > 0 : p < backing.length {
            let i = backward ? previous(p) : p
            let c = backing.character(at:i)
            if [9,10,13,32].contains(c) { p = backward ? i : next(p); continue }
            if [40,41,91,93,123,125,34,39,96].contains(c) {
                let map = pairs(at:i)
                guard let r = map.ranges.first(where:{ backward ? NSMaxRange($0) == p : $0.location == p }) else { return nil }
                return backward ? r.location : NSMaxRange(r)
            }
            while backward ? p > 0 : p < backing.length {
                let idx = backward ? previous(p) : p
                if [9,10,13,32,40,41,91,93,123,125,34,39,96].contains(backing.character(at:idx)) { break }
                p = backward ? idx : next(p)
            }
            return p
        }
        return nil
    }
}

extension Note {
    @objc func toggleBrackets(_ sender:Any?) {
        editor.autoBrackets.toggle()
        editor.typedPairs.removeAll()
        update()
    }
}

extension Editor {
    // Track only pairs created by typing. Never consume an existing closer.
    func adjustTypedPairs(_ range:NSRange,delta:Int) {
        guard !typedPairs.isEmpty else { return }
        let oldEnd = NSMaxRange(range)-delta
        typedPairs = typedPairs.compactMap { pair in
            if oldEnd <= pair.open { return (pair.open+delta,pair.close+delta) }
            if range.location > pair.close { return pair }
            if range.location > pair.open && oldEnd <= pair.close { return (pair.open,pair.close+delta) }
            return nil
        }
    }

    func typeBracket(_ event:NSEvent) -> Bool {
        guard isEditable, !hasMarkedText(), multi.isEmpty, !transforming,
              tape.recording == nil, !tape.playing,
              event.modifierFlags.intersection([.command,.control,.option]).isEmpty,
              let key = event.characters, let doc = delegate as? Note else { return false }
        let r = selectedRange(), p = r.location
        if r.length == 0, let i = typedPairs.lastIndex(where:{ $0.close == p }),
           p < backing.length {
            if event.keyCode == 51 && typedPairs[i].open == p-1 {
                replace(span(p-1,p+1),with:"")
                return true
            }
            if [")","]","}"].contains(key), backing.character(at:p) == key.utf16.first {
                typedPairs.remove(at:i)
                cursor(p+1)
                return true
            }
        }
        let end:String
        switch key {
        case "(": end = ")"
        case "[": end = "]"
        case "{": end = "}"
        default: return false
        }
        let rev = doc.revision
        replace(r,with:key + backing.substring(with:r) + end,caret:p+1)
        guard doc.revision != rev, p+r.length+1 < backing.length else { return true }
        if typedPairs.count >= 128 { typedPairs.removeFirst() }
        typedPairs.append((p,p+r.length+1))
        if r.length > 0 { setSelectedRange(NSRange(location:p+1,length:r.length)) }
        return true
    }
}
