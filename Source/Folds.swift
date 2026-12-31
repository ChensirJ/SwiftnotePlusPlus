import Cocoa

final class Folds:NSObject, NSLayoutManagerDelegate {
    var scan:BlockOperation?
    func cancelScan() { scan?.cancel(); scan = nil }
    var spans:[NSRange] = []
    func contains(_ i:Int) -> Bool {
        var a = 0, b = spans.count
        while a < b {
            let m = (a+b)/2
            if spans[m].location > i { b = m } else if NSMaxRange(spans[m]) <= i { a = m+1 } else { return true }
        }
        return false
    }
    func layoutManager(_ lm:NSLayoutManager, shouldGenerateGlyphs glyphs:UnsafePointer<CGGlyph>,
        properties:UnsafePointer<NSLayoutManager.GlyphProperty>,characterIndexes indexes:UnsafePointer<Int>,
        font:NSFont,forGlyphRange r:NSRange) -> Int {
        guard !spans.isEmpty, r.length > 0 else { return 0 }
        // Preserve paragraph controls: nulling thousands of consecutive newlines can
        // suppress the next visible paragraph in non-contiguous TextKit layout.
        var p = Array(UnsafeBufferPointer(start:properties,count:r.length))
        for i in p.indices where contains(indexes[i]) && !p[i].contains(.controlCharacter) { p[i] = .null }
        lm.setGlyphs(glyphs,properties:p,characterIndexes:indexes,font:font,forGlyphRange:r)
        return r.length
    }
    func layoutManager(_ lm:NSLayoutManager,shouldSetLineFragmentRect rect:UnsafeMutablePointer<NSRect>,lineFragmentUsedRect used:UnsafeMutablePointer<NSRect>,baselineOffset:UnsafeMutablePointer<CGFloat>,in container:NSTextContainer,forGlyphRange range:NSRange) -> Bool {
        guard !spans.isEmpty,range.length > 0 else { return false }
        let start = lm.characterIndexForGlyph(at:range.location)
        guard start > 0, contains(start-1) else { return false }
        rect.pointee.size.height = 0.000001
        used.pointee.size.height = 0.000001
        baselineOffset.pointee = 0
        return true
    }
}
extension Note {
    func displayFolds(_ ranges:[NSRange]) {
        folds.cancelScan()
        let lm = editor.layoutManager!
        let previous = folds.spans
        folds.spans = ranges
        for r in Set(previous).symmetricDifference(Set(ranges)) {
            lm.invalidateGlyphs(forCharacterRange:r,changeInLength:0,actualCharacterRange:nil)
            lm.invalidateLayout(forCharacterRange:r,actualCharacterRange:nil)
        }
        editor.needsDisplay = true
        schedule()
    }
}

extension Note {
    // Only inspect a short leading prefix while painting the margin.
    func indent(_ start:Int) -> Int? {
        let s = editor.backing
        var width = 0
        for i in start..<min(s.length,start+256) {
            switch s.character(at:i) {
            case 32: width += 1
            case 9: width += editor.indentation.width-width%editor.indentation.width
            case 10,13,133,8232,8233: return nil
            default: return width
            }
        }
        return nil
    }
    func foldMarker(_ line:Int) -> Bool? {
        guard let start = offset(line:line), let next = offset(line:line+1) else { return nil }
        if !folds.spans.isEmpty && folds.contains(next-1) { return true }
        guard let base = indent(start), let child = indent(next), child > base else { return nil }
        return false
    }
    @objc func expandFolds(_ sender:Any?) {
        folds.cancelScan()
        if !folds.spans.isEmpty { displayFolds([]) }
    }
    func revealSelection() {
        guard !folds.spans.isEmpty else { return }
        let r = editor.selectedRange()
        let kept = folds.spans.filter { span in
            NSIntersectionRange(span,r).length == 0 && !(r.location > span.location && r.location <= NSMaxRange(span))
        }
        if kept.count != folds.spans.count { displayFolds(kept) }
    }
    @objc func toggleFold(_ sender:Any?) { foldBlock(editor.selectedRange()) }
    func foldBlock(_ selection:NSRange) {
        guard !editor.hasMarkedText() else { return }
        let first = editor.row(at:selection.location)
        if let existing = folds.spans.first(where:{ $0.location == first.content }) {
            displayFolds(folds.spans.filter { $0 != existing })
            return
        }
        var end = first.content
        if NSMaxRange(selection) > first.end {
            end = editor.row(at:NSMaxRange(selection)-1).content
        } else if let base = indent(first.start) {
            var p = first.end
            while p < editor.backing.length {
                let row = editor.row(at:p)
                if let width = indent(p) {
                    if width <= base { break }
                    end = row.content
                }
                guard row.end > p else { break }
                p = row.end
            }
        }
        guard end > first.content else { NSSound.beep(); return }
        let span = NSRange(location:first.content,length:end-first.content)
        editor.endMulti()
        editor.setSelectedRange(NSRange(location:first.start,length:0))
        let others = folds.spans.filter { NSIntersectionRange($0,span).length == 0 }
        displayFolds((others+[span]).sorted { $0.location < $1.location })
        editor.scrollRangeToVisible(editor.selectedRange())
    }
    func textView(_ textView:NSTextView,shouldChangeTextIn affectedCharRange:NSRange,replacementString:String?) -> Bool {
        expandFolds(nil)
        return true
    }
}
