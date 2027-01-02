import Cocoa

enum SelectionCodec:Int, CaseIterable {
    case base64, fromBase64, percent, fromPercent, hex, fromHex, json, fromJSON
    var label:String {
        switch self {
        case .hex: return ui("选区转 UTF-8 十六进制","UTF-8 Hex Encode Selection")
        case .fromHex: return ui("十六进制解码为 UTF-8","UTF-8 Hex Decode Selection")
        case .json: return ui("选区转 JSON 字符串","Quote Selection as JSON String")
        case .fromJSON: return ui("解码 JSON 字符串","Decode JSON String")
        case .base64: return ui("Base64 编码选区","Base64 Encode Selection")
        case .fromBase64: return ui("Base64 解码选区","Base64 Decode Selection")
        case .percent: return ui("URL 百分号编码选区","URL Percent Encode Selection")
        case .fromPercent: return ui("URL 百分号解码选区","URL Percent Decode Selection")
        }
    }
    private static let unreserved = CharacterSet(charactersIn:"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
    func convert(_ source:String) -> String? {
        guard let result = transform(source), !result.utf8.contains(0) else { return nil }
        return result
    }

    private func transform(_ source:String) -> String? {
        switch self {
        case .json:
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.withoutEscapingSlashes]
            guard let data = try? encoder.encode(source) else { return nil }
            return String(decoding:data,as:UTF8.self)
        case .fromJSON:
            return try? JSONDecoder().decode(String.self,from:Data(source.utf8))
        case .hex:
            let digits = Array("0123456789ABCDEF".utf8)
            var bytes = [UInt8]()
            bytes.reserveCapacity(source.utf8.count*2)
            for b in source.utf8 {
                bytes.append(digits[Int(b >> 4)])
                bytes.append(digits[Int(b & 15)])
            }
            return String(decoding:bytes,as:UTF8.self)
        case .fromHex:
            var bytes = [UInt8]()
            bytes.reserveCapacity(source.utf8.count/2)
            var high:UInt8?
            for b in source.utf8 {
                let digit:UInt8
                switch b {
                case 9,10,13,32: continue
                case 48...57: digit = b-48
                case 65...70: digit = b-55
                case 97...102: digit = b-87
                default: return nil
                }
                if let first = high {
                    bytes.append(first << 4 | digit)
                    high = nil
                } else { high = digit }
            }
            guard high == nil, !bytes.isEmpty else { return nil }
            return String(bytes:bytes,encoding:.utf8)
        case .base64: return Data(source.utf8).base64EncodedString()
        case .fromBase64:
            let bytes = source.utf8.filter { $0 != 32 && $0 != 9 && $0 != 10 && $0 != 13 }
            guard !bytes.isEmpty, bytes.count % 4 == 0,
                  let data = Data(base64Encoded:Data(bytes)),
                  data.base64EncodedString().utf8.elementsEqual(bytes) else { return nil }
            return String(data:data,encoding:.utf8)
        case .percent: return source.addingPercentEncoding(withAllowedCharacters:Self.unreserved)
        case .fromPercent: return source.removingPercentEncoding
        }
    }
}

extension Note {
    var canConvertSelection:Bool {
        guard let t = editor, pages == nil, t.isEditable, !t.hasMarkedText(),
              t.multi.isEmpty, !t.transforming, t.selectedRanges.count == 1 else { return false }
        return (1...1048576).contains(t.selectedRange().length)
    }
    @objc func convertSelection(_ item:NSMenuItem) {
        guard canConvertSelection, let action = SelectionCodec(rawValue:item.tag), let t = editor else { return }
        let area = t.selectedRange()
        let input = t.backing.substring(with:area)
        guard let output = action.convert(input) else {
            statusMessage(ui("格式无效、非 UTF-8 或含空字节，原文未更改","Invalid format, UTF-8 or NUL byte. Text unchanged."))
            return
        }
        guard output.utf16.count <= 1048576 else {
            statusMessage(ui("转换结果超过选区限制，原文未更改","Result exceeds selection limit. Text unchanged."))
            return
        }
        guard !output.utf8.elementsEqual(input.utf8) else { return }
        t.clearSuggestions()
        t.vim.reset()
        t.emacs.cancel()
        t.replace(area,with:output,caret:area.location)
        t.setSelectedRange(NSRange(location:area.location,length:output.utf16.count))
        t.undoManager?.setActionName(action.label)
    }
}
