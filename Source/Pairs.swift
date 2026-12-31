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
        let cStyle = [Language.swift,.c,.js,.common].contains(language)
        let hash = language == .python || language == .shell
        var stack:[(UInt16,Int)] = []
        var i = 0
        while i < data.count {
            let u = data[i], v = i+1 < data.count ? data[i+1] : 0
            if (cStyle && u == 47 && v == 47) || (hash && u == 35) ||
                (language == .lisp && u == 59) || (language == .sql && u == 45 && v == 45) {
                while i < data.count && data[i] != 10 && data[i] != 13 { i += 1 }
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
                while i < data.count && data[i] != 10 && data[i] != 13 {
                    if data[i] == u {
                        ranges.append(NSRange(location:base+start,length:i-start+1))
                        i += 1
                        break
                    }
                    i += data[i] == 92 ? 2 : 1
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
