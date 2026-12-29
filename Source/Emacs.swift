import Cocoa

final class EmacsState {
    var mark:Int?
    var point = 0
    var chord = false
    var ring:[String] = []
    var ringIndex = 0
    var lastYank:NSRange?
    var chainKill = false
    var label:String { chord ? "Emacs · C-x" : mark == nil ? "Emacs" : "Emacs · MARK" }
    func cancel() {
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
        if !e.chord && ((ctrl && meta && ["f","b","k"," "].contains(key)) || (ctrl && !meta && ["a","b","d","e","f","g","h","k","n","o","p","t","w","y"," ","@"].contains(key)) ||
                         (meta && !ctrl && ["f","b","d","w","y","<",">"].contains(key))) {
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
            if key == ";" { toggleLineComment(nil); return true }
            if code == 51 { kill(span(word(p,"b"),p),backward:true); return true }
            switch key {
            case "b": go(word(p,"b"))
            case "f","d":
                var q = p
                while q < backing.length {
                    let range = span(q,next(q))
                    if backing.rangeOfCharacter(from:.alphanumerics,options:[],range:range).location != NSNotFound { break }
                    q = NSMaxRange(range)
                }
                while q < backing.length {
                    let range = span(q,next(q))
                    if backing.rangeOfCharacter(from:.alphanumerics,options:[],range:range).location == NSNotFound { break }
                    q = NSMaxRange(range)
                }
                if key == "d" { kill(span(p,q)) } else { go(q) }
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
