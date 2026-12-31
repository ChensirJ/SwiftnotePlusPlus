import Cocoa

struct ReaderMap {
    private var anchors:[(Int,Int)] = []
    mutating func add(_ source:Int,_ preview:Int) {
        anchors.append((source,preview))
    }
    private func lookup(_ point:Int,reverse:Bool) -> Int? {
        var lo = 0, hi = anchors.count
        while lo < hi {
            let mid = (lo+hi)/2, pair = anchors[mid]
            if (reverse ? pair.1 : pair.0) <= point { lo = mid+1 }
            else { hi = mid }
        }
        guard !anchors.isEmpty else { return nil }
        let target = anchors[max(0,lo-1)]
        return reverse ? target.0 : target.1
    }
    func source(_ point:Int) -> Int? { lookup(point,reverse:true) }
    func preview(_ point:Int) -> Int? { lookup(point,reverse:false) }
}

final class ReaderText:NSTextView {
    weak var reader:MarkdownReader?
    var panels = PanelIndex()
    var buttons:[Int:(NSRect,NSRange)] = [:]
    var copied:Int?
    override func drawBackground(in rect:NSRect) {
        super.drawBackground(in:rect)
        buttons = buttons.filter { !$0.value.0.intersects(rect) && $0.value.0.intersects(visibleRect) }
        drawPanels(rect)
    }
    override func mouseDown(with event:NSEvent) {
        if event.modifierFlags.contains(.option),let reader {
            reader.jump(characterIndexForInsertion(at:convert(event.locationInWindow,from:nil)))
            return
        }
        if event.modifierFlags.intersection([.command,.control,.shift,.option]).isEmpty, event.clickCount == 1, (copyBlock(at:convert(event.locationInWindow,from:nil),to:.general) || reader?.clickTask(convert(event.locationInWindow,from:nil)) == true) { return }
        super.mouseDown(with:event)
    }
}

extension MarkdownReader {
    func jump(_ offset:Int) {
        guard printable, let editor = note?.editor,!editor.hasMarkedText(),
              let p = map.source(offset), p <= editor.backing.length else { return }
        editor.window?.makeFirstResponder(editor)
        editor.endMulti()
        editor.vim.reset()
        editor.emacs.cancel()
        editor.cursor(p)
        editor.refresh()
    }

    func follow() {
        guard followsSource, printable, let editor = note?.editor,
              let clip = editor.enclosingScrollView?.contentView,
              let lm = text.layoutManager else { return }
        let top = clip.bounds.minY
        let y:CGFloat
        if top <= 0 { y = 0 }
        else if clip.bounds.maxY >= editor.bounds.maxY-1 {
            y = text.bounds.height-pane.contentSize.height
        } else {
            let p = editor.characterIndexForInsertion(at:NSPoint(x:editor.textContainerOrigin.x+6,y:top+1))
            guard let target = map.preview(p), target < (text.textStorage?.length ?? 0) else { return }
            let glyph = lm.glyphIndexForCharacter(at:target)
            guard glyph < lm.numberOfGlyphs else { return }
            y = lm.lineFragmentRect(forGlyphAt:glyph,effectiveRange:nil).minY + text.textContainerOrigin.y - 6
        }
        let dest = max(0,min(y,text.bounds.height-pane.contentSize.height))
        guard abs(dest-pane.contentView.bounds.minY) > 0.5 else { return }
        pane.contentView.scroll(to:NSPoint(x:0,y:dest))
        pane.reflectScrolledClipView(pane.contentView)
    }
}

extension Note {
    @objc func toggleReaderFollow(_ sender:Any?) {
        guard let reader else { return }
        reader.followsSource.toggle()
        reader.follow()
    }
}
