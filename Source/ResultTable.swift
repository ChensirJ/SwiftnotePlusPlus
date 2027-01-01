import Cocoa

final class ResultTable:NSTableView {
    weak var panel:FindPanel?
    func configure(_ owner:FindPanel) {
        panel = owner
        allowsMultipleSelection = true
        let actions = NSMenu()
        _ = actions.bind(ui("复制所选结果","Copy Selected Results"),"copy:","",self)
        _ = actions.bind(ui("复制所选文件路径（去重）","Copy Unique File Paths"),"copyPaths:","",self)
        actions.addItem(.separator())
        _ = actions.bind(ui("复制全部显示结果","Copy All Listed Results"),"copyListed:","",self)
        menu = actions
    }

    override func menu(for event:NSEvent) -> NSMenu? {
        let index = row(at:convert(event.locationInWindow,from:nil))
        guard index >= 0 else { return nil }
        if !selectedRowIndexes.contains(index) {
            selectRowIndexes(IndexSet(integer:index),byExtendingSelection:false)
        }
        return menu
    }

    @objc func copy(_ sender:Any?) { export(to:.general) }
    @objc func copyPaths(_ sender:Any?) { export(to:.general,paths:true) }
    @objc func copyListed(_ sender:Any?) { export(to:.general,all:true) }

    override func keyDown(with event:NSEvent) {
        if event.keyCode == 36 || event.keyCode == 76 {
            panel?.visit()
            return
        }
        super.keyDown(with:event)
    }

    @discardableResult func export(to board:NSPasteboard,all:Bool = false,paths:Bool = false) -> Bool {
        guard let hits = panel?.hits else { return false }
        let rows = all ? IndexSet(integersIn:hits.indices) : selectedRowIndexes
        var seen = Set<Data>()
        var lines:[String] = []
        for i in rows where hits.indices.contains(i) {
            let hit = hits[i]
            if paths {
                guard let url = hit.url, url.isFileURL else { continue }
                let path = url.path
                guard path.rangeOfCharacter(from:.newlines) == nil, seen.insert(Data(path.utf8)).inserted else { continue }
                lines.append(path)
            } else {
                let title = hit.title.components(separatedBy:.newlines).joined(separator:" ")
                let preview = hit.preview.components(separatedBy:.newlines).joined(separator:" ")
                lines.append("\(title):\(hit.line):\(hit.column)  \(preview)")
            }
        }
        guard !lines.isEmpty else { return false }
        board.clearContents()
        return board.setString(lines.joined(separator:"\n"),forType:.string)
    }
}
