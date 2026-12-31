import Cocoa

enum SelectionCodec:Int, CaseIterable {
    case base64, fromBase64, percent, fromPercent
    var label:String {
        switch self {
        case .base64: return ui("Base64 编码选区","Base64 Encode Selection")
        case .fromBase64: return ui("Base64 解码选区","Base64 Decode Selection")
        case .percent: return ui("URL 百分号编码选区","URL Percent Encode Selection")
        case .fromPercent: return ui("URL 百分号解码选区","URL Percent Decode Selection")
        }
    }
    private static let unreserved = CharacterSet(charactersIn:"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
    func convert(_ source:String) -> String? {
        switch self {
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
            statusMessage(ui("无法解码为 UTF-8，选区未更改","Invalid encoding or UTF-8. Selection unchanged."))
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
