import Cocoa

enum FileLocation:Int,CaseIterable {
    case path, name, folder, point
    var title:String {
        switch self {
        case .path: return ui("复制完整路径","Copy File Path")
        case .name: return ui("复制文件名","Copy File Name")
        case .folder: return ui("复制所在文件夹路径","Copy Folder Path")
        case .point: return ui("复制路径与行列号","Copy Path with Line and Column")
        }
    }
}

extension Note {
    var localFile:URL? {
        guard let url = fileURL, url.isFileURL, url.path.hasPrefix("/") else { return nil }
        return url
    }
    func canCopyLocation(_ item:NSMenuItem) -> Bool {
        guard let kind = FileLocation(rawValue:item.tag), localFile != nil else { return false }
        return kind != .point || (pages == nil && editor != nil && editor.multi.isEmpty && editor.selectedRanges.count == 1)
    }
    @discardableResult func copyLocation(_ item:NSMenuItem,to board:NSPasteboard) -> Bool {
        guard canCopyLocation(item), let kind = FileLocation(rawValue:item.tag), let url = localFile else { return false }
        let text:String
        switch kind {
        case .path: text = url.path
        case .name: text = url.lastPathComponent
        case .folder: text = url.deletingLastPathComponent().path
        case .point:
            let (line,column) = position(editor.selectedRange().location)
            text = "\(url.path):\(line):\(column)"
        }
        board.clearContents()
        return board.setString(text,forType:.string)
    }
    @objc func copyFileLocation(_ item:NSMenuItem) {
        if !copyLocation(item,to:.general) { NSSound.beep() }
    }
    @objc func revealFile(_ sender:Any?) {
        guard let url = localFile, FileManager.default.fileExists(atPath:url.path) else {
            statusMessage(ui("文件已移动或不存在","File moved or missing."))
            return
        }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }
}
