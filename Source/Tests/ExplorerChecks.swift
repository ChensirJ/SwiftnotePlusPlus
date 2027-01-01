import Cocoa
func testExplorer() throws {
    let fm = FileManager.default
    let base = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let sub = base.appendingPathComponent("dir")
    try fm.createDirectory(at:sub,withIntermediateDirectories:true)
    defer { try? fm.removeItem(at:base) }
    for name in ["dir/example.swift","10.txt","2.txt",".private"] {
        try Data("sample".utf8).write(to:base.appendingPathComponent(name))
    }
    try fm.createSymbolicLink(at:base.appendingPathComponent("loop"),withDestinationURL:base)
    let d = Note()
    d.makeWindowControllers()
    defer { d.close() }
    let scroll = d.editor.enclosingScrollView!
    let before = scroll.frame
    d.showFolder(base)
    let e = d.explorer!
    func waitFor(_ count:Int) {
        let stop = Date().addingTimeInterval(2)
        while e.tree.numberOfRows != count && Date() < stop { RunLoop.main.run(until:Date().addingTimeInterval(0.01)) }
        verify(e.tree.numberOfRows == count)
    }
    waitFor(3)
    verify(e.tree.visibleRect.width > 100 && e.tree.visibleRect.height > 40)
    verify((e.tree.view(atColumn:0,row:0,makeIfNecessary:true) as? NSTableCellView)?.textField?.stringValue == "dir")
    verify(e.root.children?.map { $0.url.lastPathComponent } == ["dir","2.txt","10.txt"])
    let node = e.root.children![0]
    verify(node.children == nil)
    e.tree.expandItem(node)
    waitFor(4)
    verify((e.tree.item(atRow:1) as? Branch)?.url.lastPathComponent == "example.swift")
    verify(scroll.frame.minX == e.frame.width + d.gutter.frame.width)
    d.toggleNumbers(nil)
    verify(scroll.frame.minX == e.frame.width)
    d.toggleNumbers(nil)
    d.toggleExplorer(nil)
    verify(scroll.frame == before && !d.isDocumentEdited)
    d.toggleExplorer(nil)
    verify(e.tree.numberOfRows == 4)
    let board = NSPasteboard.withUniqueName()
    defer { board.releaseGlobally() }
    let actions = e.actions(at:1)!
    let relative = actions.items.last!
    e.copyBranchPath(relative,to:board)
    verify(board.string(forType:.string) == "dir/example.swift")
    verify(e.actions(at:-1)?.items.last?.tag == 0)
    let panel = FindPanel.shared
    for index in [0,1,-1] {
        let menu = e.actions(at:index)!
        let item = menu.items.first { $0.action == #selector(Explorer.searchBranch(_:)) }!
        menu.performActionForItem(at:menu.index(of:item))
        verify(panel.scope.indexOfSelectedItem == 3)
        panel.query.stringValue = "sample"
        panel.search()
        let deadline = Date().addingTimeInterval(4)
        while panel.hits.isEmpty && Date() < deadline {
            RunLoop.main.run(until:Date().addingTimeInterval(0.02))
        }
        if index < 0 { verify(panel.hits.count == 3) }
        else { verify(panel.hits.map { $0.title } == ["example.swift"]) }
    }
    panel.table.window?.close()
    e.refresh()
    waitFor(3)
    verify(e.tree.visibleRect.width > 100 && e.tree.visibleRect.height > 40)
    verify((e.tree.view(atColumn:0,row:0,makeIfNecessary:true) as? NSTableCellView)?.textField?.stringValue == "dir")
    board.clearContents()
    board.setString("preserved",forType:.string)
    e.copyBranchPath(relative,to:board)
    verify(board.string(forType:.string) == "preserved")
    print("PASS SIDEBAR menu, relative path, nested and root searches, stale row guard")
    print("PASS explorer async root, numeric sort, hidden + symlink exclusion, lazy expand, gutter, hide/show, refresh")
}
