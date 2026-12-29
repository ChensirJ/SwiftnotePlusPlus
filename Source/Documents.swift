import Cocoa

/// Some script and dotfile types resolve to public.data or a dynamic UTI.
/// Route explicit file opens to our text decoder without claiming all data
/// types system-wide in Launch Services.
final class Documents: NSDocumentController {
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
