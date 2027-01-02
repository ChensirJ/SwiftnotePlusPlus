import Cocoa

extension Note {
    var searchTitle:String { pages.map { displayName + ui(" · 区块 "," · Page ") + String($0.current+1) } ?? displayName }
    func searchSource(_ selection:NSRange? = nil) -> SearchSource {
        SearchSource(editor.string,title:searchTitle,url:fileURL,identity:documentID,revision:revision,range:selection)
    }

    @discardableResult
    func applySearch(_ output:SearchOutput,to input:SearchSource) -> Bool {
        guard input.identity == documentID, revision == input.revision, !windowControllers.isEmpty,
              editor.isEditable, !editor.hasMarkedText(), output.total > 0,
              let value = output.change, NSMaxRange(input.range) <= editor.backing.length else { return false }
        editor.replace(input.range,with:value,caret:input.range.location)
        editor.undoManager?.setActionName(ui("全部替换","Replace All"))
        return true
    }

    @objc func advancedFind(_ item:NSMenuItem) { FindPanel.shared.present(self,scope:item.tag) }
    @objc func openAdvanced() { FindPanel.shared.present(self,scope:0) }
    @objc func clearSearchMarks(_ sender:Any?) { editor.matches = [] }
    @objc func nextMatch(_ item:NSMenuItem) {
        let backward = item.tag == 1
        let current = editor.selectedRange()
        if editor.matches.isEmpty {
            editor.findAction(backward ? 3 : 2)
            return
        }
        let matches = editor.matches
        let result:NSRange?
        if backward {
            result = matches.last(where:{ $0.location < current.location }) ?? matches.last
        } else {
            result = matches.first(where:{ $0.location >= NSMaxRange(current) && $0 != current }) ?? matches.first
        }
        if let result {
            editor.setSelectedRange(result)
            editor.scrollRangeToVisible(result)
        }
    }
}

final class FindPanel:NSObject,NSTableViewDataSource,NSTableViewDelegate,NSWindowDelegate,NSTextFieldDelegate {
    static let shared = FindPanel()
    private weak var owner:Note?
    private let window = NSPanel(contentRect:NSRect(x:0,y:0,width:760,height:494),
                                 styleMask:[.titled,.closable,.resizable,.utilityWindow],backing:.buffered,defer:false)
    let query = NSTextField()
    let history = NSPopUpButton(frame:.zero,pullsDown:true)
    private(set) var recent:[SearchSpec] = []
    let replacement = NSTextField()
    let mode = NSPopUpButton()
    let scope = NSPopUpButton()
    let sensitive = NSButton(checkboxWithTitle:ui("区分大小写","Match Case"),target:nil,action:nil)
    let whole = NSButton(checkboxWithTitle:ui("全词","Whole Words"),target:nil,action:nil)
    let dotAll = NSButton(checkboxWithTitle:ui("点号匹配换行","Dot Matches Newlines"),target:nil,action:nil)
    private let filters = NSTextField()
    private let folder = NSButton()
    private var root:URL?
    let table = ResultTable()
    let resultFilter = NSSearchField()
    let filteredCount = NSTextField(labelWithString:"")
    private var listed:[SearchHit] = []
    let countButton = NSButton()
    private(set) var lastCount:Int?
    private let info = NSTextField(labelWithString:"")
    private let replaceButton = NSButton()
    private let markButton = NSButton()
    private let cancel = NSButton()
    private let queue = OperationQueue()
    private var running:BlockOperation?
    private var generation = 0
    private(set) var hits:[SearchHit] = []

    override init() {
        super.init()
        queue.maxConcurrentOperationCount = 1
        queue.qualityOfService = .userInitiated
        window.title = ui("查找与替换","Find and Replace")
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.contentMinSize = NSSize(width:760,height:388)
        window.isFloatingPanel = true
        window.level = .normal
        window.center()
        guard let host = window.contentView else { return }
        func add(_ view:NSView,_ x:CGFloat,_ y:CGFloat,_ width:CGFloat,_ height:CGFloat,_ mask:NSView.AutoresizingMask = [.minYMargin]) {
            view.frame = NSRect(x:x,y:y,width:width,height:height)
            view.autoresizingMask = mask
            host.addSubview(view)
        }
        func button(_ b:NSButton,_ title:String,_ action:Selector,_ x:CGFloat,_ y:CGFloat,_ w:CGFloat) {
            b.title = title
            b.bezelStyle = .rounded
            b.target = self
            b.action = action
            add(b,x,y,w,30,[.minXMargin,.minYMargin])
        }
        for (field,text,y) in [(query,ui("查找内容","Find"),452),(replacement,ui("替换为","Replace with"),418)] {
            field.placeholderString = text
            field.setAccessibilityLabel(text)
            field.target = self
            field.delegate = self
            field.action = #selector(search)
            field.usesSingleLineMode = true
            add(field,16,CGFloat(y),field === query ? 460 : 508,26,[.width,.minYMargin])
        }
        history.toolTip = ui("最近搜索（仅本次运行）","Recent Searches (this session only)")
        history.setAccessibilityLabel(ui("最近搜索","Recent Searches"))
        add(history,479,450,48,30,[.minXMargin,.minYMargin])
        rebuildHistory()
        button(NSButton(),ui("查找全部","Find All"),#selector(search),536,450,102)
        button(cancel,ui("停止","Stop"),#selector(stop),642,450,102)
        button(markButton,ui("书签标记","Bookmark"),#selector(mark),536,416,102)
        button(replaceButton,ui("全部替换…","Replace All…"),#selector(replaceAll),642,416,102)
        mode.addItems(withTitles:[ui("普通文本","Literal"),ui("扩展转义","Extended"),ui("正则表达式","Regex")])
        scope.addItems(withTitles:[ui("当前文档","Current Document"),ui("当前选区","Selection"),ui("所有打开的文档","All Open Documents"),ui("文件夹","Folder")])
        mode.target = self
        mode.action = #selector(adjust)
        scope.target = self
        scope.action = #selector(adjust)
        for button in [whole,sensitive,dotAll] { button.target = self; button.action = #selector(adjust) }
        filters.delegate = self
        add(mode,13,377,117,29)
        add(scope,137,377,182,29)
        add(sensitive,326,381,113,22)
        add(whole,444,381,120,22)
        add(dotAll,569,381,179,22)
        folder.bezelStyle = .rounded
        folder.target = self
        folder.action = #selector(browse)
        folder.title = ui("选取文件夹…","Choose Folder…")
        folder.cell?.lineBreakMode = .byTruncatingMiddle
        add(folder,12,341,332,30)
        filters.placeholderString = ui("*.swift;*.txt  留空搜索所有文件","*.swift;*.txt  Leave blank for all files")
        filters.toolTip = ui("用分号分隔。示例：Sources/**/*.swift;!*Tests.swift;!build/。** 匹配任意层级。","Separate filters with semicolons. Example: Sources/**/*.swift;!*Tests.swift;!build/. ** matches zero or more levels.")
        filters.setAccessibilityLabel(ui("文件过滤","File Filter"))
        add(filters,354,343,388,26,[.width,.minYMargin])
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder
        table.rowHeight = 24
        table.configure(self)
        table.usesAlternatingRowBackgroundColors = true
        table.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
        for (name,width) in [(ui("文档","Document"),165),(ui("行 : 列","Line : Col"),90),(ui("匹配行","Matching Line"),446)] {
            let column = NSTableColumn(identifier:.init(name))
            column.title = name
            column.width = CGFloat(width)
            column.minWidth = 62
            table.addTableColumn(column)
        }
        table.dataSource = self
        table.delegate = self
        table.target = self
        table.doubleAction = #selector(visitClicked)
        scroll.documentView = table
        add(scroll,16,80,728,251,[.width,.height])
        resultFilter.placeholderString = ui("筛选结果：文档名或匹配行预览","Filter results by document or line preview")
        resultFilter.setAccessibilityLabel(ui("筛选搜索结果","Filter search results"))
        resultFilter.target = self
        resultFilter.action = #selector(filterResults)
        resultFilter.sendsWholeSearchString = false
        resultFilter.sendsSearchStringImmediately = false
        resultFilter.isEnabled = false
        add(resultFilter,16,46,360,26,[.width,.maxYMargin])
        filteredCount.textColor = .secondaryLabelColor
        filteredCount.font = .systemFont(ofSize:12)
        filteredCount.alignment = .right
        add(filteredCount,382,47,360,20,[.minXMargin,.maxYMargin])
        info.textColor = .secondaryLabelColor
        info.lineBreakMode = .byTruncatingTail
        add(info,18,8.5,608,22,[.width])
        button(countButton,ui("仅计数","Count Only"),#selector(countMatches),628,7,116)
        countButton.autoresizingMask = [.minXMargin]
        countButton.toolTip = ui("仅统计匹配总数，不生成结果预览","Count all matches without building result previews")
        adjust()
    }

    func remember(_ spec:SearchSpec) {
        guard !liveMode, !spec.query.isEmpty, spec.query.utf8.count <= 4096 else { return }
        // Literal searches can distinguish composed and decomposed spellings.
        recent.removeAll { $0 == spec && $0.query.utf8.elementsEqual(spec.query.utf8) }
        recent.insert(spec,at:0)
        if recent.count > 20 { recent.removeLast() }
        rebuildHistory()
    }

    private func rebuildHistory() {
        history.removeAllItems()
        history.addItem(withTitle:"")
        history.item(at:0)?.image = NSImage(systemSymbolName:"clock.arrow.circlepath",accessibilityDescription:history.toolTip)
        history.isEnabled = !recent.isEmpty
        guard let menu = history.menu, !recent.isEmpty else { return }
        for (index,spec) in recent.enumerated() {
            var flags = [mode.itemTitle(at:spec.mode.rawValue)]
            if spec.sensitive { flags.append("Aa") }
            if spec.words { flags.append(ui("全词","Word")) }
            if spec.dotAll && spec.mode == .regex { flags.append("s") }
            let preview = String(spec.query.prefix(52)).replacingOccurrences(of:"\n",with:"↵")
                .replacingOccurrences(of:"\r",with:"↵").replacingOccurrences(of:"\t",with:"⇥")
            let title = preview + (spec.query.count > 52 ? "…" : "") + "   ·   " + flags.joined(separator:" ")
            let item = NSMenuItem(title:title,action:#selector(recallSearch(_:)),keyEquivalent:"")
            item.tag = index
            item.target = self
            menu.addItem(item)
        }
        menu.addItem(.separator())
        menu.addItem(withTitle:ui("清空搜索历史","Clear Search History"),action:#selector(clearHistory),keyEquivalent:"").target = self
    }

    @objc func clearHistory() {
        recent.removeAll()
        rebuildHistory()
    }

    @objc func recallSearch(_ item:NSMenuItem) {
        guard recent.indices.contains(item.tag) else { return }
        let spec = recent[item.tag]
        query.stringValue = spec.query
        mode.selectItem(at:spec.mode.rawValue)
        sensitive.state = spec.sensitive ? .on : .off
        whole.state = spec.words ? .on : .off
        dotAll.state = spec.dotAll ? .on : .off
        adjust()
        lastCount = nil
        query.selectText(nil)
    }

    func presentFolder(_ note:Note,at directory:URL) {
        root = directory
        folder.title = directory.path
        folder.toolTip = directory.path
        present(note,scope:3)
    }

    func present(_ note:Note,scope requested:Int) {
        owner = note
        window.title = ui("查找与替换 · ","Find and Replace · ")+note.searchTitle
        let r = note.editor.selectedRange()
        if requested == 0 && r.length > 0 && r.length <= 512 {
            let part = note.editor.backing.substring(with:r)
            if !part.contains(where:\.isNewline) { query.stringValue = part }
        }
        scope.item(at:0)?.title = note.pages == nil ? ui("当前文档","Current Document") : ui("当前区块","Current Page")
        if note.pages != nil && scope.numberOfItems == 4 { scope.addItem(withTitle:ui("所有区块","All Pages")) }
        if note.pages == nil && scope.numberOfItems == 5 { scope.removeItem(at:4) }
        scope.selectItem(at:requested)
        adjust()
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(query)
        query.selectText(nil)
    }

    // Display and navigation
    private func display(_ rows:[SearchHit]) {
        lastCount = nil
        listed = rows
        resultFilter.stringValue = ""
        resultFilter.isEnabled = !rows.isEmpty
        filterResults()
        let groups = Dictionary(grouping:rows,by: { $0.identity })
        for case let note as Note in docs.documents {
            guard let editor = note.editor else { continue }
            if let matches = groups[note.documentID] {
                editor.matches = matches.filter { hit in
                    if let page = hit.page { return page == note.pages?.current && hit.revision == note.contentVersion }
                    return hit.revision == note.revision
                }.map(\.range)
            } else if !editor.matches.isEmpty { editor.matches = [] }
        }
    }

    // Keep scope, replacement, bookmarks and source highlights independent
    // of this presentation-only filter. Never re-scan a document or folder.
    @objc func filterResults() {
        let term = resultFilter.stringValue
        hits = term.isEmpty ? listed : listed.filter {
            $0.title.localizedCaseInsensitiveContains(term) ||
            $0.preview.localizedCaseInsensitiveContains(term)
        }
        filteredCount.stringValue = term.isEmpty ? "" :
            ui("显示 \(hits.count) / \(listed.count) 条 · 不影响替换范围",
               "\(hits.count) of \(listed.count) listed · Replace scope unchanged")
        table.deselectAll(nil)
        table.reloadData()
    }

    func controlTextDidChange(_ notification:Notification) {
        if running != nil { stop() }
    }

    func control(_ control:NSControl,textView:NSTextView,doCommandBy selector:Selector) -> Bool {
        guard selector == #selector(NSResponder.cancelOperation(_:)) else { return false }
        if running != nil { stop() } else { window.close() }
        return true
    }
    func windowWillClose(_ notification:Notification) {
        stop()
        owner = nil
        display([])
    }

    @objc func adjust() {
        stop()
        display([])
        let disk = scope.indexOfSelectedItem == 3
        folder.isEnabled = disk
        filters.isEnabled = disk
        dotAll.isEnabled = mode.indexOfSelectedItem == 2
        replaceButton.isEnabled = scope.indexOfSelectedItem < 2
        markButton.isEnabled = replaceButton.isEnabled
        info.stringValue = disk ? ui("只搜索磁盘文件，双击结果跳转。隐藏文件、符号链接及超过 32 MiB 的文件会跳过。","Searches disk only. Double-click to jump. Skips hidden files, symlinks and files over 32 MiB.") : ui("回车查找全部，双击结果跳转。正则替换可使用 $1、$2。","Return to search. Double-click to jump. Use $1, $2 in regex replacements.")
        if scope.indexOfSelectedItem == 4 { info.stringValue = ui("搜索所有区块（包含尚未保存的修改）。匹配不跨区块，行列号按区块计算。","Includes unsaved edits. Matches and line numbers are page-local.") }
    }

    @objc func browse() {
        let picker = NSOpenPanel()
        picker.canChooseDirectories = true
        picker.canChooseFiles = false
        picker.beginSheetModal(for:window) { [weak self] response in
            guard response == .OK, let url = picker.url else { return }
            self?.root = url
            self?.folder.title = url.path
            self?.folder.toolTip = url.path
            self?.adjust()
        }
    }

    @objc func stop() {
        generation &+= 1
        running?.cancel()
        running = nil
        cancel.isEnabled = false
        info.stringValue = ui("已停止","Stopped")
    }

    @objc func countMatches() { run(.count) }
    @objc func search() { run(.list) }
    @objc func replaceAll() { run(.replace) }
    @objc func mark() { run(.bookmark) }
    enum Intent { case list,replace,bookmark,count }

    private func run(_ intent:Intent) {
        stop()
        display([])
        guard let note = owner, !note.windowControllers.isEmpty else {
            info.stringValue = ui("原文档已关闭，请从要搜索的文档重新打开面板","Reopen this panel from an open document."); return
        }
        let kind = scope.indexOfSelectedItem
        let selection = note.editor.selectedRange()
        if kind == 1 && selection.length == 0 { info.stringValue = ui("请先选中文字","Select text first."); return }
        if kind == 3 && root == nil { browse(); return }
        if kind > 1 && intent != .list && intent != .count { return }
        let sources:[SearchSource]
        let full = kind == 4 ? note.pages?.snapshot(note.editor.string) : nil
        let identity = note.documentID, version = note.contentVersion, title = note.displayName ?? ui("文档","Document")
        if kind >= 3 { sources = [] }
        else if kind == 2 {
            sources = docs.documents.compactMap { doc in
                guard let doc = doc as? Note, doc.editor != nil else { return nil }
                return doc.searchSource()
            }
        } else { sources = [note.searchSource(kind == 1 ? selection : nil)] }
        let spec = SearchSpec(query:query.stringValue,mode:SearchSpec.Mode(rawValue:mode.indexOfSelectedItem) ?? .literal,
                              sensitive:sensitive.state == .on,words:whole.state == .on,dotAll:dotAll.state == .on)
        let filter = filters.stringValue, directory = kind == 3 ? root : nil
        let target = intent == .replace ? replacement.stringValue : nil
        let id = generation
        let op = BlockOperation()
        op.addExecutionBlock { [weak op,weak self] in
            guard let op, !op.isCancelled else { return }
            let result = Result<SearchOutput,Error> {
                let task = try SearchTask(spec,job:op,countOnly:intent == .count)
                for input in sources { try task.scan(input,replacement:target) }
                if let full { try task.scanPages(full,identity:identity,version:version,title:title) }
                if let directory { try task.folder(directory,filters:filter) }
                return task.result
            }
            DispatchQueue.main.async { [weak self] in
                guard let self, generation == id else { return }
                running = nil
                cancel.isEnabled = false
                switch result {
                case .success(let output):
                    remember(spec)
                    finish(output,intent,sources.first)
                case .failure(let error): info.stringValue = error.localizedDescription
                }
            }
        }
        running = op
        cancel.isEnabled = true
        info.stringValue = ui("正在搜索…","Searching…")
        queue.addOperation(op)
    }

    func finish(_ output:SearchOutput,_ intent:Intent,_ source:SearchSource?) {
        display(output.hits)
        let units = scope.indexOfSelectedItem == 4 ? ui("个区块",output.files == 1 ? "page" : "pages") : ui("份文档",output.files == 1 ? "document" : "documents")
        let noun = output.total == 1 ? "match" : "matches"
        if intent == .count {
            if let source, source.identity == owner?.documentID, source.revision != owner?.revision {
                info.stringValue = ui("文档已变化，请重新计数","Document changed. Count again.")
                return
            }
            lastCount = output.total
            info.stringValue = ui("共 \(output.total) 处匹配 · \(output.files) \(units) · 跳过 \(output.skipped) 项",
                                  "\(output.total) \(noun) · \(output.files) \(units) · \(output.skipped) skipped")
            return
        }
        let limited = hits.count < output.total ? ui("，显示前 \(hits.count) 条",", showing first \(hits.count)") : ""
        info.stringValue = ui("\(output.files) \(units) · \(output.total) 处匹配\(limited) · 跳过 \(output.skipped) 项","\(output.files) \(units) · \(output.total) \(noun)\(limited) · \(output.skipped) skipped")
        guard intent != .list, output.total > 0, let note = owner, let source else { return }
        guard note.revision == source.revision else { info.stringValue = ui("文档已变化，请重新查找","Document changed. Find again."); return }
        if intent == .bookmark {
            guard hits.count == output.total else { info.stringValue = ui("超过 5000 条，缩小范围后再标记","Over 5,000 matches. Narrow the search first."); return }
            note.markHits(hits)
            info.stringValue = ui("已标记 \(Set(hits.map(\.line)).count) 行","Bookmarked \(Set(hits.map(\.line)).count) lines")
            return
        }
        let alert = NSAlert()
        alert.messageText = ui("替换 \(source.title) 中的 \(output.total) 处匹配？","Replace \(output.total) \(noun) in \(source.title)?")
        alert.informativeText = ui("仅修改当前文档，尚未保存到磁盘。可按 ⌘Z 一次撤销。","Only edits this document in memory. Undo with ⌘Z.")
        alert.addButton(withTitle:ui("替换","Replace"))
        alert.addButton(withTitle:ui("取消","Cancel"))
        alert.beginSheetModal(for:window) { [weak self,weak note] result in
            guard result == .alertFirstButtonReturn, let self, let note else { return }
            if note.applySearch(output,to:source) {
                self.display([])
                self.info.stringValue = ui("已替换 \(output.total) 处，按 ⌘Z 撤销","Replaced \(output.total) \(noun). ⌘Z to undo.")
                self.window.orderOut(nil)
                note.editor.window?.makeKeyAndOrderFront(nil)
                note.editor.window?.makeFirstResponder(note.editor)
            } else { self.info.stringValue = ui("文档已关闭或发生变化，未执行替换","Document closed or changed. Nothing replaced.") }
        }
    }

    func numberOfRows(in tableView:NSTableView) -> Int { hits.count }
    func tableView(_ tableView:NSTableView,viewFor column:NSTableColumn?,row:Int) -> NSView? {
        guard let column, hits.indices.contains(row) else { return nil }
        let hit = hits[row]
        let cell = tableView.centeredCell(column.identifier)
        guard let field = cell.textField else { return nil }
        field.lineBreakMode = .byTruncatingTail
        switch column.title {
        case ui("文档","Document"): field.stringValue = hit.title
        case ui("行 : 列","Line : Col"): field.stringValue = "\(hit.line) : \(hit.column)"
        default:
            field.font = .monospacedSystemFont(ofSize:12,weight:.regular)
            field.stringValue = hit.preview
        }
        return cell
    }

    @objc func visitClicked() {
        guard hits.indices.contains(table.clickedRow) else { return }
        table.selectRowIndexes(IndexSet(integer:table.clickedRow),byExtendingSelection:false)
        visit()
    }
    @objc func visit() {
        guard hits.indices.contains(table.selectedRow) else { return }
        let hit = hits[table.selectedRow]
        func reveal(_ doc:Note?) {
            guard let doc, let editor = doc.editor, NSMaxRange(hit.range) <= editor.backing.length else {
                info.stringValue = ui("文档已关闭或已更改","Document closed or changed"); return
            }
            doc.showWindows()
            editor.window?.makeKeyAndOrderFront(nil)
            editor.window?.makeFirstResponder(editor)
            editor.setSelectedRange(hit.range)
            editor.scrollRangeToVisible(hit.range)
            window.orderOut(nil)
            editor.showFindIndicator(for:hit.range)
            if hit.continuation > 0 { doc.statusMessage(ui("跨区块匹配 · 仅选中起始部分，后续还有 \(hit.continuation) 个 UTF-16 单元","Match continues on next page · \(hit.continuation) UTF-16 units not selected")) }
        }
        if let id = hit.identity {
            let note = docs.documents.compactMap { $0 as? Note }.first { $0.documentID == id }
            if let page = hit.page {
                guard let note, note.contentVersion == hit.revision, note.pages != nil else {
                    info.stringValue = ui("文件已修改，请重新搜索","File modified. Search again."); return
                }
                do { try note.showPage(page) } catch { info.stringValue = error.localizedDescription; return }
                guard note.pages?.current == page else { return }
                note.editor.matches = listed.filter { $0.page == page }.map(\.range)
            } else if note?.revision != hit.revision { info.stringValue = ui("文档已变化，请重新搜索","Document changed. Search again."); return }
            reveal(note)
        } else if let url = hit.url {
            guard let date = hit.date, (try? url.resourceValues(forKeys:[.contentModificationDateKey]))?.contentModificationDate == date else {
                info.stringValue = ui("磁盘文件已变化，请重新搜索","File changed on disk. Search again."); return
            }
            docs.openDocument(withContentsOf:url,display:true) { document,_,_ in
                guard let note = document as? Note, !note.isDocumentEdited, note.fileModificationDate == date else {
                    self.info.stringValue = ui("磁盘内容与编辑器不一致，请在文档内搜索","Disk and editor differ. Search in the document instead."); return
                }
                reveal(note)
            }
        }
    }
}
