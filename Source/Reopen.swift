import Cocoa

final class ClosedFiles:NSObject,NSMenuItemValidation {
    private struct Record {
        let url:URL
        let date:Date?
        let state:Workspace.Entry?
    }
    private var stack:[Record] = []
    private(set) var opening = false
    var count:Int { stack.count }
    func clear() { stack.removeAll() }
    func remember(_ note:Note) {
        guard !liveMode, !docs.restoringSession, note.sharing == nil,
              let url = note.localFile, note.editor != nil,
              docs.documents.contains(where:{ $0 === note }) else { return }
        stack.removeAll { $0.url == url }
        // Never retain a document, its text or an unbounded bookmark list.
        let state = note.bookmarks.count <= 4096 ? Workspace.Entry(note) : nil
        stack.append(Record(url:url,date:note.fileModificationDate,state:state))
        if stack.count > 20 { stack.removeFirst() }
    }
    func validateMenuItem(_ item:NSMenuItem) -> Bool {
        !liveMode && !stack.isEmpty && !opening && !docs.restoringSession
    }
    @objc func reopenClosed(_ sender:Any?) {
        guard !liveMode, !opening, !docs.restoringSession else { return }
        while let record = stack.popLast() {
            guard docs.document(for:record.url) == nil, Workspace.isLocalItem(record.url.path) else { continue }
            opening = true
            docs.openDocument(withContentsOf:record.url,display:true) { [weak self] document,existing,error in
                defer { self?.opening = false }
                guard let note = document as? Note else {
                    if let error { NSApp.presentError(error) }
                    return
                }
                guard !existing, let date = record.date, date == note.fileModificationDate,
                      let state = record.state else { return }
                do { try state.apply(note) }
                catch { note.statusMessage(ui("文件已打开，未恢复原位置","Opened without restoring position.")) }
            }
            return
        }
        NSSound.beep()
    }
}
