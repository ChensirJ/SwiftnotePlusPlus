import Cocoa

/// Some script and dotfile types resolve to public.data or a dynamic UTI.
/// Route explicit file opens to our text decoder without claiming all data
/// types system-wide in Launch Services.
final class Documents: NSDocumentController {
    let closedFiles = ClosedFiles()
    let saveAll = SaveAll()
    override func clearRecentDocuments(_ sender:Any?) {
        closedFiles.clear()
        super.clearRecentDocuments(sender)
    }
    override func noteNewRecentDocumentURL(_ url:URL) {
        if !liveMode { super.noteNewRecentDocumentURL(url) }
    }
    var restoringSession = false
    override func typeForContents(of url: URL) throws -> String {
        let detected = try super.typeForContents(of: url)
        if documentClass(forType: detected) != nil { return detected }
        return "public.plain-text"
    }

    @objc func selectFiles(_ sender: Any?) {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.showsHiddenFiles = true
        panel.title = ui("打开文本文件","Open Text Files")
        panel.begin { [weak self] result in
            guard result == .OK else { return }
            for url in panel.urls {
                self?.openDocument(withContentsOf:url,display:true) { _,_,error in
                    if let error { NSApp.presentError(error) }
                }
            }
        }
    }
}

extension Documents:NSMenuDelegate {
    func menuNeedsUpdate(_ menu:NSMenu) {
        populateRecent(menu,urls:recentDocumentURLs)
    }

    func populateRecent(_ menu:NSMenu,urls:[URL]) {
        menu.removeAllItems()
        let files = urls.filter { $0.isFileURL }
        let names = Dictionary(grouping:files,by:{ $0.lastPathComponent })
        for url in files {
            let name = url.lastPathComponent
            let duplicate = (names[name]?.count ?? 0) > 1
            let title = duplicate ? name + " — " + (url.deletingLastPathComponent().path as NSString).abbreviatingWithTildeInPath : name
            let item = menu.bind(title,"openRecentFile:","",self)
            item.representedObject = url
            item.toolTip = url.path
        }
        if files.isEmpty {
            menu.addItem(withTitle:ui("没有最近使用的文件","No Recent Files"),action:nil,keyEquivalent:"").isEnabled = false
        }
        if !files.isEmpty || closedFiles.count > 0 {
            menu.addItem(.separator())
            _ = menu.bind(ui("清除菜单","Clear Menu"),"clearRecentDocuments:","",self)
        }
    }

    @objc func openRecentFile(_ sender:NSMenuItem) {
        guard let url = sender.representedObject as? URL, url.isFileURL else { return }
        openDocument(withContentsOf:url,display:true) { _,_,error in
            if let error { NSApp.presentError(error) }
        }
    }
}
