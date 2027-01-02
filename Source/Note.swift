import Cocoa

@objc(Note) final class Note: NSDocument, NSTextViewDelegate {
    var reader:MarkdownReader?
    var symbolSheet:SymbolSheet?
    var switcher:DocumentSwitcher?
    let folds = Folds()
    var explorer: Explorer?
    let documentID = UUID()
    private(set) var revision:UInt64 = 0
    private(set) var contentVersion:UInt64 = 0
    var bookmarks = Set<Int>()
    weak var modeControl:NSSegmentedControl?
    private var initial = ""
    private let lines = LineMap()
    private(set) var editor: Editor!
    var counting = false
    var sharing: SharedEditor?
    @objc func stopSharing(_ sender: Any?) { sharing?.stop() }
    override func close() { docs.closedFiles.remember(self); reader?.cancel(); reader = nil; folds.cancelScan(); sharing?.stop(); super.close() }
    let gutter = Gutter(frame:NSRect(x:0,y:30,width:68,height:650))
    private let status = NSTextField(labelWithString:"")
    private var task: DispatchWorkItem?
    var language = Language.automatic
    var active: Language { language == .automatic ? Language.detect(fileURL) : language }
    @objc func chooseLanguage(_ item:NSMenuItem) {
        editor.clearSuggestions()
        language = Language.allCases[item.tag]
        update()
        schedule()
    }
    override var fileURL: URL? {
        didSet { if oldValue != fileURL { sharing?.stop() }; if editor != nil { update(); schedule() } }
    }

    private var encoding = Encoding.utf8
    private var ending = Ending.lf
    private(set) var pages:PagedFile?
    var pageBar:PageBar?

    override func read(from url:URL,ofType typeName:String) throws {
        if url.isFileURL, let size = try url.resourceValues(forKeys:[.fileSizeKey]).fileSize,
           size >= PagedFile.threshold {
            let file = try PagedFile(url:url)
            let text = try file.page(0)
            pages = file
            install(text,format:file.encoding)
        } else {
            try super.read(from:url,ofType:typeName)
        }
    }

    override func write(to url:URL,ofType typeName:String) throws {
        guard let pages else { return try super.write(to:url,ofType:typeName) }
        try pages.commit(editor?.string ?? initial)
        try pages.write(to:url)
    }

    override func read(from data:Data, ofType typeName:String) throws {
        let (format,value) = try Encoding.decode(data)
        pages = nil
        install(value,format:format)
    }

    private func install(_ text:String,format:Encoding) {
        contentVersion += 1
        encoding = format
        ending = Ending.detect(text)
        if let editor {
            bookmarks.removeAll()
            editor.vim.marks.removeAll()
            editor.ending = ending
            pages?.catchup = true
            editor.string = text
            pages?.catchup = false
            editor.cursor(0)
            configurePages()
            update()
            schedule()
        } else { initial = text }
    }

    var canDuplicateBuffer:Bool {
        guard !liveMode, !docs.restoringSession, pages == nil, sharing == nil,
              let editor, !editor.hasMarkedText(), editor.window?.attachedSheet == nil else { return false }
        return true
    }

    @objc func duplicateBuffer(_ sender:Any?) {
        guard canDuplicateBuffer else { return }
        do {
            let copy = try makeBufferCopy()
            copy.showWindows()
            copy.editor.scrollRangeToVisible(copy.editor.selectedRange())
        } catch { NSApp.presentError(error) }
    }

    func makeBufferCopy() throws -> Note {
        guard canDuplicateBuffer,
              let copy = try docs.makeUntitledDocument(ofType:"public.plain-text") as? Note
        else { throw CocoaError(.featureUnsupported) }
        // Copy the in-memory buffer, not the last saved bytes or the source URL.
        copy.initial = editor.string
        copy.encoding = encoding
        copy.ending = ending
        copy.language = active
        copy.bookmarks = bookmarks
        docs.addDocument(copy)
        copy.makeWindowControllers()
        copy.switchMode(editor.mode)
        copy.editor.setSelectedRange(editor.selectedRange())
        copy.updateChangeCount(.changeDone)
        return copy
    }

    override func data(ofType typeName:String) throws -> Data {
        // A caller asking for just the visible buffer must never get a
        // truncated "whole document" when in paged mode.
        guard pages == nil else { throw CocoaError(.fileWriteUnsupportedScheme) }
        return try encoding.encode(editor?.string ?? initial)
    }

    @objc func chooseEncoding(_ item:NSMenuItem) { guard pages == nil else { return }; changeEncoding(Encoding.allCases[item.tag]) }
    private func changeEncoding(_ format:Encoding) {
        guard encoding != format else { return }
        let old = encoding
        undoManager?.registerUndo(withTarget:self) { $0.changeEncoding(old) }
        encoding = format
        update()
    }
    @objc func chooseEnding(_ item:NSMenuItem) {
        guard pages == nil else { return }
        let type = Ending.allCases[item.tag]
        let value = editor.string
        let converted = type.convert(value)
        editor.breakUndoCoalescing()
        if converted != value {
            editor.insertText(converted,replacementRange:NSRange(location:0,length:editor.textStorage!.length))
        }
        setEnding(type)
        editor.breakUndoCoalescing()
    }
    private func setEnding(_ type:Ending) {
        guard type != ending else { return }
        let old = ending
        undoManager?.registerUndo(withTarget:self) { $0.setEnding(old) }
        ending = type
        editor.ending = type
        update()
    }
    override func makeWindowControllers() {
        let window = NSWindow(contentRect:NSRect(x:0,y:0,width:990,height:680),styleMask:[.titled,.resizable,.closable,.miniaturizable],backing:.buffered,defer:false)
        if liveMode { window.isRestorable = false }
        window.center()
        window.tabbingIdentifier = "notes"
        window.tabbingMode = .preferred
        installToolbar(window)
        let root = window.contentView!
        gutter.frame.size.height = root.bounds.height-30
        let scroll = NSScrollView(frame:NSRect(x:68,y:30,width:922,height:root.bounds.height-30))
        scroll.autoresizingMask = [.width,.height]
        scroll.hasVerticalScroller = true
        root.addSubview(scroll)
        let size = scroll.contentSize
        let t = Editor(frame:NSRect(origin:.zero,size:size))
        t.minSize = NSSize(width:0,height:size.height)
        t.isHorizontallyResizable = false
        t.textColor = .textColor
        t.backgroundColor = .textBackgroundColor
        t.insertionPointColor = .controlAccentColor
        editor = t
        t.ending = ending
        t.isRichText = false
        t.allowsUndo = true
        t.usesFindBar = true
        t.isAutomaticQuoteSubstitutionEnabled = false
        t.isAutomaticDashSubstitutionEnabled = false
        t.isAutomaticTextReplacementEnabled = false
        t.isAutomaticSpellingCorrectionEnabled = false
        t.font = .monospacedSystemFont(ofSize:15,weight:.regular)
        t.textContainerInset = NSSize(width:20,height:18)
        t.isVerticallyResizable = true
        t.autoresizingMask = .width
        t.maxSize = NSSize(width:CGFloat.greatestFiniteMagnitude,height:CGFloat.greatestFiniteMagnitude)
        t.textContainer?.containerSize = NSSize(width:size.width,height:CGFloat.greatestFiniteMagnitude)
        t.textContainer?.widthTracksTextView = true
        t.layoutManager?.allowsNonContiguousLayout = true
        t.layoutManager?.delegate = folds
        scroll.documentView = t
        gutter.editor = t
        gutter.note = self
        gutter.autoresizingMask = .height
        root.addSubview(gutter)
        status.frame = NSRect(x:16,y:6,width:950,height:18)
        status.autoresizingMask = .width
        status.font = .monospacedSystemFont(ofSize:12,weight:.medium)
        status.textColor = .secondaryLabelColor
        root.addSubview(status)
        addWindowController(NSWindowController(window:window))
        t.string = initial
        t.setSelectedRange(NSRange(location:0,length:0))
        initial = ""
        window.makeFirstResponder(t)
        t.delegate = self
        t.textStorage?.delegate = self
        if !liveMode { EditorDefaults.load().apply(to:self) }
        if !liveMode && reader == nil && active == .markdown && CommandLine.arguments.contains("--markdown-preview") { toggleReader(nil) }
        configurePages()
        t.refresh = { [weak self] in self?.update() }
        scroll.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(self,selector:#selector(scrolled),name:NSView.boundsDidChangeNotification,object:scroll.contentView)
        update()
        schedule()
    }
    @objc func chooseMode(_ item:NSMenuItem) { switchMode(item.tag) }
    func undoManager(for view:NSTextView) -> UndoManager? { undoManager }
    func textDidChange(_ notification:Notification) { update(); schedule() }
    func textViewDidChangeSelection(_ notification:Notification) {
        editor.clearSuggestions()
        revealSelection()
        if let last = editor.multi.last, last != editor.selectedRange() { editor.endMulti() }
        sharing?.changed(text:false)
        refreshOccurrences()
        update()
    }
    func statusMessage(_ message:String) { status.stringValue = message }
    func update() {
        gutter.needsDisplay = true
        let r = editor.selectedRange()
        let pos = position(r.location)
        status.stringValue = editor.tape.status + (sharing == nil ? "" : "MCP ●  ") + "◆  \(editor.state)   │   \(localizedTitle(active.rawValue))   │   \(encoding.rawValue) · \(ending.rawValue)   │   Ln \(pos.0)   Col \(pos.1)   Sel \(r.length)   │   \(editor.textStorage!.length) UTF-16   │   \(editor.textContainer?.widthTracksTextView == true ? ui("自动换行","Wrap") : ui("不换行","No Wrap"))"
    }
    @objc func scrolled() {
        reader?.follow()
        if editor.suggestions != nil { editor.clearSuggestions() }
        schedule()
    }
    @objc func schedule() {
        gutter.needsDisplay = true
        task?.cancel()
        let job = DispatchWorkItem { [weak self] in self?.paint() }
        task = job
        DispatchQueue.main.asyncAfter(deadline:.now()+0.045,execute:job)
    }
    // Temporary colors belong to one layout manager. Keep only the last
    // covered interval, never a copy of the document or a list of tokens.
    private struct PaintedRegion {
        let manager:ObjectIdentifier
        let revision:UInt64
        let language:Language
        let range:NSRange
    }
    private var painted:PaintedRegion?

    func paint() {
        refreshOccurrences()
        guard let lm = editor.layoutManager, let tc = editor.textContainer, let s = editor.textStorage, s.length > 0 else { return }
        let origin = editor.textContainerOrigin
        let rect = editor.visibleRect.offsetBy(dx:-origin.x,dy:-origin.y)
        let glyphs = lm.glyphRange(forBoundingRect:rect,in:tc)
        let visible = lm.characterRange(forGlyphRange:glyphs,actualGlyphRange:nil)
        guard visible.location != NSNotFound, visible.location < s.length else { return }
        let language = active
        let manager = ObjectIdentifier(lm)
        let start = max(0,visible.location-512)
        let end = min(s.length,NSMaxRange(visible)+512,start+65536)
        let r = NSRange(location:start,length:end-start)
        if let old = painted, old.manager == manager, old.revision == revision, old.language == language {
            // Keep 256 units of lexical context when reusing a nearby viewport.
            // An oversize viewport can still reuse the exact same bounded slice.
            if old.range == r || (old.range.location <= max(0,visible.location-256) &&
                NSMaxRange(old.range) >= min(s.length,NSMaxRange(visible)+256)) { return }
        }
        lm.removeTemporaryAttribute(.foregroundColor,forCharacterRange:r)
        painted = PaintedRegion(manager:manager,revision:revision,language:language,range:r)
        guard language != .plain else { return }
        let part = s.mutableString.substring(with:r)
        language.highlight(part) { match,color in
            let span = NSRange(location:start+match.location,length:match.length)
            lm.addTemporaryAttribute(.foregroundColor,value:color,forCharacterRange:span)
        }
    }
}

extension Note: NSTextStorageDelegate {
    func textStorage(_ storage:NSTextStorage, didProcessEditing mask:NSTextStorageEditActions,
                     range:NSRange, changeInLength delta:Int) {
        if mask.contains(.editedAttributes) || mask.contains(.editedCharacters) { painted = nil }
        if mask.contains(.editedCharacters) {
            folds.cancelScan()
            if !folds.spans.isEmpty {
                folds.spans = []
                storage.edited(.editedAttributes,range:NSRange(location:0,length:storage.length),changeInLength:0)
            }
            editor.clearSuggestions()
            editor.adjustTypedPairs(range,delta:delta)
            revision += 1
            reader?.schedule()
            if pages?.catchup != true { contentVersion += 1 }
            if !editor.multi.isEmpty { editor.multi = [] }
            pages?.modified()
            if !editor.matches.isEmpty { editor.matches = [] }
            if !editor.occurrences.isEmpty { editor.occurrences = [] }
            editor.vim.moveMarks(storage.mutableString,edited:range,delta:delta)
            adjustBookmarks(storage.mutableString,range,delta)
            sharing?.changed(text:true)
            lines.edited(storage.mutableString, range:range, delta:delta)
        }
    }
    func offset(line:Int) -> Int? { lines.offset(editor.textStorage!.mutableString,line:line) }
    func position(_ offset:Int) -> (Int,Int) { lines.position(editor.textStorage!.mutableString,at:offset) }
}

extension Note {
    override func validateMenuItem(_ item:NSMenuItem) -> Bool {
        guard let editor else { return super.validateMenuItem(item) }
        let enabled:Bool
        switch item.action {
        case #selector(duplicateBuffer(_:)): return canDuplicateBuffer
        case #selector(copyFileLocation(_:)): return canCopyLocation(item)
        case #selector(revealFile(_:)): return localFile != nil
        case #selector(cutMarkedRows(_:)), #selector(pasteMarkedRows(_:)): return canEditMarkedRows
        case #selector(convertSelection(_:)): return canConvertSelection
        case #selector(toggleMarkdownTasks(_:)): return (active == .markdown || reader != nil) && pages == nil && editor.isEditable && editor.backing.length <= 262144
        case #selector(toggleReaderFollow(_:)):
            item.state = reader?.followsSource == true ? .on : .off
            return reader != nil
        case #selector(toggleReader(_:)): enabled = reader != nil
        case #selector(printMarkdown(_:)): return reader?.printable == true
        case #selector(printText(_:)):
            if item.tag == 1 { return editor.selectedRange().length > 0 && editor.multi.isEmpty }
            item.title = pages == nil ? ui("打印…","Print…") : ui("打印当前区块…","Print Current Page Block…")
            return editor.backing.length > 0
        case #selector(autoSuggest(_:)): enabled = editor.autoSuggest
        case #selector(toggleBrackets(_:)): enabled = editor.autoBrackets
        case #selector(toggleIndent(_:)): enabled = editor.indentation.enabled
        case #selector(chooseIndent(_:)): enabled = item.tag == (editor.indentation.tabs ? 0 : editor.indentation.width)
        case #selector(chooseMode(_:)): enabled = editor.mode == item.tag
        case #selector(chooseLanguage(_:)): enabled = Language.allCases[item.tag] == language
        case #selector(chooseEnding(_:)): if pages != nil { return false }; enabled = Ending.allCases[item.tag] == ending
        case #selector(chooseEncoding(_:)): if pages != nil { return false }; enabled = Encoding.allCases[item.tag] == encoding
        case #selector(toggleWrap(_:)): enabled = editor.textContainer?.widthTracksTextView == true
        case #selector(toggleSmartHighlight(_:)): enabled = editor.smartHighlight
        case #selector(toggleInvisibles(_:)): enabled = editor.showInvisibles
        case #selector(toggleNumbers(_:)): enabled = !gutter.isHidden
        case #selector(changePage(_:)), #selector(promptPage(_:)): return pages != nil
        case #selector(stopSharing(_:)): return sharing != nil
        default: return super.validateMenuItem(item)
        }
        item.state = enabled ? .on : .off
        return true
    }
}
