import Cocoa

struct EmacsArgument {
    private var factor = 1
    private var digits:Int?
    private var negative = false
    var active:Bool { factor != 1 || digits != nil || negative }
    var value:Int { (negative ? -1 : 1) * (digits ?? (negative ? 1 : factor)) }
    mutating func consume(_ key:String,ctrl:Bool,meta:Bool) -> Bool {
        if ctrl && !meta && key == "u" {
            factor = min(9999,factor*4)
            return true
        }
        guard !ctrl && (active || meta) else { return false }
        if key == "-" && digits == nil { negative.toggle(); factor = 1; return true }
        guard key.utf8.count == 1,let digit = Int(key) else { return false }
        digits = min(9999,(digits ?? 0)*10+digit)
        return true
    }
}

extension Editor {
    func emacsStep(_ p:Int,count:Int,byWord:Bool = false) -> Int {
        var q = p
        let reverse = count < 0
        for _ in 0..<abs(count) {
            if reverse ? q == 0 : q == backing.length { break }
            if byWord {
                var inWord = false
                while reverse ? q > 0 : q < backing.length {
                    let dest = reverse ? previous(q) : next(q)
                    let isWord = backing.rangeOfCharacter(from:.alphanumerics,options:[],range:span(q,dest)).location != NSNotFound
                    if !isWord && inWord { break }
                    inWord = isWord
                    q = dest
                }
            } else { q = reverse ? previous(q) : next(q) }
        }
        return q
    }
}
