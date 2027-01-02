import Cocoa

final class EmacsState {
    var argument = EmacsArgument()
    var mark:Int?
    var point = 0
    var chord = false
    var gotoPrefix = false
    var ring:[String] = []
    var ringIndex = 0
    var lastYank:NSRange?
    var chainKill = false
    var label:String { argument.active ? "Emacs · "+String(argument.value) : gotoPrefix ? "Emacs · M-g" : chord ? "Emacs · C-x" : mark == nil ? "Emacs" : "Emacs · MARK" }
    func cancel() {
        argument = EmacsArgument()
        gotoPrefix = false
        mark = nil
        chord = false
        chainKill = false
        lastYank = nil
    }
}

extension Editor {
    private func kill(_ range:NSRange,copyOnly:Bool = false,backward:Bool = false) {
        guard range.length > 0 else { return }
        let text = backing.substring(with:range)
        let chain = emacs.chainKill && !emacs.ring.isEmpty && !copyOnly
        if chain {
            if backward { emacs.ring[0] = text + emacs.ring[0] }
            else { emacs.ring[0] += text }
        } else {
            emacs.ring.insert(text,at:0)
        }
        // Bound the ring by item count and approximate UTF-16 storage.
        var remaining = 4*1024*1024
        for (i,item) in emacs.ring.enumerated() {
            remaining -= item.utf16.count
            if i >= 30 || (i > 0 && remaining < 0) {
                emacs.ring.removeSubrange(i...)
                break
            }
        }
        emacs.cancel()
        if copyOnly { cursor(NSMaxRange(range)); return }
        replace(range,with:"")
        emacs.chainKill = true
    }

    private func yankRing(rotate:Bool) {
        let e = emacs
        guard !e.ring.isEmpty else { return }
        var range = selectedRange()
        if rotate {
            guard let old = e.lastYank, range.length == 0, range.location == NSMaxRange(old),
                  NSMaxRange(old) <= backing.length,
                  backing.substring(with:old).utf8.elementsEqual(e.ring[e.ringIndex].utf8) else { return }
            range = old
            e.ringIndex = (e.ringIndex+1)%e.ring.count
        } else { e.ringIndex = 0 }
        let value = e.ring[e.ringIndex]
        replace(range,with:value)
        e.lastYank = NSRange(location:range.location,length:value.utf16.count)
    }

    func emacsKey(_ key:String,mods:NSEvent.ModifierFlags,code:UInt16) -> Bool {
        defer { refresh() }
        let e = emacs, ctrl = mods.contains(.control), meta = mods.contains(.option)
        let r = selectedRange()
        let p = e.mark == nil ? r.location : min(e.point,backing.length)
        let line = row(at:p)
        if !e.chord && !e.gotoPrefix && e.argument.consume(key,ctrl:ctrl,meta:meta) {
            capture(.emacs(key,ctrl ? .control : .option,code))
            return true
        }
        let prefixed = e.argument.active
        let amount = e.argument.value
        e.argument = EmacsArgument()
        if prefixed && code != 53 && !(ctrl && key == "g") {
            guard (ctrl && !meta && ["a","e","b","f","n","p","d","h","o","k"].contains(key)) ||
                  (meta && !ctrl && ["f","b","d","u","l","c","{","}"].contains(key)) else {
                if tape.playing { tape.error = true } else { NSSound.beep() }
                return true
            }
        }
        if e.gotoPrefix {
            e.gotoPrefix = false
            if code == 53 || (ctrl && key == "g") { e.cancel(); cursor(p) }
            else if key == "g" && !ctrl && !tape.playing { jump() }
            else { NSSound.beep() }
            return true
        }
        if !e.chord && meta && !ctrl && key == "g" && !tape.playing {
            e.gotoPrefix = true
            e.lastYank = nil; e.chainKill = false
            return true
        }
        if !e.chord && ((ctrl && meta && ["f","b","k"," "].contains(key)) || (ctrl && !meta && ["a","b","d","e","f","g","h","k","n","o","p","t","w","y"," ","@"].contains(key)) ||
                         (meta && !ctrl && ["f","b","d","w","y","<",">","u","l","c","t","^","{","}","h","m","i"," ","\\"].contains(key))) {
            capture(.emacs(key,mods,code))
        }
        if !(meta && key == "y") { e.lastYank = nil }
        if !(ctrl && key == "k") && !(meta && (key == "d" || code == 51)) { e.chainKill = false }
        if code == 53 || (ctrl && key == "g") {
            e.cancel()
            cursor(p)
            return true
        }
        if e.chord {
            e.chord = false
            let doc = window?.windowController?.document as? Note
            switch (ctrl,key) {
            case (true,"u"),(true,"l"):
                guard r.length > 0 else { NSSound.beep(); return true }
                convertCase(key == "u" ? .upper : .lower,r,landing:.select)
            case (true,"o"): deleteBlankLinesEmacs(p)
            case (true,"t"): transposeLinesEmacs(p)
            case (true,"s"): doc?.save(nil)
            case (true,"f"): docs.selectFiles(nil)
            case (true,"x"):
                if let anchor = e.mark { e.mark = p; e.point = anchor; scrollRangeToVisible(span(anchor,anchor)) }
            case (false,"("): beginTape("•")
            case (false,")"): finishTape()
            case (false,"e"): playRecording(nil)
            case (false,"k"): window?.performClose(nil)
            case (false,"h"):
                e.mark = 0
                e.point = backing.length
                selectAll(nil)
            case (false,"u"): undoManager?.undo()
            default: NSSound.beep()
            }
            return true
        }
        func go(_ q:Int) {
            if let mark = e.mark {
                e.point = q
                setSelectedRange(span(min(mark,backing.length),q))
                scrollRangeToVisible(span(q,q))
            } else { cursor(q) }
        }
        if prefixed {
            if meta {
                if key == "{" || key == "}" {
                    go(paragraphBoundary(p,backward:(key == "{") != (amount < 0),count:abs(amount)))
                } else {
                    let q = emacsStep(p,count:key == "b" ? -amount : amount,byWord:true)
                    switch key {
                    case "u","l","c":
                        // Backward case changes leave point after the transformed
                        // span, including any expansion such as ß -> SS.
                        guard p != q else { return true }
                        convertCase(key == "u" ? .upper : key == "l" ? .lower : .title,
                                    span(p,q),landing:.end)
                    case "d": kill(span(p,q),backward:q < p)
                    default: go(q)
                    }
                }
            } else {
                switch key {
                case "a","e":
                    let target = row(at:vertical(line.start,by:amount-1))
                    go(key == "a" ? target.start : target.content)
                case "b","f": go(emacsStep(p,count:key == "b" ? -amount : amount))
                case "n","p": go(vertical(p,by:key == "p" ? -amount : amount))
                case "d","h":
                    let q = emacsStep(p,count:key == "h" ? -amount : amount)
                    if p != q { e.cancel(); replace(span(p,q),with:"") }
                case "o":
                    if amount > 0 { replace(span(p,p),with:String(repeating:ending.text,count:amount),caret:p) }
                case "k":
                    var q = line.start
                    if amount > 0 {
                        for _ in 0..<amount {
                            if q >= backing.length { break }
                            q = row(at:q).end
                        }
                    } else if amount < 0 { q = row(at:vertical(p,by:amount)).start }
                    kill(span(p,q),backward:q < p)
                default: break
                }
            }
            return true
        }
        if ctrl && meta {
            switch key {
            case "f","b","k"," ":
                guard let q = expressionEnd(p,backward:key == "b") else { NSSound.beep(); return true }
                if key == "k" { kill(span(p,q)) }
                else if key == " " { e.mark = q; e.point = p; setSelectedRange(span(p,q)) }
                else { go(q) }
            case "u":
                if p > 0, let r = pairs(at:p).enclosing(previous(p)) { go(r.location) }
            default: return false
            }
            return true
        }
        if ctrl {
            switch key {
            case "x": e.chord = true
            case " ","@":
                e.mark = p
                e.point = p
                cursor(p)
            case "a": go(line.start)
            case "e": go(line.content)
            case "p": go(vertical(p,by:-1))
            case "n": go(vertical(p,by:1))
            case "b": go(previous(p))
            case "f": go(next(p))
            case "d": replace(r.length > 0 ? r : span(p,next(p)),with:"")
            case "h": replace(r.length > 0 ? r : span(previous(p),p),with:"")
            case "k": kill(span(p,p == line.content ? line.end : line.content))
            case "w": kill(r)
            case "y": yankRing(rotate:false)
            case "s": showFind()
            case "r": findAction(3)
            case "v": pageDown(nil)
            case "o": replace(span(p,p),with:ending.text,caret:p)
            case "_","/": undoManager?.undo()
            case "t":
                let b = p == line.content ? previous(p) : p
                if b > line.start && b < line.content {
                    let a = previous(b), c = next(b)
                    replace(span(a,c),with:backing.substring(with:span(b,c))+backing.substring(with:span(a,b)))
                }
            default: return false
            }
            return true
        }
        if meta {
            if key == "x" {
                guard !tape.playing else { tape.error = true; return true }
                (delegate as? Note)?.showPalette(nil)
                return true
            }
            if key == ";" { toggleLineComment(nil); return true }
            if code == 51 { kill(span(word(p,"b"),p),backward:true); return true }
            switch key {
            case " ","\\":
                // Work in UTF-16 offsets; stop at line endings and nonbreaking spaces.
                let text = backing
                func horizontal(_ i:Int) -> Bool {
                    let c = text.character(at:i)
                    return c == 32 || c == 9
                }
                var start = p, end = p
                while start > 0 && horizontal(start - 1) { start -= 1 }
                while end < text.length && horizontal(end) { end += 1 }
                let target = key == " " ? " " : ""
                e.cancel()
                if (start == end && target.isEmpty) ||
                    (end == start + 1 && !target.isEmpty && text.character(at:start) == 32) {
                    cursor(end)
                } else {
                    replace(span(start,end),with:target,caret:start + target.utf16.count)
                }
            case "m":
                let indent = backing.rangeOfCharacter(from:CharacterSet(charactersIn:" \t").inverted,
                                                       options:[],range:line.body)
                go(indent.location == NSNotFound ? line.content : indent.location)
            case "i":
                guard isEditable, !transforming, multi.isEmpty else { return true }
                let width = max(1,indentation.width)
                let value:String
                if indentation.tabs { value = "\t" }
                else {
                    // Previous tabs already align to a stop. Only the final
                    // segment affects the remainder; count graphemes, not UTF-16.
                    let tab = backing.range(of:"\t",options:[.backwards,.literal],range:span(line.start,p))
                    let start = tab.location == NSNotFound ? line.start : NSMaxRange(tab)
                    let count = backing.substring(with:span(start,p)).count
                    value = String(repeating:" ",count:width-count%width)
                }
                e.cancel()
                replace(span(p,p),with:value)
            case "{","}": go(paragraphBoundary(p,backward:key == "{"))
            case "h":
                let extending = e.mark != nil && r.length > 0
                let start = extending ? NSMaxRange(r) : p
                var at = start
                while at < backing.length && blankRow(row(at:at)) { at = row(at:at).end }
                guard at < backing.length, let block = paragraphObject(at,around:false,count:1) else { return true }
                e.mark = NSMaxRange(block)
                go(extending ? r.location : block.location)
            case "t": transposeWordsEmacs(p)
            case "^": joinPreviousEmacs(p)
            case "b": go(word(p,"b"))
            case "f","d","u","l","c":
                var q = p
                while q < backing.length {
                    let range = span(q,next(q))
                    if backing.rangeOfCharacter(from:.alphanumerics,options:[],range:range).location != NSNotFound { break }
                    q = NSMaxRange(range)
                }
                let begin = q
                while q < backing.length {
                    let range = span(q,next(q))
                    if backing.rangeOfCharacter(from:.alphanumerics,options:[],range:range).location == NSNotFound { break }
                    q = NSMaxRange(range)
                }
                if key == "d" { kill(span(p,q)) }
                else if key == "f" || begin == q { go(q) }
                else { convertCase(key == "u" ? .upper : key == "l" ? .lower : .title,span(begin,q),landing:.end) }
            case "w": kill(r,copyOnly:true)
            case "y": yankRing(rotate:true)
            case "v": pageUp(nil)
            case "<": go(0)
            case ">": go(backing.length)
            default: return false
            }
            return true
        }
        e.cancel()
        return false
    }
}
