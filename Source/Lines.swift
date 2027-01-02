import Cocoa

extension Editor {
    // A selection ending exactly at the next line start excludes that line.
    func selectedRows(_ range:NSRange) -> NSRange {
        let last = range.length == 0 ? range.location : previous(NSMaxRange(range))
        return span(row(at:range.location).start,row(at:last).end)
    }

    func indent(_ range:NSRange,reverse:Bool,preserve:Bool = false) {
        let area = selectedRows(range)
        let value = backing.substring(with:area)
        var result = ""
        var start = area.location
        repeat {
            let line = row(at:start)
            var text = backing.substring(with:line.range)
            if reverse {
                if text.first == "\t" { text.removeFirst() }
                else { for _ in 0..<indentation.width where text.first == " " { text.removeFirst() } }
            } else { text = indentation.unit+text }
            result += text
            start = line.end
        } while start < NSMaxRange(area)
        if value != result {
            let diff = result.utf16.count-area.length
            let caret = preserve && range.length == 0 ? max(area.location,range.location+diff) : area.location
            replace(area,with:result,caret:caret)
            if preserve && range.length > 0 { setSelectedRange(NSRange(location:area.location,length:result.utf16.count)) }
        }
    }

    func joinRows(count:Int,raw:Bool = false,selection:Bool = false) {
        guard isEditable, !hasMarkedText(), multi.isEmpty, !transforming else { return }
        let range = selectedRange()
        let first = row(at:range.location)
        let stop = selection && range.length > 0 ? previous(NSMaxRange(range)) : nil
        var last = first
        var value = backing.substring(with:first.body)
        var joined = 0
        // The virtual line after a final terminator is not a join target.
        while last.end > last.content && last.end < backing.length {
            if let stop {
                if joined > 0 && last.end > stop { break }
            } else if joined+1 >= count { break }
            last = row(at:last.end)
            let body = backing.substring(with:last.body)
            if raw { value += body }
            else {
                let next = body.drop(while:{ $0 == " " || $0 == "\t" })
                if !next.isEmpty && !value.isEmpty && value.last?.isWhitespace != true { value += " " }
                value += next
            }
            joined += 1
        }
        guard joined > 0 else { return }
        vim.reset()
        emacs.cancel()
        let position = first.content-first.start
        let result = value as NSString
        // A join may combine a base and a mark into one grapheme.
        let offset = position < result.length ? result.rangeOfComposedCharacterSequence(at:position).location : position
        replace(span(first.start,last.content),with:value,caret:first.start+offset)
        undoManager?.setActionName(raw ? ui("仅移除换行","Remove Line Breaks") : ui("合并行","Join Lines"))
    }

    @objc func copyWholeLines(_ sender:Any?) {
        if !transferLines(to:.general,cut:false) { NSSound.beep() }
    }

    @objc func cutWholeLines(_ sender:Any?) {
        if !transferLines(to:.general,cut:true) { NSSound.beep() }
    }

    func transferLines(to board:NSPasteboard,cut:Bool) -> Bool {
        guard let doc = delegate as? Note, doc.pages == nil, multi.isEmpty,
              !hasMarkedText(), !transforming, !tape.playing, !cut || isEditable else { return false }
        let selection = selectedRange(), revision = doc.revision
        let area = selectedRows(selection)
        // Do not clear the clipboard at a trailing empty caret position.
        guard area.length > 0 else { return false }
        let text = backing.substring(with:area)
        board.clearContents()
        guard board.setString(text,forType:.string) else { return false }
        if cut {
            guard doc.revision == revision, selectedRange() == selection, isEditable,
                  !hasMarkedText(), multi.isEmpty else { return false }
            deleteLines(nil)
        }
        return true
    }

    @objc func duplicateLines(_ sender:Any?) {
        let r = selectedRows(selectedRange())
        let pos = NSMaxRange(r)
        let text = backing.substring(with:r)
        let separator = text.last?.isNewline == true ? "" : ending.text
        replace(span(pos,pos),with:separator+text,caret:pos+separator.utf16.count)
    }

    @objc func deleteLines(_ sender:Any?) {
        var r = selectedRows(selectedRange())
        if r.location > 0 && NSMaxRange(r) == backing.length &&
            (r.length == 0 || backing.substring(with:r).last?.isNewline != true) {
            r = span(previous(r.location),backing.length)
        }
        replace(r,with:"")
    }

    @objc func indentLines(_ sender:Any?) { indent(selectedRange(),reverse:false,preserve:true) }
    @objc func outdentLines(_ sender:Any?) { indent(selectedRange(),reverse:true,preserve:true) }
    @objc func joinSelected(_ sender:Any?) { joinRows(count:2,selection:true) }
    @objc func joinRaw(_ sender:Any?) { joinRows(count:2,raw:true,selection:true) }

    @objc func moveLines(_ item:NSMenuItem) {
        let down = item.tag == 1
        let area = selectedRows(selectedRange())
        let tail = row(at:area.length == 0 ? area.location : previous(NSMaxRange(area)))
        if down && tail.end == tail.content || !down && area.location == 0 { return }
        let other = row(at:down ? tail.end : previous(area.location))
        let part = backing.substring(with:span(area.location,tail.content))
        let swap = backing.substring(with:other.body)
        let gap = down ? span(tail.content,tail.end) : span(other.content,other.end)
        let separator = backing.substring(with:gap)
        let region = down ? span(area.location,other.content) : span(other.start,tail.content)
        let output = down ? swap+separator+part : part+separator+swap
        let location = region.location + (down ? swap.utf16.count+separator.utf16.count : 0)
        let hadSelection = selectedRange().length > 0
        replace(region,with:output,caret:location)
        if hadSelection { setSelectedRange(NSRange(location:location,length:part.utf16.count)) }
    }
}
