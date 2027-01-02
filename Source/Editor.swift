import Cocoa

final class Editor: NSTextView {
    var autoBrackets = false
    var typedPairs:[(open:Int,close:Int)] = []
    var autoSuggest = false
    var pendingCompletion:BlockOperation?
    var suggestions:CompletionList?
    override func resignFirstResponder() -> Bool {
        clearSuggestions()
        return super.resignFirstResponder()
    }
    var showInvisibles = false { didSet { needsDisplay = true } }
    var indentation = Indentation()
    let tape = MacroTape()
    override func doCommand(by selector:Selector) {
        guard tape.recording != nil else { return super.doCommand(by:selector) }
        let name = NSStringFromSelector(selector)
        if tape.fromKeyboard && tape.commandDepth == 0 && MacroTape.commands.contains(name) {
            capture(.command(name))
        }
        tape.commandDepth += 1
        defer { tape.commandDepth -= 1 }
        super.doCommand(by:selector)
    }
    func nativeKey(_ event:NSEvent) {
        if autoBrackets && typeBracket(event) { return }
        if event.characters == ">", event.modifierFlags.intersection([.control,.option,.command]).isEmpty, closeTypedTag() { return }
        guard tape.recording != nil else {
            let revision = (delegate as? Note)?.revision
            super.keyDown(with:event)
            if autoSuggest,revision != (delegate as? Note)?.revision,!hasMarkedText() { suggest(automatic:true) }
            return
        }
        tape.fromKeyboard = true
        defer { tape.fromKeyboard = false; refresh() }
        super.keyDown(with:event)
    }
    var transforming = false
    var columnMode = false
    var multi:[NSRange] = [] { didSet { if multi.isEmpty { columnMode = false } } }
    override func insertText(_ value:Any,replacementRange range:NSRange) {
        if !multi.isEmpty, !hasMarkedText(), range.location == NSNotFound || range == selectedRange() {
            if let string = value as? String { multiEdit(string); return }
            if let rich = value as? NSAttributedString { multiEdit(rich.string); return }
        }
        endMulti()
        if tape.fromKeyboard && tape.commandDepth == 0 {
            if let s = value as? String { capture(.text(s)) }
            else if let rich = value as? NSAttributedString { capture(.text(rich.string)) }
        }
        super.insertText(value,replacementRange:range)
    }
    override func setMarkedText(_ value:Any,selectedRange:NSRange,replacementRange:NSRange) {
        endMulti()
        super.setMarkedText(value,selectedRange:selectedRange,replacementRange:replacementRange)
    }
    override func deleteBackward(_ sender:Any?) {
        if multi.isEmpty { super.deleteBackward(sender) } else { multiEdit("",delete:-1) }
    }
    override func deleteForward(_ sender:Any?) {
        if multi.isEmpty { super.deleteForward(sender) } else { multiEdit("",delete:1) }
    }
    override func paste(_ sender:Any?) {
        if !multi.isEmpty, let value = NSPasteboard.general.string(forType:.string) {
            if columnMode { pasteColumn(value) } else { multiEdit(value) }
            return
        }
        super.paste(sender)
    }
    override func copy(_ sender:Any?) {
        guard !multi.isEmpty else { return super.copy(sender) }
        guard multi.contains(where:{ $0.length > 0 }) else { return }
        let parts = multi.filter { columnMode || $0.length > 0 }.sorted { $0.location < $1.location }.map { backing.substring(with:$0) }
        if !parts.isEmpty {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(parts.joined(separator:ending.text),forType:.string)
        }
    }
    override func cut(_ sender:Any?) {
        guard !multi.isEmpty else { return super.cut(sender) }
        copy(sender)
        multiEdit("")
    }
    var smartHighlight = true
    var occurrences:[NSRange] = [] { didSet { needsDisplay = true } }
    var matches:[NSRange] = [] { didSet { needsDisplay = true } }
    override func drawBackground(in rect:NSRect) {
        super.drawBackground(in:rect)
        drawMatches(rect)
        drawInvisibles(rect)
        drawExtraSelections(in:rect)
    }
    var mode = 0 {
        didSet {
            clearSuggestions()
            tape.cancel()
            endMulti()
            breakUndoCoalescing()
            leaveSelection()
            vim.reset()
            emacs.cancel()
            refresh()
        }
    }
    var ending = Ending.lf
    var refresh: () -> Void = {}
    let vim = VimState()
    let emacs = EmacsState()
    var state: String {
        if !multi.isEmpty { return "Mac ×\(multi.count)" }
        switch mode {
        case 1: return vim.label
        case 2: return emacs.label
        default: return "Mac"
        }
    }

    override func insertNewline(_ sender:Any?) {
        smartReturn()
    }
    override func insertTab(_ sender:Any?) {
        if !multi.isEmpty { multiEdit("",custom:{ self.tabAt($0.location) }); return }
        let r = selectedRange()
        if r.length > 0 { indent(r,reverse:false,preserve:true); return }
        insertText(tabAt(r.location).0,replacementRange:r)
    }
    override func insertBacktab(_ sender:Any?) {
        guard multi.isEmpty else { NSSound.beep(); return }
        indent(selectedRange(),reverse:true,preserve:true)
    }

    override func keyDown(with e:NSEvent) {
        if !hasMarkedText(),suggestionKey(e) { return }
        let mods = e.modifierFlags
        if !multi.isEmpty {
            if e.keyCode == 53 { endMulti(); return }
            // Handle direct printable keys before AppKit starts a single-range conversion.
            if !hasMarkedText(), mods.intersection([.option,.command,.control]).isEmpty,
               let value = e.characters, value.utf8.count == 1, let byte = value.utf8.first,
               (32...126).contains(byte) { multiEdit(value); return }
            if (123...126).contains(e.keyCode) && mods.intersection([.shift,.option,.command,.control]).isEmpty {
                multiMove(e.keyCode); return
            }
        }
        if mods.contains(.command) { return super.keyDown(with:e) }
        if hasMarkedText() { return nativeKey(e) }
        let key = e.charactersIgnoringModifiers ?? ""
        if mode == 2 {
            if emacsKey(key,mods:mods,code:e.keyCode) { return }
            return nativeKey(e)
        }
        guard mode == 1 else { return nativeKey(e) }
        if e.keyCode == 53 {
            capture(.escape)
            leaveSelection()
            vim.reset()
            breakUndoCoalescing()
            refresh()
            return
        }
        if vim.insert { return nativeKey(e) }
        if mods.contains(.control) {
            switch key {
            case "r": undoManager?.redo()
            case "f": pageDown(nil)
            case "b": pageUp(nil)
            default: break
            }
            return
        }
        let arrows: [UInt16:String] = [123:"h",124:"l",125:"j",126:"k"]
        normal(arrows[e.keyCode] ?? key)
    }

    override func mouseDown(with event:NSEvent) {
        clearSuggestions()
        if mode == 0 && event.modifierFlags.contains(.option) && !hasMarkedText() {
            window?.makeFirstResponder(self)
            let head = characterIndexForInsertion(at:convert(event.locationInWindow,from:nil))
            if event.modifierFlags.contains(.shift) {
                selectRectangle(from:selectedRange().location,to:head)
            } else { addClick(head) }
            return
        }
        endMulti()
        if !vim.insert { vim.reset() }
        emacs.cancel()
        super.mouseDown(with:event)
        refresh()
    }

    override func didChangeText() {
        endMulti()
        vim.anchor = nil
        emacs.cancel()
        super.didChangeText()
    }

    @objc func showFind() { matches = []; findAction(1) }
    @objc func replacePanel() { matches = []; findAction(12) }
    func findAction(_ tag:Int) {
        let item = NSMenuItem()
        item.tag = tag
        performFindPanelAction(item)
    }

    var backing: NSMutableString { textStorage!.mutableString }

    struct Row {
        let start:Int, content:Int, end:Int
        var range:NSRange { NSRange(location:start,length:end-start) }
        var body:NSRange { NSRange(location:start,length:content-start) }
    }

    func row(at offset:Int) -> Row {
        var a = 0, b = 0, c = 0
        backing.getLineStart(&a,end:&c,contentsEnd:&b,for:NSRange(location:min(backing.length,max(0,offset)),length:0))
        return Row(start:a,content:b,end:c)
    }

    func next(_ p:Int) -> Int {
        let s = backing
        if p >= s.length { return s.length }
        if s.character(at:p) == 13 && p+1 < s.length && s.character(at:p+1) == 10 { return p+2 }
        return NSMaxRange(s.rangeOfComposedCharacterSequence(at:p))
    }

    func previous(_ p:Int) -> Int {
        if p <= 0 { return 0 }
        let s = backing
        if p >= 2 && s.character(at:p-1) == 10 && s.character(at:p-2) == 13 { return p-2 }
        return s.rangeOfComposedCharacterSequence(at:p-1).location
    }

    func span(_ p:Int,_ q:Int) -> NSRange {
        NSRange(location:min(p,q),length:abs(p-q))
    }

    func cursor(_ offset:Int) {
        let range = NSRange(location:max(0,min(offset,backing.length)),length:0)
        setSelectedRange(range)
        scrollRangeToVisible(range)
    }

    func replace(_ range:NSRange,with value:String,caret:Int? = nil) {
        endMulti()
        guard isEditable, range.location <= backing.length, range.length <= backing.length-range.location else { return }
        breakUndoCoalescing()
        insertText(value,replacementRange:range)
        breakUndoCoalescing()
        cursor(caret ?? range.location+value.utf16.count)
    }

    func leaveSelection() {
        if vim.anchor != nil { cursor(vim.head) }
        if emacs.mark != nil { cursor(emacs.point) }
    }

    func vertical(_ p:Int,by amount:Int) -> Int {
        var line = row(at:p)
        let col = p-line.start
        for _ in 0..<abs(amount) {
            if amount < 0 {
                if line.start == 0 { break }
                line = row(at:previous(line.start))
            } else {
                if line.end == line.content { break }
                line = row(at:line.end)
            }
        }
        let index = min(line.start+col,line.content)
        return index == line.content ? index : backing.rangeOfComposedCharacterSequence(at:index).location
    }
}
extension Editor {
    @objc func jump() { prompt(false) }
    func commandPrompt() { prompt(true) }
    private func prompt(_ vim:Bool) {
        let alert = NSAlert()
        alert.messageText = vim ? ui("Vim · :w   :q   :wq   :行号","Vim · :w   :q   :wq   :line") : ui("跳转到位置","Go to Location")
        let field = NSTextField(frame:NSRect(x:0,y:0,width:280,height:25))
        if vim { field.placeholderString = ":set nu nowrap ai et sw=4 ft=swift" }
        if !vim { field.placeholderString = "42   42:7   +5   -3   #120:8" }
        alert.informativeText = ui("行:列 从 1 开始；#偏移:长度 从 0 开始（UTF-16）。分页时仅限当前区块。","Line:column starts at 1. #offset:length starts at 0 (UTF-16). In paged mode, positions are local to this block.")
        if vim {
            field.placeholderString = self.vim.anchor == nil ? ":%s/old/new/gi" : "s/old/new/g"
            alert.informativeText = self.vim.anchor == nil
                ? ui("替换：:s/旧/新/g（当前行）或 :%s/旧/新/g（全文）","Replace: :s/old/new/g on this line or :%s/old/new/g throughout.")
                : ui("使用 s/旧/新/g 替换选区所在行。","Use s/old/new/g to replace on selected lines.")
        }
        alert.accessoryView = field
        alert.addButton(withTitle:ui("执行","Run"))
        alert.addButton(withTitle:ui("取消","Cancel"))
        alert.window.initialFirstResponder = field
        guard alert.runModal() == .alertFirstButtonReturn,
              let doc = window?.windowController?.document as? Note else { return }
        executePrompt(field.stringValue,vim:vim,doc:doc)
    }

    func executePrompt(_ input:String,vim:Bool,doc:Note) {
        var value = input.trimmingCharacters(in:.whitespacesAndNewlines)
        if vim && value.first == ":" {
            value = String(value.dropFirst()).trimmingCharacters(in:.whitespaces)
        }
        if vim {
            if let match = Substitute.head.firstMatch(in:value,range:NSRange(location:0,length:value.utf16.count)) {
                let visual = self.vim.anchor != nil && match.range(at:1).location == NSNotFound
                substitute(visual ? "'<,'>"+value : value,doc:doc)
                return
            }
            let name = value.prefix(while:{ !$0.isWhitespace })
            if name == "delmarks" || name == "delmarks!" {
                if !self.vim.deleteMarks(value) { NSSound.beep() }
                return
            }
            if name == "set" || name == "setlocal" || name == "se" {
                if !doc.setVimOptions(value.dropFirst(name.count)) { NSSound.beep() }
                return
            }
            if executeLineCommand(value,doc:doc) { return }
            if value.contains("sort") { vimSort(value,doc:doc); return }
            switch value {
            case "Commands": doc.showPalette(nil); return
            case "wa","wall":
                guard !tape.playing else { tape.error = true; return }
                docs.saveAll.saveChangedDocuments(nil)
                return
            case "w": return doc.save(nil)
            case "q": return window?.performClose(nil) ?? ()
            case "wq","x":
                doc.writeQuit()
                return
            case "noh","nohlsearch": doc.clearSearchMarks(nil); return
            case "undo": undoManager?.undo(); return
            case "redo": undoManager?.redo(); return
            case "$": cursor(row(at:backing.length).start); return
            default: break
            }
        }
        if !doc.navigateLocation(value) { NSSound.beep() }
    }
}

extension Note {
    func writeQuit() {
        save(withDelegate:self,didSave:#selector(finishWriteQuit(_:didSave:context:)),contextInfo:nil)
    }
    @objc func finishWriteQuit(_ document:NSDocument,didSave success:Bool,context:UnsafeMutableRawPointer?) {
        guard document === self, success, fileURL != nil, !isDocumentEdited else { return }
        editor?.window?.performClose(nil)
    }
}
