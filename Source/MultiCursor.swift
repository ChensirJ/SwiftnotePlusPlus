import Cocoa

/// AppKit exposes only one insertion point for NSTextView. Use the last
/// added range as its first responder selection; other ranges are overlays.
extension Editor {
    var points:[NSRange] { multi.isEmpty ? [selectedRange()] : multi }

    func endMulti() {
        if !multi.isEmpty {
            multi = []
            needsDisplay = true
            refresh()
        }
    }

    func setPoints(_ values:[NSRange]) {
        guard let active = values.last, values.count <= 4096 else { NSSound.beep(); return }
        let length = backing.length
        var end = -1
        for r in values.sorted(by:{ $0.location < $1.location }) {
            if r.location < end || r.location > length || r.length > length-r.location { NSSound.beep(); return }
            end = NSMaxRange(r)
        }
        multi = []
        setSelectedRange(active)
        if values.count > 1 { tape.cancel(); multi = values }
        scrollRangeToVisible(active)
        needsDisplay = true
        refresh()
    }

    func addClick(_ location:Int) {
        var ranges = points
        if let i = ranges.firstIndex(where:{ $0.location == location || NSLocationInRange(location,$0) }) {
            if ranges.count > 1 { ranges.remove(at:i) }
        } else {
            ranges.append(NSRange(location:location,length:0))
        }
        setPoints(ranges)
    }

    @objc func addCursor(_ sender:NSMenuItem) {
        guard mode == 0, !hasMarkedText() else { NSSound.beep(); return }
        var values = points
        guard let last = values.last else { return }
        let q = vertical(last.location,by:sender.tag == 1 ? -1 : 1)
        guard !values.contains(where:{$0.location == q}) else { return }
        values.append(span(q,q))
        setPoints(values)
    }

    @objc func fewerCursors(_ sender:Any?) {
        if multi.count > 1 { setPoints(Array(multi.dropLast())) }
    }

    @objc func selectOccurrences(_ sender:NSMenuItem) {
        guard mode == 0, !hasMarkedText() else { NSSound.beep(); return }
        let all = sender.tag == 1
        var ranges = points
        var first = ranges[0]
        if first.length == 0 {
            first = selectionRange(forProposedRange:first,granularity:.selectByWord)
            guard first.length > 0, NSMaxRange(first) <= backing.length else { return }
            if !all { setPoints([first]); return }
            ranges = [first]
        }
        let s = backing
        let needle = s.substring(with:first)
        if all {
            var values:[NSRange] = []
            var i = 0
            while i < s.length {
                let hit = s.range(of:needle,options:.literal,range:NSRange(location:i,length:s.length-i))
                if hit.location == NSNotFound || hit.length == 0 { break }
                values.append(hit)
                if values.count > 4096 { NSSound.beep(); return }
                i = NSMaxRange(hit)
            }
            if !values.isEmpty { setPoints(values) }
        } else {
            let start = NSMaxRange(ranges.last!)
            for area in [span(start,s.length),span(0,start)] {
                var offset = area.location
                while offset < NSMaxRange(area) {
                    let hit = s.range(of:needle,options:.literal,range:span(offset,NSMaxRange(area)))
                    if hit.location == NSNotFound || hit.length == 0 { break }
                    if !ranges.contains(where:{ NSIntersectionRange($0,hit).length > 0 || $0.location == hit.location }) {
                        ranges.append(hit)
                        setPoints(ranges)
                        return
                    }
                    offset = NSMaxRange(hit)
                }
            }
            NSSound.beep()
        }
    }

    func multiMove(_ direction:UInt16) {
        var values:[NSRange] = []
        var seen = Set<Int>()
        for r in multi {
            let q:Int
            switch direction {
            case 123: q = r.length == 0 ? previous(r.location) : r.location
            case 124: q = r.length == 0 ? next(r.location) : NSMaxRange(r)
            case 125: q = vertical(r.location,by:1)
            default: q = vertical(r.location,by:-1)
            }
            if seen.insert(q).inserted { values.append(span(q,q)) }
        }
        setPoints(values)
    }

    func multiEdit(_ text:String,delete:Int = 0,custom:((NSRange)->(String,Int))? = nil) {
        guard !multi.isEmpty, isEditable, !hasMarkedText() else { return }
        let s = backing
        let length = text.utf16.count
        guard length <= (32*1024*1024)/multi.count else { NSSound.beep(); return }
        let column = columnMode
        let selectionOnly = column && multi.contains { $0.length > 0 }
        var targets:[NSRange] = []
        for r in multi {
            guard NSMaxRange(r) <= s.length else { endMulti(); return }
            if column && r.length == 0 && delete != 0 {
                let line = row(at:r.location)
                if selectionOnly || (delete < 0 && r.location == line.start) || (delete > 0 && r.location == line.content) {
                    targets.append(r)
                    continue
                }
            }
            if r.length == 0 && delete < 0 { targets.append(span(previous(r.location),r.location)) }
            else if r.length == 0 && delete > 0 { targets.append(span(r.location,next(r.location))) }
            else { targets.append(r) }
        }
        let sorted = targets.sorted { $0.location < $1.location }
        guard let first = sorted.first, let last = sorted.last else { return }
        let region = span(first.location,NSMaxRange(last))
        let output = NSMutableString(capacity:region.length)
        var i = first.location
        var after = [NSRange:Int]()
        for edit in sorted {
            guard edit.location >= i else { NSSound.beep(); return }
            if edit.location > i { output.append(s.substring(with:span(i,edit.location))) }
            let (value,offset) = custom?(edit) ?? (text,length)
            after[edit] = first.location + output.length + offset
            output.append(value)
            i = NSMaxRange(edit)
        }
        var seen = Set<Int>()
        var carets:[NSRange] = []
        for edit in targets {
            if let p = after[edit],seen.insert(p).inserted { carets.append(span(p,p)) }
        }
        multi = []
        if region.length != 0 || output.length != 0 {
            replace(region,with:output as String)
            undoManager?.setActionName(ui("多光标编辑","Multi-Cursor Edit"))
        }
        setPoints(carets)
        columnMode = column && !multi.isEmpty
    }

    func drawExtraSelections(in rect:NSRect) {
        guard multi.count > 1, let lm = layoutManager, let tc = textContainer else { return }
        let origin = textContainerOrigin
        let clip = rect.intersection(visibleRect)
        guard !clip.isEmpty else { return }
        let glyphs = lm.glyphRange(forBoundingRect:clip.offsetBy(dx:-origin.x,dy:-origin.y),in:tc)
        let chars = lm.characterRange(forGlyphRange:glyphs,actualGlyphRange:nil)
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSBezierPath(rect:clip).addClip()
        for r in multi.dropLast() {
            if NSMaxRange(r) < chars.location || r.location > NSMaxRange(chars) ||
                NSMaxRange(r) > backing.length { continue }
            if r.length == 0 {
                let caret = firstRect(forCharacterRange:r,actualRange:nil)
                guard let window, caret.height > 0 else { continue }
                var local = convert(window.convertFromScreen(caret),from:nil)
                local.size.width = 2
                NSColor.controlAccentColor.setFill()
                local.fill()
            } else {
                let g = lm.glyphRange(forCharacterRange:r,actualCharacterRange:nil)
                NSColor.selectedTextBackgroundColor.withAlphaComponent(0.75).setFill()
                lm.enumerateEnclosingRects(forGlyphRange:g,withinSelectedGlyphRange:NSRange(location:NSNotFound,length:0),in:tc) { box,_ in
                    box.offsetBy(dx:origin.x,dy:origin.y).fill()
                }
            }
        }
    }
}
