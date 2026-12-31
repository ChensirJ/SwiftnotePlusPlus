import Cocoa

extension Note {
    @objc func switchDocument(_ sender:Any?) {
        guard let window = editor.window, window.attachedSheet == nil, switcher == nil else { return }
        let sheet = DocumentSwitcher()
        switcher = sheet
        sheet.load(current:self)
        window.beginSheet(sheet.panel) { [weak self, weak sheet] result in
            defer { self?.switcher = nil }
            if result == .OK { sheet?.activateChoice() }
        }
        sheet.panel.makeFirstResponder(sheet.search)
    }
}

final class DocumentSwitcher:NSObject,NSTableViewDataSource,NSTableViewDelegate,NSSearchFieldDelegate {
    struct Entry {
        let id:UUID
        let name:String
        let folder:String
        let state:String
        let haystack:String
        let command:NSMenuItem?
        let alias:String?
        init(_ item:NSMenuItem,section:String) {
            id = UUID()
            command = item
            alias = item.commandName
            name = item.title
            folder = section
            state = item.shortcutLabel
            haystack = [name,folder,state,alias ?? "",item.action.map(NSStringFromSelector) ?? ""].joined(separator:" ").lowercased()
        }
        init(_ doc:Note,current:Bool,untitledIndex:Int) {
            command = nil
            alias = nil
            id = doc.documentID
            name = doc.fileURL?.lastPathComponent ?? (ui("未命名","Untitled") + " " + String(untitledIndex))
            folder = doc.fileURL.map { ($0.deletingLastPathComponent().path as NSString).abbreviatingWithTildeInPath } ?? ui("尚未保存","Not yet saved")
            state = (current ? "✓ " : "") + (doc.isDocumentEdited || doc.pages?.dirty == true ? "● " : "") + localizedTitle(doc.active.rawValue)
            haystack = (name + " " + folder).lowercased()
        }
    }
    let panel = NSPanel(contentRect:NSRect(x:0,y:0,width:650,height:356),styleMask:[.titled],backing:.buffered,defer:false)
    let search = NSSearchField(frame:NSRect(x:16,y:307,width:618,height:30))
    let table = NSTableView(frame:NSRect(x:0,y:0,width:618,height:230))
    let info = NSTextField(labelWithString:"")
    private var entries:[Entry] = []
    private(set) var hits:[Entry] = []
    private var choice:UUID?
    private let commands:Bool
    init(commands:Bool = false) {
        self.commands = commands
        super.init()
        panel.title = commands ? ui("命令面板","Command Palette") : ui("快速切换文档","Switch Document")
        let root = panel.contentView!
        search.placeholderString = commands ? ui("输入命令、菜单或快捷键","Search commands, menus or shortcuts") : ui("搜索已打开的文件名或目录","Search open filenames or folders")
        search.delegate = self
        root.addSubview(search)
        let scroll = NSScrollView(frame:NSRect(x:16,y:54,width:618,height:242))
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder
        table.style = .plain
        table.intercellSpacing = NSSize(width:table.intercellSpacing.width,height:0)
        table.rowHeight = 30
        table.headerView = nil
        for (name,width) in [("file",220),("folder",225),("state",145)] {
            let column = NSTableColumn(identifier:.init(name))
            column.width = commands ? (name == "file" ? 296 : name == "folder" ? 185 : 109) : CGFloat(width)
            table.addTableColumn(column)
        }
        table.delegate = self
        table.dataSource = self
        table.target = self
        table.doubleAction = #selector(choose)
        scroll.documentView = table
        root.addSubview(scroll)
        info.frame = NSRect(x:18,y:17,width:385,height:20)
        info.textColor = .secondaryLabelColor
        root.addSubview(info)
        for (title,action,x,key) in [(ui("取消","Cancel"),#selector(cancel),429,"\u{1b}"),(commands ? ui("执行","Run") : ui("切换","Switch"),#selector(choose),531,"\r")] {
            let button = NSButton(title:title,target:self,action:action)
            button.frame = NSRect(x:x,y:10,width:100,height:32)
            button.keyEquivalent = key
            root.addSubview(button)
        }
    }
    func load(current:Note) {
        let all = docs.documents.compactMap { $0 as? Note }.filter { !$0.windowControllers.isEmpty }
        let ordered = all.filter { $0 !== current } + all.filter { $0 === current }
        // Number in document-controller order, independent of focus or filter.
        let indices = Dictionary(uniqueKeysWithValues:all.filter { $0.fileURL == nil }.enumerated().map { ($0.element.documentID,$0.offset+1) })
        entries = ordered.map { Entry($0,current:$0 === current,untitledIndex:indices[$0.documentID] ?? 1) }
        filter()
    }
    func loadCommands() {
        entries.removeAll()
        func collect(_ menu:NSMenu,_ section:String) {
            menu.update()
            for item in menu.items where !item.isHidden && !item.isSeparatorItem {
                if let child = item.submenu {
                    if child === numericSort || child === levelMenu {
                        collect(child,section+" › "+item.title)
                    }
                    continue
                }
                guard item.action != nil, item.action != #selector(Note.showPalette(_:)),
                      item.isEnabled, !item.title.isEmpty else { continue }
                entries.append(Entry(item,section:section))
            }
        }
        for menu in [edit,searchMenu,viewMenu,format,modes,languages,macros,file] {
            collect(menu,menu.title)
        }
        filter()
    }
    func runCommand() {
        guard commands, let item = entries.first(where:{ $0.id == choice })?.command,
              let menu = item.menu else { return }
        menu.update()
        let index = menu.index(of:item)
        guard index >= 0, index < menu.numberOfItems, item.isEnabled, !item.isHidden else { NSSound.beep(); return }
        menu.performActionForItem(at:index)
    }
    func filter() {
        let words = search.stringValue.lowercased().split(whereSeparator:{ $0.isWhitespace })
        hits = entries.filter { item in words.allSatisfy { item.haystack.contains($0) } }
        if commands, let index = hits.firstIndex(where:{ $0.alias == words.joined(separator:" ") }) {
            hits.insert(hits.remove(at:index),at:0)
        }
        table.reloadData()
        if !hits.isEmpty {
            table.selectRowIndexes(IndexSet(integer:0),byExtendingSelection:false)
            table.scrollRowToVisible(0)
        }
        info.stringValue = "\(hits.count) / \(entries.count)   " + (commands ? ui("↑↓ 选择   ↩ 执行   Esc 取消","↑↓ Select   ↩ Run   Esc Cancel") : ui("✓ 当前文档   ● 已修改","✓ Current   ● Modified"))
    }
    func controlTextDidChange(_ notification:Notification) { filter() }
    func control(_ control:NSControl,textView:NSTextView,doCommandBy cmd:Selector) -> Bool {
        if commands, let event = NSApp.currentEvent, event.type == .keyDown,
           event.modifierFlags.intersection([.control,.command,.option,.shift]) == .control,
           event.charactersIgnoringModifiers == "g" { cancel(); return true }
        switch cmd {
        case #selector(NSResponder.cancelOperation(_:)): cancel()
        case #selector(NSResponder.insertNewline(_:)): choose()
        case #selector(NSResponder.moveDown(_:)),#selector(NSResponder.moveUp(_:)):
            guard !hits.isEmpty else { return true }
            let step = cmd == #selector(NSResponder.moveUp(_:)) ? -1 : 1
            let row = (max(0,table.selectedRow)+step+hits.count)%hits.count
            table.selectRowIndexes(IndexSet(integer:row),byExtendingSelection:false)
            table.scrollRowToVisible(row)
        default: return false
        }
        return true
    }
    func numberOfRows(in tableView:NSTableView) -> Int { hits.count }
    func tableView(_ tableView:NSTableView,viewFor column:NSTableColumn?,row:Int) -> NSView? {
        guard let id = column?.identifier,hits.indices.contains(row) else { return nil }
        let cell = table.centeredCell(id)
        guard let field = cell.textField else { return nil }
        let item = hits[row]
        field.stringValue = id.rawValue == "file" ? item.name : id.rawValue == "folder" ? item.folder : item.state
        field.lineBreakMode = .byTruncatingMiddle
        field.toolTip = item.alias.map { field.stringValue + " · " + $0 } ?? field.stringValue
        field.textColor = id.rawValue == "file" ? .labelColor : .secondaryLabelColor
        field.font = .systemFont(ofSize:13,weight:id.rawValue == "file" ? .medium : .regular)
        return cell
    }
    @objc func cancel() { panel.sheetParent?.endSheet(panel,returnCode:.cancel) }
    @objc func choose() {
        guard hits.indices.contains(table.selectedRow) else { return }
        choice = hits[table.selectedRow].id
        guard commands || target() != nil else {
            info.stringValue = ui("文档已关闭，请重新打开列表","Document closed. Reopen the list.")
            return
        }
        panel.sheetParent?.endSheet(panel,returnCode:.OK)
    }
    private func target() -> Note? {
        docs.documents.compactMap { $0 as? Note }.first { $0.documentID == choice && !$0.windowControllers.isEmpty }
    }
    func activateChoice() {
        guard let note = target(), let window = note.editor.window else { return }
        if window.isMiniaturized { window.deminiaturize(nil) }
        note.showWindows()
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(note.editor)
    }
}
