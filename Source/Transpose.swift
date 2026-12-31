import Cocoa

extension Editor {
    // The word on the right includes the word under point. At the end of
    // the buffer use the final two words. Never reorder their separator.
    func transposeWordsEmacs(_ point:Int) {
        guard isEditable, !hasMarkedText(), multi.isEmpty, !transforming else { return }
        let text = backing
        func isWord(_ i:Int) -> Bool {
            guard i < text.length else { return false }
            return text.rangeOfCharacter(from:.alphanumerics,options:[],range:span(i,next(i))).location != NSNotFound
        }
        func beginning(_ end:Int) -> Int {
            var i = end
            while i > 0 && isWord(previous(i)) { i = previous(i) }
            return i
        }
        func before(_ start:Int) -> Int {
            var i = start
            while i > 0 && !isWord(previous(i)) { i = previous(i) }
            return i
        }
        var end = point
        while end < text.length && !isWord(end) { end = next(end) }
        if end == text.length { end = before(point) }
        else { while end < text.length && isWord(end) { end = next(end) } }
        let right = beginning(end)
        let leftEnd = before(right)
        let left = beginning(leftEnd)
        guard left < leftEnd && right < end else { return }
        let value = text.substring(with:span(right,end)) + text.substring(with:span(leftEnd,right)) + text.substring(with:span(left,leftEnd))
        emacs.cancel()
        replace(span(left,end),with:value,caret:end)
        undoManager?.setActionName(ui("交换单词","Transpose Words"))
    }

    func transposeLinesEmacs(_ point:Int) {
        guard isEditable, !hasMarkedText(), multi.isEmpty, !transforming else { return }
        var line = row(at:point)
        if line.start == backing.length && point > 0 { line = row(at:previous(point)) }
        guard line.start > 0 else { return }
        let prior = row(at:previous(line.start))
        let value = backing.substring(with:line.body) + backing.substring(with:span(prior.content,prior.end)) + backing.substring(with:prior.body)
        emacs.cancel()
        replace(span(prior.start,line.content),with:value,caret:line.end)
        undoManager?.setActionName(ui("交换行","Transpose Lines"))
    }

    func joinPreviousEmacs(_ point:Int) {
        guard isEditable, !hasMarkedText(), multi.isEmpty, !transforming else { return }
        let line = row(at:point)
        guard line.start > 0 else { return }
        let prior = row(at:previous(line.start))
        let text = backing
        func blank(_ i:Int) -> Bool { text.character(at:i) == 32 || text.character(at:i) == 9 }
        var a = prior.content, b = line.start
        while a > prior.start && blank(a-1) { a -= 1 }
        while b < line.content && blank(b) { b += 1 }
        let space = a > prior.start && b < line.content &&
            ![40,91,123].contains(text.character(at:a-1)) && ![41,93,125].contains(text.character(at:b))
        emacs.cancel()
        replace(span(a,b),with:space ? " " : "",caret:a)
        undoManager?.setActionName(ui("向上合并行","Join with Previous Line"))
    }
}
