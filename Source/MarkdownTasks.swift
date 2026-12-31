import Cocoa

extension Note {
    @objc func toggleMarkdownTasks(_ sender:Any?) {
        let r = editor.selectedRange()
        let first = editor.row(at:r.location).start
        let last = editor.row(at:max(r.location,NSMaxRange(r)-1)).start
        changeTasks(first,last)
    }

    func changeTasks(_ first:Int,_ last:Int) {
        let t = editor!
        guard active == .markdown || reader != nil, pages == nil, t.isEditable,
              !t.hasMarkedText(), !t.transforming, t.multi.isEmpty, !t.tape.playing,
              t.tape.recording == nil, t.backing.length <= 262144 else { return }
        var marks:[Int] = []
        MarkdownIndex.scan(t.backing) { _,r,kind in
            if r.location > last { return false }
            guard r.location >= first, case .body = kind, r.length >= 6 else { return true }
            let sample = t.backing.substring(with:NSRange(location:r.location,length:min(96,r.length)))
            if let mark = MarkdownList(sample as NSString)?.mark { marks.append(r.location+mark) }
            return true
        }
        guard let a = marks.first, let b = marks.last else { return }
        let selection = t.selectedRange()
        let span = NSRange(location:a,length:b-a+1)
        let value = NSMutableString(string:t.backing.substring(with:span))
        let checked = marks.contains { t.backing.character(at:$0) == 32 }
        for index in marks {
            value.replaceCharacters(in:NSRange(location:index-a,length:1),with:checked ? "x" : " ")
        }
        t.replace(span,with:value as String,caret:selection.location)
        t.setSelectedRange(selection)
        t.undoManager?.setActionName(ui("切换 Markdown 任务","Toggle Markdown Tasks"))
    }
}

extension MarkdownReader {
    func clickTask(_ point:NSPoint) -> Bool {
        guard printable, let lm = text.layoutManager, let tc = text.textContainer,
              let note, lm.numberOfGlyphs > 0 else { return false }
        let origin = text.textContainerOrigin
        let local = NSPoint(x:point.x-origin.x,y:point.y-origin.y)
        let glyph = lm.glyphIndex(for:local,in:tc)
        guard glyph < lm.numberOfGlyphs,
              lm.boundingRect(forGlyphRange:NSRange(location:glyph,length:1),in:tc).contains(local) else { return false }
        let index = lm.characterIndexForGlyph(at:glyph)
        guard let source = map.source(index), map.preview(source) == index,
              [0x2610,0x2611].contains(text.textStorage!.mutableString.character(at:index)) else { return false }
        note.changeTasks(source,source)
        return true
    }
}
