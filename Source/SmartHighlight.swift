import Cocoa

enum SmartHighlight {
    // Bounded scan. Padding keeps the two token boundaries visible even
    // when the viewport starts in the middle of an identifier.
    static func occurrences(in text:NSString,selection:NSRange,visible:NSRange,language:Language) -> [NSRange] {
        guard (1...256).contains(selection.length), selection.location <= text.length-selection.length,
              visible.length > 0, visible.location < text.length else { return [] }
        let token = text.substring(with:selection)
        var word = CharacterSet.alphanumerics.union(.nonBaseCharacters)
        word.insert(charactersIn:"_")
        switch language {
        case .vim: word.insert(charactersIn:":#")
        case .lisp: word.insert(charactersIn:"-*/?!+:")
        case .js,.java: word.insert(charactersIn:"$")
        default: break
        }
        guard token.unicodeScalars.allSatisfy({ word.contains($0) }),
              token.unicodeScalars.contains(where:{ CharacterSet.alphanumerics.contains($0) || $0 == "_" })
        else { return [] }
        func isWord(at i:Int) -> Bool {
            let unit = text.character(at:i)
            if let scalar = Unicode.Scalar(unit) { return word.contains(scalar) }
            let start = (0xdc00...0xdfff).contains(unit) ? i-1 : i
            guard start >= 0, start+1 < text.length else { return false }
            let high = text.character(at:start), low = text.character(at:start+1)
            guard (0xd800...0xdbff).contains(high), (0xdc00...0xdfff).contains(low) else { return false }
            let code = 0x10000 + (Int(high)-0xd800)*1024 + Int(low)-0xdc00
            return Unicode.Scalar(code).map { word.contains($0) } ?? false
        }
        func whole(_ range:NSRange) -> Bool {
            let i = range.location, end = NSMaxRange(range)
            return (i == 0 || !isWord(at:i-1)) && (end == text.length || !isWord(at:end))
        }
        guard whole(selection) else { return [] }
        let limit = min(text.length,visible.location + min(visible.length,65536) + selection.length)
        var start = max(0,visible.location-selection.length)
        var result:[NSRange] = []
        while start < limit && result.count < 2048 {
            let r = text.range(of:token,options:.literal,range:NSRange(location:start,length:limit-start))
            if r.location == NSNotFound || r.length == 0 { break }
            if r != selection && NSIntersectionRange(r,visible).length > 0 && whole(r) { result.append(r) }
            start = NSMaxRange(r)
        }
        return result
    }
}

extension Note {
    @objc func toggleSmartHighlight(_ sender:Any?) {
        editor.smartHighlight.toggle()
        refreshOccurrences()
    }
    func refreshOccurrences() {
        guard editor.smartHighlight, !editor.hasMarkedText(), editor.multi.isEmpty,
              (1...256).contains(editor.selectedRange().length),
              let lm = editor.layoutManager, let tc = editor.textContainer else {
            if !editor.occurrences.isEmpty { editor.occurrences = [] }
            return
        }
        let origin = editor.textContainerOrigin
        let rect = editor.visibleRect.offsetBy(dx:-origin.x,dy:-origin.y)
        let glyphs = lm.glyphRange(forBoundingRect:rect,in:tc)
        let visible = lm.characterRange(forGlyphRange:glyphs,actualGlyphRange:nil)
        let result = SmartHighlight.occurrences(in:editor.backing,selection:editor.selectedRange(),visible:visible,language:active)
        if editor.occurrences != result { editor.occurrences = result }
    }
}
