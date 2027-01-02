import Cocoa

func testResultTable() throws {
    let panel = FindPanel.shared
    let table = panel.table
    let board = NSPasteboard.withUniqueName()
    defer { board.releaseGlobally() }
    let job = try SearchTask(SearchSpec(query:"TODO",sensitive:true))
    let one = URL(fileURLWithPath:"/Project/Editor.swift")
    let two = URL(fileURLWithPath:"/Project/笔记.md")
    try job.scan(SearchSource("TODO layout\r\n🙂 TODO test",title:"Editor.swift",url:one))
    try job.scan(SearchSource("TODO 检查",title:"笔记.md",url:two))
    try job.scan(SearchSource("TODO local",title:"Untitled"))
    panel.finish(job.result,.list,nil)
    verify(table.allowsMultipleSelection && table.numberOfRows == 4)
    verify(table.responds(to:#selector(ResultTable.copy(_:))) && table.menu?.items.count == 4)
    table.selectRowIndexes(IndexSet([1,2]),byExtendingSelection:false)
    verify(table.export(to:board))
    verify(board.string(forType:.string) == "Editor.swift:2:4  🙂 TODO test\n笔记.md:1:1  TODO 检查")
    verify(table.export(to:board,all:true))
    verify(board.string(forType:.string)?.split(separator:"\n").count == 4)
    table.selectAll(nil)
    verify(table.export(to:board,paths:true))
    verify(board.string(forType:.string) == one.path+"\n"+two.path)
    table.selectRowIndexes(IndexSet(integer:3),byExtendingSelection:false)
    verify(!table.export(to:board,paths:true))
    verify(board.string(forType:.string) == one.path+"\n"+two.path)
    panel.finish(job.result,.list,nil)
    verify(table.selectedRowIndexes.isEmpty && !table.export(to:board))
    func filter(_ term:String) {
        panel.resultFilter.stringValue = term
        verify(panel.resultFilter.sendAction(panel.resultFilter.action,to:panel))
    }
    filter("TEST")
    verify(table.numberOfRows == 1 && panel.hits.first?.line == 2)
    table.selectAll(nil)
    verify(table.export(to:board,all:true))
    verify(board.string(forType:.string) == "Editor.swift:2:4  🙂 TODO test")
    filter("笔记")
    verify(table.numberOfRows == 1 && table.selectedRowIndexes.isEmpty)
    table.selectAll(nil)
    verify(table.export(to:board,paths:true) && board.string(forType:.string) == two.path)
    filter("none found")
    verify(table.numberOfRows == 0 && !table.export(to:board,all:true))
    verify(board.string(forType:.string) == two.path)
    filter("")
    verify(table.numberOfRows == 4 && panel.filteredCount.stringValue.isEmpty)
    filter("swift")
    verify(table.numberOfRows == 2)
    if let path = ProcessInfo.processInfo.environment["SN_FILTER"] {
        let doc = Note()
        doc.makeWindowControllers()
        defer { doc.close() }
        panel.present(doc,scope:2)
        panel.query.window!.title = ui("查找与替换","Find and Replace")
        panel.query.stringValue = "TODO"
        panel.finish(job.result,.list,nil)
        filter("swift")
        panel.query.window!.makeFirstResponder(panel.resultFilter)
        RunLoop.main.run(until:Date().addingTimeInterval(0.25))
        let root = panel.query.window!.contentView!.superview!
        root.layoutSubtreeIfNeeded()
        let rep = root.bitmapImageRepForCachingDisplay(in:root.bounds)!
        root.cacheDisplay(in:root.bounds,to:rep)
        try rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:path))
        panel.query.window!.close()
    }
    panel.finish(job.result,.list,nil)
    verify(panel.resultFilter.stringValue.isEmpty && table.numberOfRows == 4)
    print("PASS RESULT FILTER native action, preview, title, Unicode, copy scope, reset, zero matches")
    panel.finish(SearchOutput(),.list,nil)
    verify(!panel.resultFilter.isEnabled)
    print("PASS RESULTS multiple selection, Unicode, CRLF, unique paths, untitled, all rows, reset, isolated clipboard")
}
