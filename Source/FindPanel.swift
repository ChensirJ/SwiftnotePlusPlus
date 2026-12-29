import Cocoa

extension Note {
    var searchTitle:String { pages.map { displayName + " · 区块 " + String($0.current+1) } ?? displayName }
    func searchSource(_ selection:NSRange? = nil) -> SearchSource {
        SearchSource(editor.string,title:searchTitle,url:fileURL,identity:documentID,revision:revision,range:selection)
    }

    @discardableResult
    func applySearch(_ output:SearchOutput,to input:SearchSource) -> Bool {
        guard input.identity == documentID, revision == input.revision, !windowControllers.isEmpty,
              editor.isEditable, !editor.hasMarkedText(), output.total > 0,
              let value = output.change, NSMaxRange(input.range) <= editor.backing.length else { return false }
        editor.replace(input.range,with:value,caret:input.range.location)
        editor.undoManager?.setActionName("全部替换")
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
    let replacement = NSTextField()
    let mode = NSPopUpButton()
    let scope = NSPopUpButton()
    let sensitive = NSButton(checkboxWithTitle:"区分大小写",target:nil,action:nil)
    let whole = NSButton(checkboxWithTitle:"全词",target:nil,action:nil)
    let dotAll = NSButton(checkboxWithTitle:"点号匹配换行",target:nil,action:nil)
    private let filters = NSTextField()
    private let folder = NSButton()
    private var root:URL?
    private let table = NSTableView()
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
        window.title = "查找与替换"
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
        for (field,text,y) in [(query,"查找内容",452),(replacement,"替换为",418)] {
            field.placeholderString = text
            field.setAccessibilityLabel(text)
            field.target = self
            field.delegate = self
            field.action = #selector(search)
            field.usesSingleLineMode = true
            add(field,16,CGFloat(y),508,26,[.width,.minYMargin])
        }
        button(NSButton(),"查找全部",#selector(search),536,450,102)
        button(cancel,"停止",#selector(stop),642,450,102)
        button(markButton,"书签标记",#selector(mark),536,416,102)
        button(replaceButton,"全部替换…",#selector(replaceAll),642,416,102)
        mode.addItems(withTitles:["普通文本","扩展转义","正则表达式"])
        scope.addItems(withTitles:["当前文档","当前选区","所有打开的文档","文件夹"])
        mode.target = self
        mode.action = #selector(adjust)
        scope.target = self
        scope.action = #selector(adjust)
        for button in [whole,sensitive,dotAll] { button.target = self; button.action = #selector(adjust) }
        filters.delegate = self
        add(mode,13,377,145,29)
        add(scope,165,377,180,29)
        add(sensitive,364,381,118,22)
        add(whole,497,381,72,22)
        add(dotAll,588,381,149,22)
        folder.bezelStyle = .rounded
        folder.target = self
        folder.action = #selector(browse)
        folder.title = "选取文件夹…"
        folder.cell?.lineBreakMode = .byTruncatingMiddle
        add(folder,12,341,332,30)
        filters.placeholderString = "*.swift;*.txt  留空搜索所有文件"
        filters.setAccessibilityLabel("文件过滤")
        add(filters,354,343,388,26,[.width,.minYMargin])
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder
        table.rowHeight = 24
        table.usesAlternatingRowBackgroundColors = true
        table.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
        for (name,width) in [("文档",165),("行 : 列",90),("匹配行",446)] {
            let column = NSTableColumn(identifier:.init(name))
            column.title = name
            column.width = CGFloat(width)
            column.minWidth = 62
            table.addTableColumn(column)
        }
        table.dataSource = self
        table.delegate = self
        table.target = self
        table.doubleAction = #selector(visit)
        scroll.documentView = table
        add(scroll,16,44,728,287,[.width,.height])
        info.textColor = .secondaryLabelColor
        info.lineBreakMode = .byTruncatingTail
        add(info,18,12,726,22,[.width])
        adjust()
    }

    func present(_ note:Note,scope requested:Int) {
        owner = note
        window.title = "查找与替换 · "+note.searchTitle
        let r = note.editor.selectedRange()
        if requested == 0 && r.length > 0 && r.length <= 512 {
            let part = note.editor.backing.substring(with:r)
            if !part.contains(where:\.isNewline) { query.stringValue = part }
        }
        scope.item(at:0)?.title = note.pages == nil ? "当前文档" : "当前区块"
        if note.pages != nil && scope.numberOfItems == 4 { scope.addItem(withTitle:"所有区块") }
        if note.pages == nil && scope.numberOfItems == 5 { scope.removeItem(at:4) }
        scope.selectItem(at:requested)
        adjust()
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(query)
        query.selectText(nil)
    }

    // Display and navigation
    private func display(_ rows:[SearchHit]) {
        hits = rows
        table.reloadData()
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
        info.stringValue = disk ? "只搜索磁盘文件，双击结果跳转。隐藏文件、符号链接及超过 32 MiB 的文件会跳过。" : "回车查找全部，双击结果跳转。正则替换可使用 $1、$2。"
        if scope.indexOfSelectedItem == 4 { info.stringValue = "搜索所有区块（包含尚未保存的修改）。匹配不跨区块，行列号按区块计算。" }
    }

    @objc func browse() {
        let picker = NSOpenPanel()
        picker.canChooseDirectories = true
        picker.canChooseFiles = false
        picker.beginSheetModal(for:window) { [weak self] response in
            guard response == .OK, let url = picker.url else { return }
            self?.root = url
            self?.folder.title = url.path
            self?.adjust()
        }
    }

    @objc func stop() {
        generation &+= 1
        running?.cancel()
        running = nil
        cancel.isEnabled = false
        info.stringValue = "已停止"
    }

    @objc func search() { run(.list) }
    @objc func replaceAll() { run(.replace) }
    @objc func mark() { run(.bookmark) }
    enum Intent { case list,replace,bookmark }

    private func run(_ intent:Intent) {
        stop()
        display([])
        guard let note = owner, !note.windowControllers.isEmpty else {
            info.stringValue = "原文档已关闭，请从要搜索的文档重新打开面板"; return
        }
        let kind = scope.indexOfSelectedItem
        let selection = note.editor.selectedRange()
        if kind == 1 && selection.length == 0 { info.stringValue = "请先选中文字"; return }
        if kind == 3 && root == nil { browse(); return }
        if kind > 1 && intent != .list { return }
        let sources:[SearchSource]
        let full = kind == 4 ? note.pages?.snapshot(note.editor.string) : nil
        let identity = note.documentID, version = note.contentVersion, title = note.displayName ?? "文档"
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
                let task = try SearchTask(spec,job:op)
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
                case .success(let output): finish(output,intent,sources.first)
                case .failure(let error): info.stringValue = error.localizedDescription
                }
            }
        }
        running = op
        cancel.isEnabled = true
        info.stringValue = "正在搜索…"
        queue.addOperation(op)
    }

    func finish(_ output:SearchOutput,_ intent:Intent,_ source:SearchSource?) {
        display(output.hits)
        let units = scope.indexOfSelectedItem == 4 ? "个区块" : "份文档"
        let limited = hits.count < output.total ? "，显示前 \(hits.count) 条" : ""
        info.stringValue = "\(output.files) \(units) · \(output.total) 处匹配\(limited) · 跳过 \(output.skipped) 项"
        guard intent != .list, output.total > 0, let note = owner, let source else { return }
        guard note.revision == source.revision else { info.stringValue = "文档已变化，请重新查找"; return }
        if intent == .bookmark {
            guard hits.count == output.total else { info.stringValue = "超过 5000 条，缩小范围后再标记"; return }
            note.markHits(hits)
            info.stringValue = "已标记 \(Set(hits.map(\.line)).count) 行"
            return
        }
        let alert = NSAlert()
        alert.messageText = "替换 \(source.title) 中的 \(output.total) 处匹配？"
        alert.informativeText = "仅修改当前文档，尚未保存到磁盘。可按 ⌘Z 一次撤销。"
        alert.addButton(withTitle:"替换")
        alert.addButton(withTitle:"取消")
        alert.beginSheetModal(for:window) { [weak self,weak note] result in
            guard result == .alertFirstButtonReturn, let self, let note else { return }
            if note.applySearch(output,to:source) {
                self.display([])
                self.info.stringValue = "已替换 \(output.total) 处，按 ⌘Z 撤销"
                self.window.orderOut(nil)
                note.editor.window?.makeKeyAndOrderFront(nil)
                note.editor.window?.makeFirstResponder(note.editor)
            } else { self.info.stringValue = "文档已关闭或发生变化，未执行替换" }
        }
    }

    func numberOfRows(in tableView:NSTableView) -> Int { hits.count }
    func tableView(_ tableView:NSTableView,viewFor column:NSTableColumn?,row:Int) -> NSView? {
        guard let column, hits.indices.contains(row) else { return nil }
        let hit = hits[row]
        let field = tableView.makeView(withIdentifier:column.identifier,owner:self) as? NSTextField ?? NSTextField(labelWithString:"")
        field.identifier = column.identifier
        field.lineBreakMode = .byTruncatingTail
        switch column.title {
        case "文档": field.stringValue = hit.title
        case "行 : 列": field.stringValue = "\(hit.line) : \(hit.column)"
        default:
            field.font = .monospacedSystemFont(ofSize:12,weight:.regular)
            field.stringValue = hit.preview
        }
        return field
    }

    @objc func visit() {
        guard hits.indices.contains(table.selectedRow) else { return }
        let hit = hits[table.selectedRow]
        func reveal(_ doc:Note?) {
            guard let doc, let editor = doc.editor, NSMaxRange(hit.range) <= editor.backing.length else {
                info.stringValue = "文档已关闭或已更改"; return
            }
            doc.showWindows()
            editor.window?.makeKeyAndOrderFront(nil)
            editor.window?.makeFirstResponder(editor)
            editor.setSelectedRange(hit.range)
            editor.scrollRangeToVisible(hit.range)
            window.orderOut(nil)
            editor.showFindIndicator(for:hit.range)
            if hit.continuation > 0 { doc.statusMessage("跨区块匹配 · 仅选中起始部分，后续还有 \(hit.continuation) 个 UTF-16 单元") }
        }
        if let id = hit.identity {
            let note = docs.documents.compactMap { $0 as? Note }.first { $0.documentID == id }
            if let page = hit.page {
                guard let note, note.contentVersion == hit.revision, note.pages != nil else {
                    info.stringValue = "文件已修改，请重新搜索"; return
                }
                do { try note.showPage(page) } catch { info.stringValue = error.localizedDescription; return }
                guard note.pages?.current == page else { return }
                note.editor.matches = hits.filter { $0.page == page }.map(\.range)
            } else if note?.revision != hit.revision { info.stringValue = "文档已变化，请重新搜索"; return }
            reveal(note)
        } else if let url = hit.url {
            guard let date = hit.date, (try? url.resourceValues(forKeys:[.contentModificationDateKey]))?.contentModificationDate == date else {
                info.stringValue = "磁盘文件已变化，请重新搜索"; return
            }
            docs.openDocument(withContentsOf:url,display:true) { document,_,_ in
                guard let note = document as? Note, !note.isDocumentEdited, note.fileModificationDate == date else {
                    self.info.stringValue = "磁盘内容与编辑器不一致，请在文档内搜索"; return
                }
                reveal(note)
            }
        }
    }
}
