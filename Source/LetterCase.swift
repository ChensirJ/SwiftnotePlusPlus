import Cocoa

enum LetterCase:Int, CaseIterable {
    case upper, lower, title, swap
    var label:String {
        switch self {
        case .upper: return ui("转为大写","Uppercase")
        case .lower: return ui("转为小写","Lowercase")
        case .title: return ui("单词首字母大写","Capitalize Words")
        case .swap: return ui("反转大小写","Invert Case")
        }
    }
    func convert(_ source:String) -> String {
        switch self {
        case .upper: return source.uppercased()
        case .lower: return source.lowercased()
        case .title: return source.capitalized
        case .swap:
            var result = ""
            result.reserveCapacity(source.utf8.count)
            for character in source {
                if character.isUppercase { result += character.lowercased() }
                else if character.isLowercase { result += character.uppercased() }
                else { result.append(character) }
            }
            return result
        }
    }
}

extension Editor {
    enum CaseLanding { case start, end, select, normal }
    @objc func changeLetterCase(_ item:NSMenuItem) {
        guard let action = LetterCase(rawValue:item.tag), selectedRange().length > 0 else { NSSound.beep(); return }
        convertCase(action,selectedRange(),landing:.select)
    }
    func convertCase(_ action:LetterCase,_ area:NSRange,landing:CaseLanding) {
        guard isEditable, !hasMarkedText(), multi.isEmpty, !transforming,
              area.length > 0, NSMaxRange(area) <= backing.length else { return }
        let source = backing.substring(with:area)
        let output = action.convert(source)
        let end = area.location + output.utf16.count
        vim.reset()
        emacs.cancel()
        if !source.utf8.elementsEqual(output.utf8) {
            replace(area,with:output,caret:area.location)
            undoManager?.setActionName(action.label)
        }
        switch landing {
        case .start: cursor(area.location)
        case .end: cursor(end)
        case .normal: cursor(end == row(at:end).content ? previous(end) : end)
        case .select: setSelectedRange(span(area.location,end))
        }
    }
}
