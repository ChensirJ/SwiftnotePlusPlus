import Cocoa

final class Branch: NSObject, @unchecked Sendable {
    let url: URL
    let folder: Bool
    var children: [Branch]?
    var loading = false
    init(_ url:URL, _ folder:Bool) { self.url = url; self.folder = folder }
    static func read(_ url:URL) throws -> [Branch] {
        let keys:Set<URLResourceKey> = [.isDirectoryKey,.isRegularFileKey,.isSymbolicLinkKey]
        return try FileManager.default.contentsOfDirectory(at:url,includingPropertiesForKeys:Array(keys),options:.skipsHiddenFiles)
            .compactMap { u -> Branch? in
                guard let v = try? u.resourceValues(forKeys:keys), v.isSymbolicLink != true,
                      v.isDirectory == true || v.isRegularFile == true else { return nil }
                if v.isDirectory == true, !u.pathExtension.isEmpty, (try? u.resourceValues(forKeys:[.isPackageKey]))?.isPackage == true { return nil }
                return Branch(u,v.isDirectory == true)
            }.sorted { a,b in
                if a.folder != b.folder { return a.folder }
                return a.url.lastPathComponent.localizedStandardCompare(b.url.lastPathComponent) == .orderedAscending
            }
    }
}

final class Explorer:NSView, NSOutlineViewDataSource, NSOutlineViewDelegate {
    weak var note:Note?
    let tree = NSOutlineView()
    let title = NSTextField(labelWithString:"")
    var root:Branch
    init(_ url:URL, note:Note, frame:NSRect) {
        root = Branch(url,true)
        self.note = note
        super.init(frame:frame)
        autoresizingMask = .height
        let sc = NSScrollView(frame:NSRect(x:0,y:0,width:frame.width-1,height:frame.height-38))
        sc.autoresizingMask = .height
        sc.hasVerticalScroller = true
        tree.frame = NSRect(origin:.zero,size:sc.contentSize)
        tree.autoresizingMask = [.width]
        let col = NSTableColumn(identifier:.init("file"))
        col.width = sc.bounds.width-8
        tree.addTableColumn(col)
        tree.outlineTableColumn = col
        tree.headerView = nil
        tree.style = .sourceList
        tree.rowHeight = 25
        tree.indentationPerLevel = 13
        tree.dataSource = self
        tree.delegate = self
        tree.target = self
        tree.doubleAction = #selector(openRow)
        sc.documentView = tree
        addSubview(sc)
        title.frame = NSRect(x:12,y:frame.height-29,width:frame.width-83,height:20)
        title.font = .systemFont(ofSize:13,weight:.semibold)
        title.lineBreakMode = .byTruncatingMiddle
        title.autoresizingMask = .minYMargin
        addSubview(title)
        func button(_ name:String,_ label:String,_ x:CGFloat,_ action:Selector) {
            let b = NSButton(image:NSImage(systemSymbolName:name,accessibilityDescription:label)!,target:self,action:action)
            b.isBordered = false
            b.toolTip = label
            b.frame = NSRect(x:x,y:frame.height-32,width:26,height:26)
            b.autoresizingMask = .minYMargin
            addSubview(b)
        }
        button("folder.badge.plus",ui("选择文件夹","Choose Folder"),frame.width-62,#selector(choose))
        button("arrow.clockwise",ui("刷新","Refresh"),frame.width-33,#selector(refresh))
        refresh()
    }
    required init?(coder:NSCoder) { fatalError() }
    @objc func choose() { note?.chooseFolder(nil) }
    @objc func refresh() {
        root = Branch(root.url,true)
        title.stringValue = ui("读取中… ","Loading… ") + root.url.lastPathComponent
        title.toolTip = root.url.path
        tree.reloadData()
        load(root)
    }
    func load(_ node:Branch) {
        guard node.folder, node.children == nil, !node.loading else { return }
        node.loading = true
        DispatchQueue.global(qos:.userInitiated).async { [weak self,weak node,url=node.url] in
            let result = Result { try Branch.read(url) }
            DispatchQueue.main.async { [weak self,weak node] in
                guard let self,let node else { return }
                node.loading = false
                do {
                    node.children = try result.get()
                    if node === self.root { self.title.stringValue = node.url.lastPathComponent + (node.children?.isEmpty == true ? ui(" · 空"," · Empty") : "") }
                }
                catch {
                    node.children = []
                    self.title.stringValue = ui("无法读取 · 点击刷新","Cannot read · Click to retry")
                    self.title.toolTip = error.localizedDescription
                }
                if self.root === node { self.tree.reloadData() }
                else { self.tree.reloadItem(node,reloadChildren:true) }
            }
        }
    }
    func outlineView(_ v:NSOutlineView,numberOfChildrenOfItem item:Any?) -> Int {
        let node = item as? Branch ?? root
        load(node)
        return node.children?.count ?? 0
    }
    func outlineView(_ v:NSOutlineView,isItemExpandable item:Any) -> Bool { (item as? Branch)?.folder == true }
    func outlineView(_ v:NSOutlineView,child index:Int,ofItem item:Any?) -> Any {
        (item as? Branch ?? root).children![index]
    }
    func outlineView(_ v:NSOutlineView,viewFor col:NSTableColumn?,item:Any) -> NSView? {
        guard let node = item as? Branch else { return nil }
        let id = NSUserInterfaceItemIdentifier("entry")
        let cell = v.makeView(withIdentifier:id,owner:nil) as? NSTableCellView ?? NSTableCellView(frame:NSRect(x:0,y:0,width:175,height:25))
        if cell.identifier == nil {
            cell.identifier = id
            let image = NSImageView(frame:NSRect(x:0,y:4,width:17,height:17))
            let field = NSTextField(labelWithString:"")
            field.frame = NSRect(x:22,y:3,width:cell.bounds.width-22,height:19)
            field.autoresizingMask = .width
            field.lineBreakMode = .byTruncatingMiddle
            cell.addSubview(image); cell.imageView = image
            cell.addSubview(field); cell.textField = field
        }
        cell.imageView?.image = NSImage(systemSymbolName:node.folder ? "folder.fill":"doc.text",accessibilityDescription:nil)
        cell.imageView?.contentTintColor = node.folder ? .controlAccentColor:.secondaryLabelColor
        cell.textField?.stringValue = node.url.lastPathComponent
        cell.toolTip = node.url.path
        return cell
    }
    @objc func openRow() {
        guard tree.clickedRow >= 0, let n = tree.item(atRow:tree.clickedRow) as? Branch else { return }
        if n.folder {
            if tree.isItemExpanded(n) { tree.collapseItem(n) } else { tree.expandItem(n) }
            return
        }
        let folder = root.url
        docs.openDocument(withContentsOf:n.url,display:true) { doc,_,error in
            if let error { NSApp.presentError(error) }
            if let note = doc as? Note, note.explorer == nil { note.showFolder(folder) }
        }
    }
}

extension Note {
    @objc func chooseFolder(_ sender:Any?) {
        guard let win = editor.window else { return }
        let p = NSOpenPanel()
        p.canChooseDirectories = true; p.canChooseFiles = false
        p.directoryURL = explorer?.root.url ?? fileURL?.deletingLastPathComponent()
        p.beginSheetModal(for:win) { [weak self] result in
            if result == .OK, let url = p.url { self?.showFolder(url) }
        }
    }
    @objc func toggleExplorer(_ sender:Any?) {
        if let e = explorer {
            e.isHidden.toggle()
            layoutExplorer()
        } else if let folder = fileURL?.deletingLastPathComponent() { showFolder(folder) }
        else { chooseFolder(nil) }
    }
    func showFolder(_ folder:URL) {
        guard let host = gutter.superview else { return }
        explorer?.removeFromSuperview()
        let e = Explorer(folder,note:self,frame:NSRect(x:0,y:gutter.frame.minY,width:218,height:gutter.frame.height))
        explorer = e
        host.addSubview(e)
        layoutExplorer()
    }
    func layoutExplorer() {
        guard let e = explorer,let scroll = editor.enclosingScrollView else { return }
        gutter.frame.origin.x = e.isHidden ? 0 : e.frame.width
        let x = gutter.frame.minX + (gutter.isHidden ? 0 : gutter.frame.width)
        let r = scroll.frame
        scroll.frame = NSRect(x:x,y:r.minY,width:r.maxX-x,height:r.height)
        editor.window?.makeFirstResponder(editor)
        schedule()
    }
}
