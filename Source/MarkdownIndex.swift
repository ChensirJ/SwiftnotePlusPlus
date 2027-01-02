import Cocoa

enum MarkdownIndex {
    enum Kind { case fence, code, underline, heading(Int,NSRange), body }
    static func scan(_ s:NSString,_ visit:(Int,NSRange,Kind)->Bool) {
        var i = 0, number = 0, fence:UInt16 = 0, width = 0
        func space(_ k:Int) -> Bool { let c = s.character(at:k); return c == 32 || c == 9 }
        // One-line Setext headings. Peek only when the next line starts
        // with an underline marker; keep source line numbers for navigation.
        func underline(at start:Int) -> (Int,NSRange,Int)? {
            var p = start
            while p < s.length && p-start < 3 && s.character(at:p) == 32 { p += 1 }
            guard p < s.length else { return nil }
            let marker = s.character(at:p)
            guard marker == 61 || marker == 45 else { return nil }
            repeat { p += 1 } while p < s.length && s.character(at:p) == marker
            while p < s.length && space(p) { p += 1 }
            let body = p
            if p < s.length {
                let c = s.character(at:p)
                guard c == 10 || c == 13 || c == 133 || c == 8232 || c == 8233 else { return nil }
                p += 1
                if c == 13 && p < s.length && s.character(at:p) == 10 { p += 1 }
            }
            return (marker == 61 ? 1 : 2,NSRange(location:start,length:body-start),p)
        }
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
            } else if p < body, !space(p), c != 62, let (level,marker,next) = underline(at:end) {
                var last = body
                while last > p && space(last-1) { last -= 1 }
                let name = NSRange(location:p,length:last-p)
                let title = s.substring(with:name)
                let rule = [45,42,95].contains(c) && title.utf16.allSatisfy { $0 == c || $0 == 32 || $0 == 9 }
                if !rule && MarkdownList(title as NSString) == nil {
                    guard visit(number,line,.heading(level,name)) else { return }
                    number += 1
                    guard visit(number,marker,.underline) else { return }
                    i = next
                } else if !visit(number,line,.body) { return }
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
            case .fence,.underline: apply(r,.secondaryLabelColor)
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
