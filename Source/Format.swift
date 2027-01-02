import Cocoa

// Explicit endianness is shared by continuous and paged documents.
enum Encoding: String, CaseIterable {
    case utf8 = "UTF-8", bom = "UTF-8 BOM", le = "UTF-16 LE", be = "UTF-16 BE"
    case le32 = "UTF-32 LE", be32 = "UTF-32 BE"
    var width:Int {
        switch self {
        case .utf8,.bom: return 1
        case .le,.be: return 2
        case .le32,.be32: return 4
        }
    }
    static func detect(_ data:Data) -> Encoding {
        // FF FE is also the first half of the UTF-32LE signature.
        for format in [Encoding.le32,.be32,.bom,.le,.be] where data.starts(with:format.prefix) {
            return format
        }
        return .utf8
    }
    var prefix: [UInt8] {
        switch self {
        case .utf8: return []
        case .bom: return [239,187,191]
        case .le: return [255,254]
        case .be: return [254,255]
        case .le32: return [255,254,0,0]
        case .be32: return [0,0,254,255]
        }
    }
    var codec: String.Encoding {
        switch self {
        case .le: return .utf16LittleEndian
        case .be: return .utf16BigEndian
        case .le32: return .utf32LittleEndian
        case .be32: return .utf32BigEndian
        default: return .utf8
        }
    }
    static func decode(_ data:Data) throws -> (Encoding,String) {
        let format = detect(data)
        return (format, try format.decodeBody(data.dropFirst(format.prefix.count)))
    }

    func decodeBody(_ data:Data) throws -> String {
        let error = CocoaError(.fileReadInapplicableStringEncoding)
        if codec == .utf8 {
            let nul = data.withUnsafeBytes { bytes -> Bool in
                guard let ptr = bytes.baseAddress else { return false }
                return memchr(ptr,0,bytes.count) != nil
            }
            guard !nul, let text = Encoding.utf8Text(data) else { throw error }
            return text
        }
        guard data.count % width == 0 else { throw error }
        if width == 4 {
            return try data.withUnsafeBytes { bytes -> String in
                var result = String()
                result.reserveCapacity(data.count / 4)
                for i in stride(from:0,to:data.count,by:4) {
                    let unit = bytes.loadUnaligned(fromByteOffset:i,as:UInt32.self)
                    let value = self == .le32 ? UInt32(littleEndian:unit) : UInt32(bigEndian:unit)
                    guard value != 0, let scalar = Unicode.Scalar(value) else { throw error }
                    result.unicodeScalars.append(scalar)
                }
                return result
            }
        }
        // Work with explicit code units. Leading U+FEFF in a page is text,
        // not a second byte order mark. Reject unpaired surrogates losslessly.
        let units = data.withUnsafeBytes { bytes -> [UInt16] in
            var result = [UInt16]()
            result.reserveCapacity(data.count/2)
            for i in stride(from:0,to:data.count,by:2) {
                let unit = bytes.loadUnaligned(fromByteOffset:i,as:UInt16.self)
                result.append(self == .le ? UInt16(littleEndian:unit) : UInt16(bigEndian:unit))
            }
            return result
        }
        guard !units.contains(0) else { throw error }
        let text = String(decoding:units,as:UTF16.self)
        guard text.utf16.elementsEqual(units) else { throw error }
        return text
    }

    func body(_ value:String) -> Data {
        if codec == .utf8 { return Data(value.utf8) }
        if width == 4 {
            var data = Data(count:value.unicodeScalars.count * 4)
            data.withUnsafeMutableBytes { (buffer:UnsafeMutableRawBufferPointer) in
                for (i,scalar) in value.unicodeScalars.enumerated() {
                    let word = self == .le32 ? scalar.value.littleEndian : scalar.value.bigEndian
                    buffer.storeBytes(of:word,toByteOffset:4*i,as:UInt32.self)
                }
            }
            return data
        }
        let units = value.utf16.map { self == .le ? $0.littleEndian : $0.bigEndian }
        return units.withUnsafeBytes { Data($0) }
    }

    // Reject only the Unicode scalar U+0000, not zero bytes in UTF-16/32.
    // Locate the character only on failure; valid files need no line index.
    static func validateForWrite(_ value:String,page:Int? = nil) throws {
        let nul = value.utf8.withContiguousStorageIfAvailable { bytes -> Bool in
            guard let base = bytes.baseAddress else { return false }
            return memchr(base,0,bytes.count) != nil
        } ?? value.utf8.contains(0)
        guard nul else { return }
        let text = value as NSString
        let offset = text.range(of:"\u{0}",options:.literal).location
        let (line,column) = LineMap().position(text,at:offset)
        throw NullTextError(page:page,line:line,column:column)
    }

    func encode(_ value:String) throws -> Data {
        try Self.validateForWrite(value)
        if self == .utf8 { return body(value) }
        return Data(prefix) + body(value)
    }
}

enum Ending: String, CaseIterable {
    case lf = "LF", crlf = "CRLF", cr = "CR"
    var text:String {
        switch self {
        case .lf: return "\n"
        case .crlf: return "\r\n"
        case .cr: return "\r"
        }
    }
    static func detect(_ text:String) -> Ending {
        let bytes = text.utf8
        guard let i = bytes.firstIndex(where:{$0 == 10 || $0 == 13}), bytes[i] == 13 else { return .lf }
        let next = bytes.index(after:i)
        return next != bytes.endIndex && bytes[next] == 10 ? .crlf : .cr
    }
    func convert(_ value:String) -> String {
        let pattern = try! NSRegularExpression(pattern:#"\r\n|\r|\n"#)
        return pattern.stringByReplacingMatches(in:value,range:NSRange(location:0,length:value.utf16.count),withTemplate:text)
    }
}

extension Encoding {
    /// Only the *file* prefix is a BOM. Foundation's UTF-8 bridge also
    /// strips U+FEFF at the start of a substring, corrupting page joins.
    static func utf8Text(_ data:Data) -> String? {
        if !data.starts(with:[239,187,191]) { return String(data:data,encoding:.utf8) }
        let text = String(decoding:data,as:UTF8.self)
        return text.utf8.elementsEqual(data) ? text : nil
    }
}

struct NullTextError:LocalizedError {
    let page:Int?
    let line:Int
    let column:Int
    var errorDescription:String? {
        let scope = page.map { ui("第 \($0) 区块，","Page \($0), ") } ?? ""
        return scope + ui("第 \(line) 行、第 \(column) 列含空字符（U+0000）。",
                          "Line \(line), column \(column) contains a null character (U+0000).")
    }
    var recoverySuggestion:String? {
        ui("内容未写入。请使用 ⌘L 跳转到 \(line):\(column)，移除或替换空字符后重试。",
           "Nothing was written. Use ⌘L to go to \(line):\(column), remove or replace the null character, then try again.")
    }
}
