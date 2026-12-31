import Cocoa

enum MarkdownIndex {
    enum Kind { case fence, code, heading(Int,NSRange), body }
    static func scan(_ s:NSString,_ visit:(Int,NSRange,Kind)->Bool) {
        var i = 0, number = 0, fence:UInt16 = 0, width = 0
        func space(_ k:Int) -> Bool { let c = s.character(at:k); return c == 32 || c == 9 }
        while i < s.length {
            var end = 0, body = 0
            s.getLineStart(nil,end:&end,contentsEnd:&body,for:NSRange(location:i,length:0))
            let line = NSRange(location:i,length:body-i)
            var p = i
            while p < body && p-i < 3 && s.character(at:p) == 32 { p += 1 }
            number += 1
            i = end
            let c:UInt16 = p < body ? s.character(at:p) : 0
            var q = p
            if c == 96 || c == 126 || c == 35 {
                while q < body && s.character(at:q) == c { q += 1 }
            }
            let n = q-p
            if fence != 0 {
                if c == fence && n >= width {
                    while q < body && space(q) { q += 1 }
                    if q == body { fence = 0 }
                }
                if !visit(number,line,fence == 0 ? .fence : .code) { return }
            } else if (c == 96 || c == 126) && n >= 3 {
                fence = c; width = n
                if !visit(number,line,.fence) { return }
            } else if c == 35 && n <= 6 && q < body && space(q) {
                while q < body && space(q) { q += 1 }
                while body > q && space(body-1) { body -= 1 }
                var k = body
                while k > q && s.character(at:k-1) == 35 { k -= 1 }
                if k == q || space(k-1) {
                    body = k
                    while body > q && space(body-1) { body -= 1 }
                }
                if !visit(number,line,.heading(n,NSRange(location:q,length:body-q))) { return }
            } else if !visit(number,line,.body) { return }
        }
    }

    static func symbols(_ text:NSString,query:String,start:Int,limit:Int) -> [CodeSymbol] {
        guard limit > 0 else { return [] }
        var result:[CodeSymbol] = []
        scan(text) { number,line,kind in
            guard number >= start, case let .heading(level,r) = kind, (1...512).contains(r.length) else { return true }
            let name = text.substring(with:r)
            guard query.isEmpty || name.localizedCaseInsensitiveContains(query) else { return true }
            result.append(CodeSymbol(name:name,kind:"h"+String(level),line:number,column:r.location-line.location+1,offset:r.location,length:r.length))
            return result.count < limit
        }
        return result
    }

    static let inline = try! NSRegularExpression(pattern:#"(^ {0,3}(?:[-*+>]|\d{1,9}[.)])(?=\h))|(\x60[^\x60]+\x60)|(\[[^\[\]]{1,512}\]\([^()\s]{1,2048}\))|(\*\*[^*]+\*\*)"#,options:.anchorsMatchLines)
    static func highlight(_ text:String,_ apply:(NSRange,NSColor)->Void) {
        scan(text as NSString) { _,r,kind in
            guard r.length > 0 else { return true }
            switch kind {
            case .heading: apply(r,ReaderInk.title)
            case .code: apply(r,ReaderInk.teal)
            case .fence: apply(r,.secondaryLabelColor)
            case .body:
                for m in inline.matches(in:text,range:r) {
                    let color:NSColor = m.range(at:1).location != NSNotFound ? ReaderInk.teal :
                        m.range(at:2).location != NSNotFound ? ReaderInk.violet :
                        m.range(at:3).location != NSNotFound ? ReaderInk.title : ReaderInk.violet
                    apply(m.range,color)
                }
            }
            return true
        }
    }
}
