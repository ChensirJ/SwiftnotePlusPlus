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
    e.refresh()
    waitFor(3)
    verify(e.tree.visibleRect.width > 100 && e.tree.visibleRect.height > 40)
    verify((e.tree.view(atColumn:0,row:0,makeIfNecessary:true) as? NSTableCellView)?.textField?.stringValue == "dir")
    print("PASS explorer async root, numeric sort, hidden + symlink exclusion, lazy expand, gutter, hide/show, refresh")
}
