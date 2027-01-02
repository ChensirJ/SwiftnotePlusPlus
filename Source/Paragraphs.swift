import Cocoa

extension Editor {
    func blankRow(_ line:Row) -> Bool {
        line.start == line.content || backing.rangeOfCharacter(from:CharacterSet.whitespaces.inverted,
            options:[],range:line.body).location == NSNotFound
    }

    func deleteBlankLinesEmacs(_ point:Int) {
        guard isEditable, !hasMarkedText(), multi.isEmpty, !transforming else { return }
        let current = row(at:point)
        let onBlank = blankRow(current)
        var first = current
        if onBlank {
            while first.start > 0 {
                let prior = row(at:previous(first.start))
                guard blankRow(prior) else { break }
                first = prior
            }
        }
        var end = current.end
        while end < backing.length {
            let following = row(at:end)
            guard blankRow(following), following.end > end else { break }
            end = following.end
        }
        let start = onBlank ? first.start : current.end
        guard start < end else { return }
        // Preserve the first actual line terminator, including CRLF.
        let keep = onBlank && end > first.end
        let separator = keep ? backing.substring(with:span(first.content,first.end)) : ""
        emacs.cancel()
        replace(span(start,end),with:separator,caret:onBlank ? start : point)
    }

    // Walk logical lines, not wrapped fragments. Skip the separator under point
    // before looking for the next paragraph boundary.
    func paragraphBoundary(_ point:Int,backward:Bool,count:Int = 1) -> Int {
        let end = backing.length
        var p = point
        for _ in 0..<count {
            if backward {
                if p == 0 { break }
                var line = row(at:previous(p))
                while blankRow(line) && line.start > 0 { line = row(at:previous(line.start)) }
                while line.start > 0 {
                    let prior = row(at:previous(line.start))
                    if blankRow(prior) { break }
                    line = prior
                }
                p = line.start
            } else {
                if p == end { break }
                var line = row(at:p)
                while blankRow(line) {
                    guard line.end < end else { return end }
                    line = row(at:line.end)
                }
                while !blankRow(line) && line.end < end { line = row(at:line.end) }
                p = blankRow(line) ? line.start : end

            }
        }
        return p
    }

    func paragraphObject(_ point:Int,around:Bool,count:Int) -> NSRange? {
        let end = backing.length
        guard count > 0, end > 0 else { return nil }
        var first = row(at:point)
        if first.start == end { first = row(at:previous(end)) }
        let blank = blankRow(first)
        while first.start > 0 {
            let prior = row(at:previous(first.start))
            if blankRow(prior) != blank { break }
            first = prior
        }
        var stop = first.end
        while stop < end && blankRow(row(at:stop)) == blank { stop = row(at:stop).end }
        if blank && around && stop < end { stop = paragraphBoundary(stop,backward:false) }
        for _ in 1..<count {
            guard stop < end else { return nil }
            while stop < end && blankRow(row(at:stop)) { stop = row(at:stop).end }
            guard stop < end else { return nil }
            stop = paragraphBoundary(stop,backward:false)
        }
        if around && !blank {
            if stop == end {
                while first.start > 0 {
                    let prior = row(at:previous(first.start))
                    if !blankRow(prior) { break }
                    first = prior
                }
            } else {
                while stop < end && blankRow(row(at:stop)) { stop = row(at:stop).end }
            }
        }
        return span(first.start,stop)
    }
}
