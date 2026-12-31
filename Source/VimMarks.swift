import Cocoa

extension VimState {
    static func localMark(_ key:String) -> Bool {
        key.utf8.count == 1 && (97...122).contains(key.utf8.first ?? 0)
    }

    // Right affinity: a prefix insertion moves the mark with the original text.
    // Never leave a position inside a composed character or a CRLF.
    func moveMarks(_ text:NSString, edited:NSRange, delta:Int) {
        guard !marks.isEmpty else { return }
        let oldEnd = NSMaxRange(edited)-delta
        for (key,p) in marks {
            if p < edited.location && p+1 < edited.location { continue }
            if p >= edited.location && p < oldEnd {
                marks.removeValue(forKey:key)
                continue
            }
            var q = min(text.length,max(0,p >= oldEnd ? p+delta : p))
            if q < text.length {
                if q > 0 && text.character(at:q) == 10 && text.character(at:q-1) == 13 { q -= 1 }
                else { q = text.rangeOfComposedCharacterSequence(at:q).location }
            }
            marks[key] = q
        }
    }

    func deleteMarks(_ value:String) -> Bool {
        if value == "delmarks!" { marks.removeAll(); return true }
        let keys = value.dropFirst(8).filter { !$0.isWhitespace }.map(String.init)
        guard !keys.isEmpty, keys.allSatisfy(Self.localMark) else { return false }
        for name in keys { marks.removeValue(forKey:name) }
        return true
    }
}
