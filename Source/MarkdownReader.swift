import Cocoa

extension Note {
    @objc func toggleReader(_ sender:Any?) {
        if let reader {
            reader.cancel()
            self.reader = nil
        } else {
            reader = MarkdownReader(self)
            reader?.schedule()
        }
        editor.window?.makeFirstResponder(editor)
        schedule()
    }
}

final class MarkdownReader:NSObject {
    weak var note:Note?
    let pane = NSScrollView()
    let text = ReaderText()
    var followsSource = true
    private(set) var map = ReaderMap()
    private var ticket:DispatchWorkItem?
    private let worker = OperationQueue()
    private var generation = 0
    private var rendered:Int?
    var printable:Bool {
        rendered == generation && note?.pages == nil && (text.textStorage?.length ?? 0) > 0
    }
    init(_ note:Note) {
        self.note = note
        super.init()
        worker.maxConcurrentOperationCount = 1
        guard let window = note.editor.window, let root = window.contentView else { return }
        pane.borderType = .lineBorder
        pane.hasVerticalScroller = true
        _ = text.layoutManager
        text.reader = self
        text.isEditable = false
        text.isSelectable = true
        text.isRichText = true
        text.isVerticallyResizable = true
        text.isHorizontallyResizable = false
        text.autoresizingMask = .width
        text.textContainerInset = NSSize(width:23,height:20)
        text.textContainer?.widthTracksTextView = true
        text.backgroundColor = .controlBackgroundColor
        text.setAccessibilityLabel(ui("Markdown 预览","Markdown Preview"))
        pane.documentView = text
        root.addSubview(pane)
        NotificationCenter.default.addObserver(self,selector:#selector(layoutPane),name:NSWindow.didResizeNotification,object:window)
        layoutPane()
    }
    @objc func layoutPane() {
        guard let left = note?.editor.enclosingScrollView, let root = left.superview else { return }
        let frame = left.frame
        let width = max(0,root.bounds.width-frame.minX)
        let half = floor(width/2)
        left.frame.size.width = half
        pane.frame = NSRect(x:frame.minX+half,y:frame.minY,width:width-half,height:frame.height)
        text.minSize = NSSize(width:0,height:pane.contentSize.height)
        text.maxSize = NSSize(width:CGFloat.greatestFiniteMagnitude,height:CGFloat.greatestFiniteMagnitude)
        text.setFrameSize(NSSize(width:pane.contentSize.width,height:max(text.frame.height,pane.contentSize.height)))
    }
    func cancel() {
        generation += 1
        ticket?.cancel()
        worker.cancelAllOperations()
        NotificationCenter.default.removeObserver(self)
        pane.removeFromSuperview()
        if let left = note?.editor.enclosingScrollView, let root = left.superview {
            left.frame.size.width = max(0,root.bounds.width-left.frame.minX)
        }
    }
    func schedule() {
        generation += 1
        let id = generation
        ticket?.cancel()
        worker.cancelAllOperations()
        let job = DispatchWorkItem { [weak self] in
            guard let self, let note = self.note, self.generation == id else { return }
            guard note.pages == nil, note.editor.backing.length <= 262144 else {
                self.text.panels = PanelIndex()
                self.text.buttons.removeAll()
                self.text.string = ui("预览仅适用于不超过 262,144 个 UTF-16 单元的非分页文档。","Preview requires a non-paged document of up to 262,144 UTF-16 units.")
                return
            }
            let snapshot = note.editor.backing.substring(from:0)
            let operation = BlockOperation()
            operation.addExecutionBlock { [weak self,weak operation] in
                guard let operation, !operation.isCancelled else { return }
                var positions = ReaderMap()
                let result = MarkdownReader.render(snapshot,cancelled:{ operation.isCancelled }) { positions.add($0,$1) }
                guard !operation.isCancelled else { return }
                let panels = PanelIndex(result)
                guard !operation.isCancelled else { return }
                let anchors = positions
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.generation == id else { return }
                    let top = self.pane.contentView.bounds.origin
                    self.text.buttons.removeAll()
                    self.text.copied = nil
                    self.text.textStorage?.setAttributedString(result)
                    self.text.panels = panels
                    self.map = anchors
                    self.rendered = id
                    self.text.sizeToFit()
                    self.pane.contentView.scroll(to:top)
                    self.pane.reflectScrolledClipView(self.pane.contentView)
                    self.follow()
                }
            }
            self.worker.addOperation(operation)
        }
        ticket = job
        DispatchQueue.main.asyncAfter(deadline:.now()+0.16,execute:job)
    }

    static func render(_ source:String,cancelled:()->Bool = { false },anchor:(Int,Int)->Void = {_,_ in}) -> NSAttributedString {
        let out = NSMutableAttributedString(string:"")
        let raw = source as NSString
        let mono = NSFont.monospacedSystemFont(ofSize:13,weight:.regular)
        func inline(_ value:String,_ style:NSParagraphStyle,size:CGFloat = 15,strong:Bool = false,code:Bool = false,quote:Bool = false) {
            func append(_ string:String,_ intent:InlinePresentationIntent = [],link:Bool = false) {
                let fixed = code || intent.contains(.code)
                var font = fixed ? mono : NSFont.systemFont(ofSize:size,weight:strong || intent.contains(.stronglyEmphasized) ? .bold : .regular)
                if intent.contains(.emphasized) { font = NSFont(descriptor:font.fontDescriptor.withSymbolicTraits(.italic),size:size) ?? font }
                let color:NSColor = code ? .labelColor : fixed ? ReaderInk.violet : link ? ReaderInk.title : .labelColor
                var attrs:[NSAttributedString.Key:Any] = [.font:font,.foregroundColor:color,.paragraphStyle:style]
                if fixed && !code { attrs[.mdChip] = true }
                if link { attrs[.underlineStyle] = 1 }
                if intent.contains(.strikethrough) { attrs[.strikethroughStyle] = 1 }
                out.append(NSAttributedString(string:string,attributes:attrs))
            }
            if !code, value.rangeOfCharacter(from:CharacterSet(charactersIn:"*_~[\u{60}")) != nil,
               let parsed = try? AttributedString(markdown:value,options:.init(interpretedSyntax:.inlineOnlyPreservingWhitespace)) {
                for run in parsed.runs {
                    append(String(parsed[run.range].characters),run.inlinePresentationIntent ?? [],link:run.link != nil)
                }
            } else { append(value) }
            append("\n")
        }
        var fence:String?
        var blockStart = 0
        var lastCode = 0
        func finishCode() {
            guard let label = fence, out.length > blockStart else { return }
            let r = NSRange(location:blockStart,length:out.length-blockStart)
            out.addAttribute(.mdPanel,value:String(blockStart)+":"+label,range:r)
            let style = (out.attribute(.paragraphStyle,at:lastCode,effectiveRange:nil) as! NSParagraphStyle).mutableCopy() as! NSMutableParagraphStyle
            style.paragraphSpacing = 20
            out.addAttribute(.paragraphStyle,value:style,range:NSRange(location:lastCode,length:out.length-lastCode))
            let ext = ["python":"py","javascript":"js","typescript":"ts","rust":"rs","shell":"sh","bash":"sh","kotlin":"kt","ruby":"rb","elisp":"el"][label] ?? label
            let language = Language.detect(URL(fileURLWithPath:"example."+ext))
            guard r.length < 65536, language != .markdown && language != .common && !language.markup else { return }
            language.highlight(out.mutableString.substring(with:r)) { token,color in
                out.addAttribute(.foregroundColor,value:ReaderInk.token(color),range:NSRange(location:r.location+token.location,length:token.length))
            }
        }
        var alertTag:String?
        func normal(_ range:NSRange,_ kind:MarkdownIndex.Kind) {
            var value = raw.substring(with:range)
            if !value.hasPrefix(">") { alertTag = nil }
            var alertTitle:MarkdownAlert?
            var size:CGFloat = 15
            var strong = false, code = false, quote = false
            let style = NSMutableParagraphStyle()
            style.paragraphSpacing = 5
            style.lineSpacing = 3
            switch kind {
            case .fence:
                if fence != nil { finishCode(); fence = nil }
                else {
                    let name = value.drop(while:{ $0 == " " || $0 == "~" || $0 == "\u{60}" }).prefix(16).prefix(while:{ $0.isLetter || $0.isNumber || $0 == "+" || $0 == "#" })
                    fence = name.isEmpty ? "code" : String(name).lowercased()
                    blockStart = out.length
                }
                return
            case .underline: return
            case .heading(let level,let name):
                size = CGFloat([27,22,19,17,16,15][level-1])
                strong = true
                style.paragraphSpacingBefore = out.length == 0 ? 0 : 9
                style.paragraphSpacing = 8
                if level == 2 { size = 20 }
                value = raw.substring(with:name)
            case .code:
                code = true
                lastCode = out.length
                style.paragraphSpacingBefore = lastCode == blockStart ? 47 : 0
                style.firstLineHeadIndent = 15
                style.headIndent = 15
                style.tailIndent = -15
                style.paragraphSpacing = 0
                style.lineSpacing = 4
            case .body:
                if ["---","***","___"].contains(value) {
                    anchor(range.location,out.length)
                    out.append(NSAttributedString(string:"━━━━━━━━━━━━━━━━━━━━\n",attributes:[.foregroundColor:NSColor.separatorColor,.font:NSFont.systemFont(ofSize:10),.paragraphStyle:style]))
                    return
                }
                if value.isEmpty { size = 5; style.paragraphSpacing = 1; style.lineSpacing = 0 }
                else if value.hasPrefix("> ") || value == ">" || value.hasPrefix(">[!") {
                    quote = true
                    value = String(value.dropFirst(value.hasPrefix("> ") ? 2 : 1))
                    if let kind = MarkdownAlert.marker(value) {
                        alertTag = "alert:"+String(range.location)+":"+kind.rawValue
                        alertTitle = kind
                        value = kind.title
                        strong = true
                        size = 14
                    }
                    style.firstLineHeadIndent = 16
                    style.headIndent = 16
                    style.tailIndent = -12
                    style.paragraphSpacingBefore = alertTag != nil && alertTitle == nil ? 0 : 9
                    style.paragraphSpacing = alertTag == nil ? 11 : 5
                }
                else if let item = MarkdownList(value as NSString) {
                    let depth = min(8,item.indent.reduce(0) { $0 + ($1 == "\t" ? 4 : 1) })
                    style.firstLineHeadIndent = CGFloat(depth*7)
                    style.headIndent = style.firstLineHeadIndent + 20
                    let box = item.mark == nil ? "" : (item.checked ? "☑  " : "☐  ")
                    let label = item.number != nil ? item.bullet+"  " : (item.mark == nil ? "•  " : "")
                    value = box + label + (value as NSString).substring(from:item.length)
                }
            }
            anchor(range.location,out.length)
            let start = out.length
            inline(value,style,size:size,strong:strong,code:code,quote:quote)
            if quote {
                let panel = NSRange(location:start,length:out.length-start)
                out.addAttribute(.mdPanel,value:alertTag ?? "quote",range:panel)
                if let kind = alertTitle { out.addAttribute(.foregroundColor,value:kind.color,range:panel) }
            }
            if value.hasPrefix("☑") || value.hasPrefix("☐") || value.hasPrefix("•") {
                let color:NSColor = value.hasPrefix("☑") ? .systemGreen : .systemTeal
                out.addAttributes([.foregroundColor:color,.font:NSFont.systemFont(ofSize:16,weight:.semibold)],range:NSRange(location:start,length:1))
            }
        }
        var pending:(NSRange,[String])?
        var grid:MarkdownTable?
        var budget = 2048
        func emit(_ fields:[String],_ table:inout MarkdownTable) {
            for (index,field) in fields.enumerated() {
                inline(field,table.style(index),size:14,strong:table.row == 0)
            }
            table.row += 1
            budget -= fields.count
        }
        MarkdownIndex.scan(raw) { _,range,kind in
            guard !cancelled() else { return false }
            if case .body = kind, budget >= 16, range.length > 0, raw.character(at:range.location) != 62, let fields = MarkdownTable.fields(raw.substring(with:range)) {
                alertTag = nil
                if var table = grid, table.align.count == fields.count {
                    anchor(range.location,out.length)
                    emit(fields,&table)
                    grid = table
                    return true
                }
                grid = nil
                if let (r,header) = pending {
                    if header.count == fields.count, let alignment = MarkdownTable.alignment(fields) {
                        var table = MarkdownTable(alignment)
                        anchor(r.location,out.length)
                        emit(header,&table)
                        grid = table
                        pending = nil
                        return true
                    }
                    normal(r,.body)
                }
                pending = (range,fields)
            } else {
                if let (r,_) = pending { normal(r,.body); pending = nil }
                grid = nil
                normal(range,kind)
            }
            return true
        }
        guard !cancelled() else { return NSAttributedString(string:"") }
        if let (r,_) = pending { normal(r,.body) }
        finishCode()
        return out
    }
}
