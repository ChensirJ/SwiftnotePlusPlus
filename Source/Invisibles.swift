import Cocoa

extension Note {
    @objc func toggleInvisibles(_ sender:Any?) { editor.showInvisibles.toggle() }
}

extension Editor {
    // Paint in view coordinates, not in the document's attributed string.
    // Only ask TextKit for locations of visible whitespace glyphs.
    func drawInvisibles(_ dirty:NSRect) {
        guard showInvisibles, let lm = layoutManager, let tc = textContainer,
              let doc = delegate as? Note else { return }
        let clip = dirty.intersection(visibleRect)
        guard !clip.isEmpty else { return }
        let origin = textContainerOrigin
        let range = lm.glyphRange(forBoundingRect:clip.offsetBy(dx:-origin.x,dy:-origin.y),in:tc)
        guard range.length > 0 else { return }
        let text = backing
        let cell = (" " as NSString).size(withAttributes:[.font:font ?? NSFont.systemFont(ofSize:15)]).width
        let marks = NSBezierPath()
        let dots = NSBezierPath()
        let radius = min(1.6,max(0.8,cell*0.12))
        lm.enumerateLineFragments(forGlyphRange:range) { rect,_,_,glyphs,_ in
            guard rect.height > 1 else { return }
            let part = NSIntersectionRange(range,glyphs)
            for g in part.location..<NSMaxRange(part) {
                let i = lm.characterIndexForGlyph(at:g)
                guard i < text.length else { continue }
                let c = text.character(at:i)
                guard c == 32 || c == 9 || c == 10 || c == 13 || c == 133 || c == 8232 || c == 8233,
                      !doc.folds.contains(i), !(c == 10 && i > 0 && text.character(at:i-1) == 13) else { continue }
                let x = origin.x + rect.minX + lm.location(forGlyphAt:g).x
                let y = origin.y + rect.midY
                if c == 32 {
                    dots.appendOval(in:NSRect(x:x+cell/2-radius,y:y-radius,width:2*radius,height:2*radius))
                } else {
                    let right = x + cell*0.86, left = x + cell*0.14
                    let tip = c == 9 ? right : left
                    let back = c == 9 ? tip-cell*0.28 : tip+cell*0.28
                    if c != 9 {
                        marks.move(to:NSPoint(x:right,y:y-cell*0.52))
                        marks.line(to:NSPoint(x:right,y:y))
                    } else { marks.move(to:NSPoint(x:left,y:y)) }
                    marks.line(to:NSPoint(x:tip,y:y))
                    marks.move(to:NSPoint(x:back,y:y-cell*0.27))
                    marks.line(to:NSPoint(x:tip,y:y))
                    marks.line(to:NSPoint(x:back,y:y+cell*0.27))
                }
            }
        }
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(rect:clip).addClip()
        NSColor.secondaryLabelColor.set()
        dots.fill()
        marks.lineWidth = radius
        marks.stroke()
        NSGraphicsContext.restoreGraphicsState()
    }
}
