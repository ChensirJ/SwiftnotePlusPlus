import Cocoa

final class FolderTree:NSOutlineView {
    weak var explorer:Explorer?
    override func menu(for event:NSEvent) -> NSMenu? {
        let index = row(at:convert(event.locationInWindow,from:nil))
        if index >= 0 { selectRowIndexes(IndexSet(integer:index),byExtendingSelection:false) }
        return explorer?.actions(at:index)
    }
    override func keyDown(with event:NSEvent) {
        if event.keyCode == 36 || event.keyCode == 76 {
            if selectedRow >= 0, let node = item(atRow:selectedRow) as? Branch { explorer?.open(node) }
            return
        }
        super.keyDown(with:event)
    }
}

extension Explorer {
    func actions(at row:Int) -> NSMenu? {
        guard row >= -1, row < tree.numberOfRows,
              let node = row == -1 ? root : tree.item(atRow:row) as? Branch else { return nil }
        let m = NSMenu()
        func add(_ title:String,_ selector:String) {
            m.bind(title,selector,"",self).representedObject = node
        }
        if row >= 0 {
            add(node.folder ? (tree.isItemExpanded(node) ? ui("折叠","Collapse") : ui("展开","Expand")) : ui("打开","Open"),"openBranch:")
        }
        add(node.folder ? ui("在此文件夹中查找…","Find in This Folder…") : ui("在所在文件夹中查找…","Find in Containing Folder…"),"searchBranch:")
        add(ui("在 Finder 中显示","Reveal in Finder"),"revealBranch:")
        m.addItem(.separator())
        add(ui("复制完整路径","Copy Full Path"),"copyBranch:")
        if row >= 0 {
            add(ui("复制相对路径","Copy Relative Path"),"copyBranch:")
            m.items.last?.tag = 1
        }
        return m
    }
    private func targetBranch(_ item:NSMenuItem) -> Branch? {
        guard let node = item.representedObject as? Branch,
              node === root || tree.row(forItem:node) >= 0 else { return nil }
        return node
    }
    @objc func openBranch(_ item:NSMenuItem) {
        if let node = targetBranch(item) { open(node) }
    }
    @objc func searchBranch(_ item:NSMenuItem) {
        guard let note, let node = targetBranch(item) else { return }
        let folder = node.folder ? node.url : node.url.deletingLastPathComponent()
        guard Workspace.isLocalItem(folder.path,directory:true) else { refresh(); return }
        FindPanel.shared.presentFolder(note,at:folder)
    }
    @objc func revealBranch(_ item:NSMenuItem) {
        guard let node = targetBranch(item) else { return }
        NSWorkspace.shared.activateFileViewerSelecting([node.url])
    }
    @objc func copyBranch(_ item:NSMenuItem) { copyBranchPath(item,to:.general) }
    func copyBranchPath(_ item:NSMenuItem,to board:NSPasteboard) {
        guard let node = targetBranch(item) else { return }
        // AppKit may enumerate /var through /private/var. The outline
        // hierarchy, not a spelling of the absolute path, defines the root.
        var names:[String] = []
        if item.tag == 1 {
            var current:Branch? = node
            while let entry = current, entry !== root {
                names.append(entry.url.lastPathComponent)
                current = tree.parent(forItem:entry) as? Branch
            }
        }
        let text = item.tag == 1 ? names.reversed().joined(separator:"/") : node.url.path
        guard !text.isEmpty else { return }
        board.clearContents()
        board.setString(text,forType:.string)
    }
}
