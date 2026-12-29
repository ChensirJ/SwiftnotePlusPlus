import Cocoa

final class Gutter: NSView {
    weak var note: Note?
    weak var editor: Editor?
    override var isFlipped: Bool { true }
    var font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium)

    // Draw only the first visual fragment of each logical line, using
    // TextKit's actual positions even for wrapped text and fallback fonts.
    func rows() -> [(Int,CGFloat)] {
        guard let editor, let note, let lm = editor.layoutManager,
              let container = editor.textContainer, let storage = editor.textStorage else { return [] }
        let origin = editor.textContainerOrigin
        let viewport = editor.visibleRect.offsetBy(dx: -origin.x, dy: -origin.y)
        let glyphs = lm.glyphRange(forBoundingRect: viewport, in: container)
        var result: [(Int,CGFloat)] = []
        func append(_ offset: Int, _ r: NSRect) {
            if r.height < 0.1 { return }
            let (line,column) = note.position(offset)
            if column == 1 {
                let pt = NSPoint(x: 0, y: origin.y + r.midY)
                result.append((line,convert(pt,from: editor).y))
            }
        }
        lm.enumerateLineFragments(forGlyphRange: glyphs) { rect, _, _, range, _ in
            append(lm.characterIndexForGlyph(at:range.location),rect)
        }
        if lm.extraLineFragmentTextContainer === container && lm.extraLineFragmentRect.intersects(viewport) {
            append(storage.length,lm.extraLineFragmentRect)
        }
        return result
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.controlBackgroundColor.setFill()
        dirtyRect.intersection(bounds).fill()
        NSColor.separatorColor.setFill()
        NSRect(x: bounds.maxX-1,y: 0,width: 1,height: bounds.height).fill()
        guard let note, let editor else { return }
        let current = note.position(editor.selectedRange().location).0
        let visibleRows = rows()
        for (idx,pair) in visibleRows.enumerated() {
            let (n,y) = pair
            if !note.bookmarks.isEmpty, let start = note.offset(line:n), note.bookmarks.contains(start) {
                NSColor.controlAccentColor.setFill()
                NSBezierPath(ovalIn:NSRect(x:6,y:y-4.5,width:9,height:9)).fill()
            }
            if (idx+1 < visibleRows.count || !note.folds.spans.isEmpty), let collapsed = note.foldMarker(n) {
                let path = NSBezierPath()
                let pts:[(CGFloat,CGFloat)] = collapsed ? [(56,-5),(62,0),(56,5)] : [(54,-2),(59,3),(64,-2)]
                path.move(to:NSPoint(x:pts[0].0,y:y+pts[0].1))
                for p in pts.dropFirst() { path.line(to:NSPoint(x:p.0,y:y+p.1)) }
                path.lineWidth = 1.6
                (collapsed ? NSColor.controlAccentColor : NSColor.tertiaryLabelColor).setStroke()
                path.stroke()
            }
            let label = "\(n)" as NSString
            let attrs: [NSAttributedString.Key:Any] = [
                .font: font, .foregroundColor: n == current ? NSColor.controlAccentColor : NSColor.secondaryLabelColor
            ]
            let size = label.size(withAttributes: attrs)
            label.draw(at: NSPoint(x: bounds.width-size.width-18,y: floor(y-size.height/2)),withAttributes: attrs)
        }
    }

    override func mouseDown(with event: NSEvent) {
        guard let note, let editor else { return }
        let y = convert(event.locationInWindow, from:nil).y
        guard let row = rows().last(where:{ $0.1 <= y + (editor.font?.pointSize ?? 15)*0.6 }), let start = note.offset(line: row.0) else { return }
        if convert(event.locationInWindow,from:nil).x < 20 || event.modifierFlags.contains(.option) {
            note.toggle(at:start)
            return
        }
        if convert(event.locationInWindow,from:nil).x >= 51, note.foldMarker(row.0) != nil {
            window?.makeFirstResponder(editor)
            note.foldBlock(NSRange(location:start,length:0))
            return
        }
        let end = note.offset(line: row.0+1) ?? editor.textStorage!.length
        window?.makeFirstResponder(editor)
        editor.setSelectedRange(NSRange(location:start,length:end-start))
    }
}
