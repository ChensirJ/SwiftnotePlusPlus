import Cocoa

struct Indentation:Codable {
    var enabled = true
    var width = 4
    var tabs = false
    var unit:String { tabs ? "\t" : String(repeating:" ",count:width) }
}

extension Note {
    @objc func toggleIndent(_ sender:Any?) { editor.indentation.enabled.toggle(); update() }
    @objc func chooseIndent(_ sender:NSMenuItem) {
        guard [0,2,4,8].contains(sender.tag) else { return }
        editor.indentation.tabs = sender.tag == 0
        if sender.tag != 0 { editor.indentation.width = sender.tag }
        gutter.needsDisplay = true
        update()
    }
}

extension Editor {
    func leading(_ line:Row,to limit:Int) -> String {
        var i = line.start
        while i < min(line.content,limit,line.start+4096) {
            let c = backing.character(at:i)
            if c != 32 && c != 9 { break }
            i += 1
        }
        return backing.substring(with:span(line.start,i))
    }

    func indentationAt(_ p:Int,split:Bool) -> (String,Int) {
        let nl = ending.text
        guard indentation.enabled else { return (nl,nl.utf16.count) }
        let line = row(at:p)
        let prefix = leading(line,to:p)
        var i = p
        while i > line.start && p-i < 4096 {
            let c = backing.character(at:i-1)
            if c != 32 && c != 9 { break }
            i -= 1
        }
        let language = (delegate as? Note)?.active ?? .common
        let before = i > line.start ? backing.character(at:i-1) : 0
        let close:UInt16
        switch before {
        case 40: close = 41
        case 91: close = 93
        case 123: close = 125
        default: close = 0
        }
        let extra = language != .plain && (close != 0 || (language == .python && before == 58))
        let middle = nl + prefix + (extra ? indentation.unit : "")
        if split, extra, close != 0, p < line.content, backing.character(at:p) == close {
            return (middle + nl + prefix,middle.utf16.count)
        }
        return (middle,middle.utf16.count)
    }

    func tabAt(_ p:Int) -> (String,Int) {
        if indentation.tabs { return ("\t",1) }
        let width = indentation.width
        let line = row(at:p)
        var column = 0
        if p-line.start <= 8192 {
            for c in backing.substring(with:span(line.start,p)) {
                column += c == "\t" ? width-column%width : 1
            }
        } else { column = p-line.start }
        let count = width-column%width
        return (String(repeating:" ",count:count),count)
    }

    func smartReturn() {
        if !multi.isEmpty {
            multiEdit("",custom:{ self.indentationAt($0.location,split:$0.length == 0) })
            return
        }
        let r = selectedRange()
        if r.length == 0, (delegate as? Note)?.active == .markdown {
            let line = row(at:r.location)
            if r.location == line.content && continueList(line,exitEmpty:true) { return }
        }
        let (text,offset) = indentationAt(r.location,split:r.length == 0)
        insertText(text,replacementRange:r)
        if offset != text.utf16.count { cursor(r.location+offset) }
    }

    func openVimLine(_ line:Row,below:Bool) {
        if below && continueList(line,exitEmpty:false) { vim.insert = true; return }
        let at = below ? line.content : line.start
        let prefix = indentation.enabled ? leading(line,to:line.content) : ""
        let value = below ? indentationAt(at,split:false).0 : prefix+ending.text
        replace(span(at,at),with:value,caret:at+(below ? value.utf16.count : prefix.utf16.count))
        vim.insert = true
    }
}
