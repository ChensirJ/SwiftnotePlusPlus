import Cocoa

// Draw only matches intersecting visible text. No persistent text attributes,
// no edits and no traversal of the entire results array while scrolling.
extension Editor {
    func drawMatches(_ rect:NSRect) {
        if !occurrences.isEmpty && matches.isEmpty && multi.isEmpty {
            drawRanges(occurrences,in:rect,color:.systemTeal)
        }
        drawRanges(matches,in:rect,color:.systemYellow)
    }
    private func drawRanges(_ matches:[NSRange],in rect:NSRect,color:NSColor) {
        guard !matches.isEmpty, let lm = layoutManager, let tc = textContainer else { return }
        let origin = textContainerOrigin
        let clip = rect.intersection(visibleRect)
        if clip.isEmpty { return }
        let visibleGlyphs = lm.glyphRange(forBoundingRect:clip.offsetBy(dx:-origin.x,dy:-origin.y),in:tc)
        let visibleChars = lm.characterRange(forGlyphRange:visibleGlyphs,actualGlyphRange:nil)
        var lo = 0, hi = matches.count
        while lo < hi {
            let mid = (lo+hi)/2
            if NSMaxRange(matches[mid]) <= visibleChars.location { lo = mid+1 } else { hi = mid }
        }
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(rect:clip).addClip()
        color.withAlphaComponent(0.34).setFill()
        for i in lo..<matches.count {
            let match = matches[i]
            if match.location >= NSMaxRange(visibleChars) { break }
            let part = NSIntersectionRange(match,visibleChars)
            if part.length == 0 || NSMaxRange(part) > backing.length { continue }
            let glyphs = lm.glyphRange(forCharacterRange:part,actualCharacterRange:nil)
            lm.enumerateEnclosingRects(forGlyphRange:glyphs,withinSelectedGlyphRange:NSRange(location:NSNotFound,length:0),
                                       in:tc) { box,_ in
                NSBezierPath(roundedRect:box.offsetBy(dx:origin.x,dy:origin.y),xRadius:3,yRadius:3).fill()
            }
        }
        NSGraphicsContext.restoreGraphicsState()
    }
}
