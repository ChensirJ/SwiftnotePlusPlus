import Cocoa

extension Editor {
    private static let sortSyntax = try! NSRegularExpression(pattern:#"^(%|'<,'>|(?:[0-9]+|[.$])(?:,(?:[0-9]+|[.$]))?)?\s*sort(!)?(?:\s+([nifu\t ]+))?$"#)

    func vimSort(_ value:String,doc:Note) {
        let raw = value as NSString
        func invalid() { doc.statusMessage(ui("排序范围或选项无效","Invalid sort range or flags.")) }
        guard raw.length <= 512, let m = Self.sortSyntax.firstMatch(in:value,range:NSRange(location:0,length:raw.length)) else { return invalid() }
        func field(_ n:Int) -> String {
            m.range(at:n).location == NSNotFound ? "" : raw.substring(with:m.range(at:n))
        }
        let flags = Set(field(3).filter { !$0.isWhitespace })
        let descending = field(2) == "!"
        let action:RowAction
        switch flags.subtracting(["u"]) {
        case []: action = descending ? .desc : .asc
        case ["i"]: action = descending ? .foldedDesc : .folded
        case ["n"]: action = descending ? .integerDesc : .integer
        case ["f"]: action = descending ? .decimalDesc : .decimal
        default: return invalid()
        }
        let selection = selectedRange()
        let area:NSRange?
        let address = field(1)
        if !address.isEmpty && (doc.pages != nil || !multi.isEmpty) { return invalid() }
        if flags.contains("u") && !multi.isEmpty { return invalid() }
        switch address {
        case "": area = nil
        case "%": area = span(0,backing.length)
        case "'<,'>":
            guard selection.length > 0 else { return invalid() }
            area = selectedRows(selection)
        default:
            func position(_ token:Substring) -> Int? {
                if token == "." { return row(at:selection.location).start }
                if token == "$" { return row(at:backing.length).start }
                guard let n = Int(token), n > 0 else { return nil }
                return doc.offset(line:n)
            }
            let parts = address.split(separator:",")
            guard let first = position(parts[0]), let last = position(parts[parts.count-1]), first <= last else { return invalid() }
            area = span(first,row(at:last).end)
        }
        runRows(action,explicitArea:area,unique:flags.contains("u"))
    }
}
