import Cocoa

struct MarkdownList {
    static let marker = try! NSRegularExpression(pattern:#"^([ \t]{0,32})([-+*]|([0-9]{1,9})[.)])([ \t]{1,16})(?:\[([ xX])\]([ \t]{1,16}))?"#)
    let indent:String, bullet:String, gap:String, taskGap:String
    let number:String?
    let mark:Int?
    let checked:Bool
    let length:Int
    init?(_ line:NSString) {
        let sample = line.substring(with:NSRange(location:0,length:min(96,line.length)))
        let s = sample as NSString
        guard let m = Self.marker.firstMatch(in:sample,range:NSRange(location:0,length:s.length)) else { return nil }
        func field(_ n:Int) -> String { s.substring(with:m.range(at:n)) }
        indent = field(1); bullet = field(2); gap = field(4)
        number = m.range(at:3).location == NSNotFound ? nil : field(3)
        mark = m.range(at:5).location == NSNotFound ? nil : m.range(at:5).location
        checked = mark != nil && field(5) != " "
        taskGap = mark == nil ? "" : field(6)
        length = m.range.length
    }
    var continuation:String? {
        var next = bullet
        if let number, let n = Int(number) {
            guard n < 999999999 else { return nil }
            let digits = String(n+1)
            let zeros = number.hasPrefix("0") ? max(0,number.count-digits.count) : 0
            next = String(repeating:"0",count:zeros)+digits+bullet.suffix(1)
        }
        return indent+next+gap+(mark == nil ? "" : "[ ]"+taskGap)
    }
}

extension Editor {
    func continueList(_ line:Row,exitEmpty:Bool) -> Bool {
        guard indentation.enabled, isEditable, !hasMarkedText(), multi.isEmpty,
              let note = delegate as? Note, note.active == .markdown, note.pages == nil,
              line.content <= 262144, line.content-line.start <= 16384 else { return false }
        let value = backing.substring(with:line.body) as NSString
        guard let item = MarkdownList(value), let prefix = item.continuation else { return false }
        var body = false
        MarkdownIndex.scan(backing) { _,r,kind in
            if r.location < line.start { return true }
            if r.location == line.start, case .body = kind { body = true }
            return false
        }
        guard body else { return false }
        if exitEmpty && value.substring(from:item.length).trimmingCharacters(in:.whitespaces).isEmpty {
            replace(line.body,with:"")
        } else {
            replace(span(line.content,line.content),with:ending.text+prefix)
        }
        return true
    }
}
