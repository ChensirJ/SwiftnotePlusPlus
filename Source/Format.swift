import Cocoa

// Explicit endianness is shared by continuous and paged documents.
enum Encoding: String, CaseIterable {
    case utf8 = "UTF-8", bom = "UTF-8 BOM", le = "UTF-16 LE", be = "UTF-16 BE"
    var prefix: [UInt8] {
        switch self {
        case .utf8: return []
        case .bom: return [239,187,191]
        case .le: return [255,254]
        case .be: return [254,255]
        }
    }
    var codec: String.Encoding {
        switch self {
        case .le: return .utf16LittleEndian
        case .be: return .utf16BigEndian
        default: return .utf8
        }
    }
    static func decode(_ data:Data) throws -> (Encoding,String) {
        let format = allCases.dropFirst().first { data.starts(with:$0.prefix) } ?? .utf8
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
        guard data.count % 2 == 0 else { throw error }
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
        let units = value.utf16.map { self == .le ? $0.littleEndian : $0.bigEndian }
        return units.withUnsafeBytes { Data($0) }
    }

    func encode(_ value:String) throws -> Data {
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
