import Cocoa

struct CodeSymbol:Codable {
    let name:String
    let kind:String
    let line:Int
    let column:Int
    let offset:Int
    let length:Int
    var range:NSRange { NSRange(location:offset,length:length) }
}

enum SymbolIndex {
    // Keep declaration patterns anchored. No arbitrary user regex on the UI thread.
    static func pattern(_ language:Language) -> String {
        switch language {
        case .vim: return #"(?i):?\h*(?:(?:export|abstract|static|public|final)\h+){0,4}(fu(?:n(?:c(?:t(?:i(?:o(?:n)?)?)?)?)?)?|def|command|class|interface|enum)!?\h+(?:-\S+\h+)*([\w:#.<>]+)"#
        case .lisp: return #"\((defun|defsubst|defmacro|defvar|defvar-local|defconst|defcustom|defgroup|defface|defalias|defclass|defgeneric|defmethod|cl-defun|cl-defsubst|cl-defmacro|cl-defgeneric|cl-defmethod|cl-defstruct|define-minor-mode|define-derived-mode|define-globalized-minor-mode|define-global-minor-mode|define-error|define-widget|define-skeleton|define-inline|define-obsolete-function-alias|define-obsolete-variable-alias)(?:(?<=cl-defstruct)\h+\(\h*|\h+)(?:#?')?([^\s()'";]+)"#
        case .rust: return #"(?:pub(?:\([^)\r\n]*\))?\h+)?(?:(?:async|unsafe|const)\h+){0,3}(fn|struct|trait|type|enum|mod|union|static|const)\h+((?:r#)?\w+)"#
        case .go: return #"(func|type|const|var)\h+(?:\([^)\r\n]*\)\h+)?(\w+)"#
        case .java: return #"(?:(?:public|protected|private|abstract|static|final|sealed|strictfp|native|synchronized|default)\h+){0,8}(?:(class|interface|enum|record)\h+([\w$]+)|(?!(?:return|throw|new|if|while|switch|for|catch)\b)[\w.$]+(?:<[^;{}\r\n]+>)?(?:\[\])*\h+()([\w$]+)\h*\()"#
        case .kotlin: return #"(?:(?:public|protected|private|internal|abstract|open|override|final|sealed|data|enum|annotation|inline|suspend|operator|infix|tailrec)\h+){0,8}(fun|class|interface|object|typealias)\h+(?:<[^>\r\n]+>\h+)?(?:\w+\.)*([\w]+)"#
        case .lua: return #"(?:local\h+)?(function)\h+([\w.:]+)"#
        case .ruby: return #"(def|class|module)\h+((?:self\.)?[\w:]+[?!=]?)"#
        case .python: return #"(?:async\h+)?(class|def)\h+([\w]+)"#
        case .js: return #"(?:export\h+)?(?:default\h+)?(?:declare\h+)?(?:async\h+)?(function\*?|class|interface|type|enum|namespace|const|let)\h+([\w$]+)"#
        case .shell: return #"(function)\h+([\w.-]+)|^\h*()([\w.-]+)\h*\(\h*\)\h*\{"#
        case .sql: return #"(?i)create\h+(?:or\h+replace\h+)?(table|function|view|procedure|index|trigger)\h+(?:if\h+not\h+exists\h+)?([\w.]+)"#
        case .c: return #"(class|struct|enum|namespace|union)\h+([\w:]+)|^\h*(?!(?:if|while|for|switch|return)\b)(?:[\w:<>*&]+\h+){1,8}()[*&]*([\w:~]+)\h*\([^;{}\r\n]*\)\h*(?:const\h*)?(?:\{|$)"#
        case .swift: return #"(?:@[\w.]+\h+)*(?:(?:public|open|private|internal|fileprivate|final|static|mutating|override|nonisolated|indirect|required|convenience|distributed|class(?=\h+func))\h+)*(func|actor|class|enum|protocol|struct|extension|typealias)\h+([\w.]+)"#
        default: return #"(?:(?:public|private|export|final|static|async|mutating)\h+)*(func|function|def|actor|class|enum|protocol|struct|interface|extension|typealias)\h+([\w.]+)"#
        }
    }
    // Share immutable expressions between the native symbol sheet and MCP.
    // Only fixed Language cases can occupy this cache.
    private static let lock = NSLock()
    private static var expressions:[Language:NSRegularExpression] = [:]
    private static func expression(_ language:Language) -> NSRegularExpression? {
        lock.withLock {
            if let cached = expressions[language] { return cached }
            let compiled = try? NSRegularExpression(pattern:"^\\h*"+pattern(language),options:[.anchorsMatchLines])
            expressions[language] = compiled
            return compiled
        }
    }

    static func scan(_ text:NSString,language:Language,query:String = "",start:Int = 1,limit:Int = 10000,map:LineMap = LineMap()) -> [CodeSymbol] {
        if language == .markdown { return MarkdownIndex.symbols(text,query:query,start:start,limit:limit) }
        if language.markup {
            var result:[CodeSymbol] = []
            var previous = 0
            Markup.scan(text) { tag in
                guard !tag.closing, tag.name.length <= 512,
                      ![33,63].contains(text.character(at:tag.name.location)) else { return true }
                let name = text.substring(with:tag.name)
                guard query.isEmpty || name.localizedCaseInsensitiveContains(query) else { return true }
                let (line,col) = map.position(text,at:tag.name.location)
                // MCP pagination resumes by line, so emit one match per line.
                guard line >= start, line != previous else { return true }
                previous = line
                result.append(CodeSymbol(name:name,kind:"tag",line:line,column:col,offset:tag.name.location,length:tag.name.length))
                return result.count < limit
            }
            return result
        }
        guard let begin = map.offset(text,line:start),
              let regex = expression(language) else { return [] }
        let source = text as String
        var result:[CodeSymbol] = []
        regex.enumerateMatches(in:source,range:NSRange(location:begin,length:text.length-begin)) { match,_,stop in
            guard let m = match else { return }
            let index = m.range(at:1).location == NSNotFound ? 3 : 1
            let r = m.range(at:index+1)
            guard r.length <= 512 else { return }
            let name = text.substring(with:r)
            guard query.isEmpty || name.localizedCaseInsensitiveContains(query) else { return }
            let (line,col) = map.position(text,at:r.location)
            let kind = text.substring(with:m.range(at:index))
            result.append(CodeSymbol(name:name,kind:kind.isEmpty ? "function":kind,line:line,column:col,offset:r.location,length:r.length))
            if result.count >= limit { stop.pointee = true }
        }
        return result
    }
}

extension Note {
    @objc func showSymbols(_ sender:Any?) {
        guard let parent = editor.window, symbolSheet == nil else { return }
        let sheet = SymbolSheet(self)
        symbolSheet = sheet
        parent.beginSheet(sheet.panel) { [weak self] _ in self?.symbolSheet = nil }
        sheet.panel.makeFirstResponder(sheet.search)
        sheet.load()
    }
}

final class SymbolSheet:NSObject,NSTableViewDataSource,NSTableViewDelegate,NSSearchFieldDelegate {
    weak var note:Note?
    let panel = NSPanel(contentRect:NSRect(x:0,y:0,width:540,height:408),styleMask:[.titled],backing:.buffered,defer:false)
    let search = NSSearchField(frame:NSRect(x:16,y:360,width:508,height:30))
    let table = NSTableView(frame:NSRect(x:0,y:0,width:508,height:280))
    let info = NSTextField(labelWithString:ui("正在读取符号…","Reading symbols…"))
    let revision:UInt64
    var entries:[CodeSymbol] = []
    var hits:[CodeSymbol] = []
    var ready = false
    init(_ d:Note) {
        note = d
        revision = d.revision
        super.init()
        panel.title = ui("前往符号","Go to Symbol")
        let view = panel.contentView!
        search.placeholderString = ui("过滤函数、类型和其他声明","Filter functions, types and declarations")
        search.delegate = self
        view.addSubview(search)
        let scroll = NSScrollView(frame:NSRect(x:16,y:56,width:508,height:294))
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder
        table.headerView = nil
        table.rowHeight = 26
        table.style = .plain
        for (name,width) in [(ui("类型","Kind"),100),(ui("名称","Name"),314),(ui("行","Line"),70)] {
            let col = NSTableColumn(identifier:.init(name))
            col.width = CGFloat(width)
            table.addTableColumn(col)
        }
        table.dataSource = self; table.delegate = self
        table.target = self; table.doubleAction = #selector(jump)
        scroll.documentView = table
        view.addSubview(scroll)
        info.frame = NSRect(x:18,y:17,width:315,height:20)
        info.textColor = .secondaryLabelColor
        view.addSubview(info)
        for (title,action,x,key) in [(ui("取消","Cancel"),#selector(cancel),330,"\u{1b}"),(ui("前往","Go"),#selector(jump),430,"\r")] {
            let b = NSButton(title:title,target:self,action:action)
            b.frame = NSRect(x:x,y:10,width:96,height:32)
            b.keyEquivalent = key
            view.addSubview(b)
        }
    }
    func load() {
        guard let note else { return }
        let text = note.editor.string, lang = note.active
        DispatchQueue.global(qos:.userInitiated).async { [weak self] in
            let found = SymbolIndex.scan(text as NSString,language:lang)
            DispatchQueue.main.async { [weak self] in
                self?.entries = found
                self?.ready = true
                self?.filter()
            }
        }
    }
    func filter() {
        let q = search.stringValue
        hits = q.isEmpty ? entries : entries.filter { $0.name.localizedCaseInsensitiveContains(q) }
        table.reloadData()
        if !hits.isEmpty { table.selectRowIndexes(IndexSet(integer:0),byExtendingSelection:false); table.scrollRowToVisible(0) }
        if ready {
            info.stringValue = (note?.pages == nil ? ui("文档","Document") : ui("当前区块","Current Page")) + ui(" · \(hits.count) / \(entries.count) 个符号"," · \(hits.count) / \(entries.count) symbols") + (entries.count == 10000 ? ui("（已达上限）"," (limit reached)"):"")
        }
    }
    func controlTextDidChange(_ obj:Notification) { filter() }
    func control(_ control:NSControl,textView:NSTextView,doCommandBy cmd:Selector) -> Bool {
        switch cmd {
        case #selector(NSResponder.insertNewline(_:)): jump()
        case #selector(NSResponder.cancelOperation(_:)): cancel()
        case #selector(NSResponder.moveDown(_:)),#selector(NSResponder.moveUp(_:)):
            guard !hits.isEmpty else { return true }
            let i = max(0,min(hits.count-1,table.selectedRow+(cmd == #selector(NSResponder.moveUp(_:)) ? -1:1)))
            table.selectRowIndexes(IndexSet(integer:i),byExtendingSelection:false)
            table.scrollRowToVisible(i)
        default: return false
        }
        return true
    }
    func numberOfRows(in tableView:NSTableView) -> Int { hits.count }
    func tableView(_ tableView:NSTableView,viewFor column:NSTableColumn?,row:Int) -> NSView? {
        guard let id = column?.identifier,hits.indices.contains(row) else { return nil }
        let cell = table.centeredCell(id)
        guard let field = cell.textField else { return nil }
        field.lineBreakMode = .byTruncatingMiddle
        let item = hits[row]
        field.stringValue = id.rawValue == ui("类型","Kind") ? item.kind : id.rawValue == ui("名称","Name") ? item.name : "L\(item.line)"
        field.textColor = id.rawValue == ui("名称","Name") ? .labelColor:.secondaryLabelColor
        field.font = .monospacedSystemFont(ofSize:13,weight:id.rawValue == ui("名称","Name") ? .medium:.regular)
        return cell
    }
    @objc func cancel() { panel.sheetParent?.endSheet(panel) }
    @objc func jump() {
        guard let note, hits.indices.contains(table.selectedRow) else { return }
        guard note.revision == revision else { info.stringValue = ui("文档已更改，请重新打开符号列表","Document changed. Reopen the symbol list."); return }
        let target = hits[table.selectedRow].range
        cancel()
        let t = note.editor!
        t.endMulti(); t.emacs.cancel(); t.vim.reset()
        t.setSelectedRange(target)
        t.scrollRangeToVisible(target)
        t.window?.makeFirstResponder(t)
        note.update()
    }
}
