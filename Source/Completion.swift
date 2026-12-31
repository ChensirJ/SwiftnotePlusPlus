import Cocoa

struct Suggestion {
    let word:String
    let detail:String
    let priority:Int
}
struct CompletionRequest {
    let revision:UInt64
    let language:Language
    let prefix:String
    let range:NSRange
    let fragment:String
    let base:Int
    let truncated:Bool

    init?(_ t:Editor,automatic:Bool) {
        guard let doc = t.delegate as? Note, t.isEditable,!t.hasMarkedText(),t.multi.isEmpty,
              t.selectedRange().length == 0,t.mode != 1 || t.vim.insert,
              !t.tape.playing,t.tape.recording == nil else { return nil }
        revision = doc.revision
        language = doc.active
        let text = t.backing, p = t.selectedRange().location
        var allowed = CharacterSet.alphanumerics.union(.nonBaseCharacters)
        allowed.insert(charactersIn:"_")
        if language.markup { allowed.insert(charactersIn:":-") }
        if language == .lisp { allowed.insert(charactersIn:"-*/?!+:") }
        if language == .vim { allowed.insert(charactersIn:":#") }
        if language == .js || language == .java { allowed.insert(charactersIn:"$") }
        // Never append a second suffix when completing in the middle of a name.
        if p < text.length {
            let next = text.rangeOfComposedCharacterSequence(at:p)
            if text.rangeOfCharacter(from:allowed,options:.anchored,range:next).location != NSNotFound { return nil }
        }
        let window = NSRange(location:max(0,p-257),length:min(257,p))
        let stop = text.rangeOfCharacter(from:allowed.inverted,options:.backwards,range:window)
        let start = stop.location == NSNotFound ? window.location : NSMaxRange(stop)
        guard p > start,p-start <= 256 else { return nil }
        range = NSRange(location:start,length:p-start)
        prefix = text.substring(with:range)
        guard (!automatic || prefix.count >= 2),prefix.first?.isNumber != true else { return nil }
        // Snapshot only the nearby text. No mutable TextKit object leaves the main queue.
        base = max(0,p-65536)
        let end = min(text.length,p+65536)
        fragment = text.substring(with:NSRange(location:base,length:end-base))
        truncated = end < text.length
    }
    func valid(_ t:Editor) -> Bool {
        guard let doc = t.delegate as? Note,doc.revision == revision,doc.active == language,
              t.isEditable,!t.hasMarkedText(),t.multi.isEmpty,t.tape.recording == nil,
              !t.tape.playing,t.mode != 1 || t.vim.insert,
              t.selectedRange() == NSRange(location:NSMaxRange(range),length:0) else { return false }
        return t.backing.substring(with:range).utf8.elementsEqual(prefix.utf8)
    }
    func matches() -> [Suggestion] {
        let extra:String
        switch language {
        case .lisp: extra = "*/?!+:-"
        case .vim: extra = ":#"
        case .html,.xml: extra = ":-"
        case .js,.java: extra = "$"
        default: extra = ""
        }
        let chars = #"\p{L}\p{N}\p{M}_"# + extra
        let pattern = "(?<!["+chars+"])"+NSRegularExpression.escapedPattern(for:prefix)+"["+chars+"]{1,255}(?!["+chars+"])"
        guard let regex = try? NSRegularExpression(pattern:pattern,options:.caseInsensitive) else { return [] }
        let s = fragment as NSString
        var found:[String:Suggestion] = [:]
        func add(_ word:String,_ detail:String,_ distance:Int) {
            guard word.utf16.count <= 256,word != prefix else { return }
            let score = distance + (word.hasPrefix(prefix) ? 0 : 200000)
            if let old = found[word], old.priority <= score { return }
            found[word] = Suggestion(word:word,detail:detail,priority:score)
        }
        regex.enumerateMatches(in:fragment,range:NSRange(location:0,length:s.length)) { m,_,_ in
            guard let r = m?.range, base+r.location != range.location,
                  !(base > 0 && r.location == 0),!(truncated && NSMaxRange(r) == s.length) else { return }
            add(s.substring(with:r),ui("文档","Document"),abs(base+r.location-range.location))
        }
        for keyword in language.keywords.split(separator:" ") {
            let word = String(keyword)
            if word.count > prefix.count && word.lowercased().hasPrefix(prefix.lowercased()) {
                add(word,ui("关键字","Keyword"),80000)
            }
        }
        return Array(found.values.sorted {
            $0.priority == $1.priority ? $0.word < $1.word : $0.priority < $1.priority
        }.prefix(64))
    }
}

final class CompletionList:NSView {
    weak var editor:Editor?
    let request:CompletionRequest
    let entries:[Suggestion]
    var index = 0
    let height:CGFloat = 25
    override var isFlipped:Bool { true }
    var top:Int { max(0,index-6) }
    init(_ t:Editor,request:CompletionRequest,entries:[Suggestion]) {
        self.editor = t; self.request = request; self.entries = entries
        super.init(frame:NSRect(x:0,y:0,width:332,height:CGFloat(min(7,entries.count))*25+8))
        wantsLayer = true
        layer?.cornerRadius = 8
        layer?.borderWidth = 1
        layer?.borderColor = NSColor.separatorColor.cgColor
        setAccessibilityElement(true)
        setAccessibilityRole(.list)
        setAccessibilityLabel(ui("代码补全","Code Completion"))
    }
    required init?(coder:NSCoder) { nil }
    func move(_ delta:Int) {
        index = (index+delta+entries.count)%entries.count
        setAccessibilityValue(entries[index].word)
        needsDisplay = true
    }
    override func draw(_ dirtyRect:NSRect) {
        NSColor.controlBackgroundColor.setFill()
        bounds.intersection(dirtyRect).fill()
        for i in top..<min(top+7,entries.count) {
            let row = NSRect(x:4,y:4+height*CGFloat(i-top),width:bounds.width-8,height:height)
            let active = i == index
            if active {
                NSColor.controlAccentColor.setFill()
                NSBezierPath(roundedRect:row,xRadius:5,yRadius:5).fill()
            }
            let style = NSMutableParagraphStyle()
            style.lineBreakMode = .byTruncatingTail
            (entries[i].word as NSString).drawCenteredRow(NSRect(x:14,y:row.minY,width:row.width-82,height:row.height),
                withAttributes:[.font:NSFont.monospacedSystemFont(ofSize:13,weight:.medium),
                                .foregroundColor:active ? NSColor.white:NSColor.labelColor,.paragraphStyle:style])
            (entries[i].detail as NSString).drawCenteredRow(NSRect(x:row.maxX-55,y:row.minY,width:55,height:row.height),
                withAttributes:[.font:NSFont.systemFont(ofSize:11),.foregroundColor:active ? NSColor.white:NSColor.secondaryLabelColor])
        }
    }
    override func mouseDown(with event:NSEvent) {
        let y = convert(event.locationInWindow,from:nil).y-4
        let i = top+Int(y/height)
        guard y >= 0,entries.indices.contains(i) else { return }
        index = i
        editor?.acceptSuggestion()
    }
}

extension Editor {
    static let suggestionQueue = OperationQueue()
    func clearSuggestions() {
        pendingCompletion?.cancel()
        pendingCompletion = nil
        suggestions?.removeFromSuperview()
        suggestions = nil
    }
    @objc func suggestCode(_ sender:Any?) { suggest(automatic:false) }
    func suggest(automatic:Bool,backward:Bool = false) {
        clearSuggestions()
        guard let request = CompletionRequest(self,automatic:automatic) else { return }
        let op = BlockOperation()
        pendingCompletion = op
        op.addExecutionBlock { [weak op,weak self] in
            guard op?.isCancelled == false else { return }
            let items = request.matches()
            DispatchQueue.main.async { [weak self,weak op] in
                guard let self,let op,!op.isCancelled,self.pendingCompletion === op else { return }
                self.pendingCompletion = nil
                guard request.valid(self),self.window?.firstResponder === self else { return }
                if items.isEmpty { if !automatic { NSSound.beep() }; return }
                self.presentSuggestions(request,items,backward:backward)
            }
        }
        DispatchQueue.main.asyncAfter(deadline:.now()+(automatic ? 0.14:0)) { [weak op] in
            if let op,!op.isCancelled { Editor.suggestionQueue.addOperation(op) }
        }
    }
    func presentSuggestions(_ request:CompletionRequest,_ items:[Suggestion],backward:Bool) {
        guard !items.isEmpty, request.valid(self),let window,let root = window.contentView else { return }
        clearSuggestions()
        let list = CompletionList(self,request:request,entries:items)
        let rect = root.convert(window.convertFromScreen(firstRect(forCharacterRange:selectedRange(),actualRange:nil)),from:nil)
        let x = max(2,min(root.bounds.width-list.frame.width-2,rect.minX-14))
        let y = rect.minY-list.frame.height-3
        list.setFrameOrigin(NSPoint(x:x,y:y >= 30 ? y : min(root.bounds.height-list.frame.height,rect.maxY+3)))
        suggestions = list
        root.addSubview(list)
        list.move(backward ? -1:0)
    }
    func acceptSuggestion() {
        guard let list = suggestions else { return }
        clearSuggestions()
        guard list.request.valid(self) else { return }
        let word = list.entries[list.index].word
        replace(list.request.range,with:word)
        undoManager?.setActionName(ui("代码补全","Code Completion"))
    }
    func suggestionKey(_ e:NSEvent) -> Bool {
        let key = e.charactersIgnoringModifiers ?? ""
        if e.modifierFlags.contains(.option) && key == "/" && !e.modifierFlags.contains(.command) {
            suggest(automatic:false); return true
        }
        let ctrl = e.modifierFlags.contains(.control)
        let cycle = mode == 1 && vim.insert && ctrl && (key == "n" || key == "p")
        if pendingCompletion != nil && e.keyCode == 53 { clearSuggestions(); return true }
        if let list = suggestions {
            if e.keyCode == 53 { clearSuggestions(); return true }
            if [36,48,76].contains(e.keyCode) && e.modifierFlags.intersection([.command,.control,.option,.shift]).isEmpty {
                acceptSuggestion(); return true
            }
            if e.keyCode == 125 || e.keyCode == 126 || cycle {
                list.move(e.keyCode == 126 || key == "p" ? -1:1); return true
            }
            clearSuggestions()
        }
        if cycle { suggest(automatic:false,backward:key == "p"); return true }
        return false
    }
}
extension Note {
    @objc func autoSuggest(_ sender:Any?) {
        editor.autoSuggest.toggle()
        editor.clearSuggestions()
    }
}
