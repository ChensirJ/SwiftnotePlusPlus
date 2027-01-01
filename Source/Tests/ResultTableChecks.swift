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
    panel.finish(SearchOutput(),.list,nil)
    print("PASS RESULTS multiple selection, Unicode, CRLF, unique paths, untitled, all rows, reset, isolated clipboard")
}
