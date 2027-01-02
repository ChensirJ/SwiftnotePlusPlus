import Cocoa
import UniformTypeIdentifiers

struct Workspace:Codable {
    static let preference = "RestoreOnLaunch"
    static let storage = "LastWorkspace.v1"
    static var enabled:Bool { UserDefaults.standard.bool(forKey:preference) }
    static var previous:Workspace? {
        guard enabled,let data = UserDefaults.standard.data(forKey:storage),
              let w = try? decode(data), !w.entries.isEmpty else { return nil }
        return w
    }
    struct Entry:Codable {
        let path:String
        let folder:String?
        let autoSuggest:Bool?
        let autoBrackets:Bool?
        let indentation:Indentation?
        let mode:Int
        let language:String
        let wrap:Bool
        let smartHighlight:Bool?
        let invisibles:Bool?
        let numbers:Bool
        let zoom:Int
        let page:Int
        let start:Int
        let length:Int
        let marks:[Int]
        init?(_ note:Note) {
            guard let url = note.fileURL, url.isFileURL, let t = note.editor,
                  !note.isDocumentEdited, note.pages?.dirty != true, note.sharing == nil else { return nil }
            path = url.path
            folder = note.explorer.flatMap { $0.isHidden ? nil : $0.root.url.path }
            autoSuggest = t.autoSuggest
            autoBrackets = t.autoBrackets
            indentation = t.indentation
            mode = t.mode
            language = note.language.rawValue
            wrap = t.textContainer?.widthTracksTextView ?? true
            smartHighlight = t.smartHighlight
            invisibles = t.showInvisibles
            numbers = !note.gutter.isHidden
            zoom = Int(t.font?.pointSize ?? 15)
            page = note.pages?.current ?? 0
            let r = t.selectedRange()
            start = r.location; length = r.length
            marks = note.bookmarks.sorted()
        }
        func apply(_ note:Note) throws {
            guard !note.isDocumentEdited, note.sharing == nil, let t = note.editor,
                  note.fileURL?.path == path, !t.hasMarkedText() else { return }
            if let pages = note.pages { try note.showPage(min(page,pages.count-1)) }
            note.language = Language(rawValue:language) ?? .automatic
            t.smartHighlight = smartHighlight ?? true
            t.showInvisibles = invisibles ?? false
            t.autoSuggest = autoSuggest ?? false
            t.autoBrackets = autoBrackets ?? false
            t.typedPairs.removeAll()
            if let indentation { t.indentation = indentation }
            note.switchMode(mode)
            if let folder, Workspace.isLocalItem(folder,directory:true) {
                note.showFolder(URL(fileURLWithPath:folder,isDirectory:true))
            }
            if note.gutter.isHidden == numbers { note.toggleNumbers(nil) }
            if t.textContainer?.widthTracksTextView != wrap { note.toggleWrap(nil) }
            let delta = CGFloat(zoom)-(t.font?.pointSize ?? 15)
            if delta != 0 { note.zoom(delta) }
            let text = t.backing
            func safe(_ index:Int) -> Int {
                if index >= text.length { return text.length }
                if index > 0 && text.character(at:index-1) == 13 && text.character(at:index) == 10 { return index-1 }
                return text.rangeOfComposedCharacterSequence(at:index).location
            }
            let target = t.span(safe(start),safe(start+length))
            note.bookmarks = Set(marks.filter { $0 <= text.length }.map { t.row(at:safe($0)).start })
            t.setSelectedRange(target)
            t.scrollRangeToVisible(target)
            note.update(); note.schedule()
        }
    }
    let version:Int
    let entries:[Entry]
    let active:Int
    static func capture() -> Workspace {
        var ordered:[Note] = []
        for window in NSApp.orderedWindows {
            guard window.windowController?.document is Note else { continue }
            for w in window.tabbedWindows ?? [window] {
                if let note = w.windowController?.document as? Note, !ordered.contains(note) { ordered.append(note) }
            }
        }
        for case let note as Note in docs.documents where !ordered.contains(note) { ordered.append(note) }
        let entries = ordered.compactMap(Entry.init)
        let front = (NSApp.mainWindow?.windowController?.document as? Note)?.fileURL?.path
        return Workspace(version:1,entries:entries,active:entries.firstIndex { $0.path == front } ?? 0)
    }
    static func validPath(_ path:String) -> Bool {
        path.hasPrefix("/") && !path.hasPrefix("//") && path.utf8.count < 4096 &&
        !path.unicodeScalars.contains { CharacterSet.controlCharacters.contains($0) || (0x202A...0x202E).contains($0.value) }
    }
    static func isLocalItem(_ path:String,directory:Bool = false) -> Bool {
        guard validPath(path),let attrs = try? FileManager.default.attributesOfItem(atPath:path) else { return false }
        return attrs[.type] as? FileAttributeType == (directory ? .typeDirectory : .typeRegular)
    }
    func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys,.prettyPrinted,.withoutEscapingSlashes]
        let data = try encoder.encode(self)
        _ = try Self.decode(data)
        return data
    }
    static func decode(_ data:Data) throws -> Workspace {
        guard data.count <= 2*1024*1024 else { throw SearchProblem(ui("会话文件超过 2 MiB","Session exceeds 2 MiB")) }
        let w = try JSONDecoder().decode(Self.self,from:data)
        guard w.version == 1, w.entries.count <= 128,
              w.entries.indices.contains(w.active) || (w.entries.isEmpty && w.active == 0),
              Set(w.entries.map(\.path)).count == w.entries.count else { throw SearchProblem(ui("会话格式错误或超过 128 份文件","Invalid session or more than 128 files")) }
        for e in w.entries {
            guard [2,4,8].contains(e.indentation?.width ?? 4),validPath(e.path),e.folder.map(validPath) ?? true,
                  (0...2).contains(e.mode),(9...48).contains(e.zoom),
                  (0...Int(Int32.max)).contains(e.page),e.start >= 0,e.length >= 0,
                  e.start <= Int.max-e.length,e.marks.count <= 10000,e.marks.allSatisfy({$0 >= 0}) else {
                throw SearchProblem(ui("会话路径、书签数量或编辑器状态无效","Invalid path, bookmark count or editor state"))
            }
        }
        return w
    }
}

extension Documents {
    @objc func toggleRestore(_ item:NSMenuItem) {
        let enabled = !Workspace.enabled
        UserDefaults.standard.set(enabled,forKey:Workspace.preference)
        if !enabled { UserDefaults.standard.removeObject(forKey:Workspace.storage) }
        item.state = enabled ? .on:.off
    }
    @objc func exportWorkspace(_ sender:Any?) {
        let w = Workspace.capture()
        guard !w.entries.isEmpty else { NSApp.presentError(SearchProblem(ui("请先保存文件。会话不包含未保存或共享中的文档。","Save files first. Unsaved or shared documents are excluded."))); return }
        let p = NSSavePanel()
        p.nameFieldStringValue = "Workspace.snworkspace"
        p.message = ui("保存 \(w.entries.count) 份文档的路径和界面状态，不含正文。跳过未保存或共享中的文档。","Save paths and view state for \(w.entries.count) documents, not their contents. Unsaved or shared documents are skipped.")
        if let type = UTType(filenameExtension:"snworkspace") { p.allowedContentTypes = [type] }
        p.begin { result in
            guard result == .OK,let url = p.url else { return }
            do {
                guard url.pathExtension == "snworkspace", self.document(for:url) == nil else {
                    throw SearchProblem(ui("请选择未在编辑器打开的 .snworkspace 文件","Choose a .snworkspace file not open in the editor."))
                }
                try w.encoded().write(to:url,options:.atomic)
            } catch { NSApp.presentError(error) }
        }
    }
    @objc func importWorkspace(_ sender:Any?) {
        let p = NSOpenPanel()
        p.title = ui("载入会话","Load Session")
        if let type = UTType(filenameExtension:"snworkspace") { p.allowedContentTypes = [type] }
        p.begin { result in
            guard result == .OK, let url = p.url else { return }
            do {
                guard Workspace.isLocalItem(url.path) else { throw SearchProblem(ui("请选择普通会话文件","Choose a regular session file.")) }
                let handle = try FileHandle(forReadingFrom:url)
                defer { try? handle.close() }
                let w = try Workspace.decode(handle.read(upToCount:2*1024*1024+1) ?? Data())
                guard !w.entries.isEmpty else { throw SearchProblem(ui("会话中没有文件","Empty session")) }
                let alert = NSAlert()
                alert.messageText = ui("载入 \(w.entries.count) 份文档？","Load \(w.entries.count) documents?")
                alert.informativeText = ui("请核对文件与目录。不会关闭已有标签，也不会恢复 MCP 共享。","Check files and folders. Existing tabs stay open and MCP sharing stays off.")
                let list = NSTextView.scrollableTextView()
                list.frame = NSRect(x:0,y:0,width:450,height:170)
                if let text = list.documentView as? NSTextView {
                    text.isEditable = false
                    text.string = w.entries.map { entry in entry.path + (entry.folder.map { ui("\n  目录：","\n  Folder: ")+$0 } ?? "") }.joined(separator:"\n")
                }
                alert.accessoryView = list
                alert.addButton(withTitle:ui("载入","Load"))
                alert.addButton(withTitle:ui("取消","Cancel"))
                if alert.runModal() == .alertFirstButtonReturn { self.restore(w) }
            } catch { NSApp.presentError(error) }
        }
    }
    func restore(_ w:Workspace,completion:((Int)->Void)? = nil) {
        guard !restoringSession else { return }
        restoringSession = true
        var front:Note?
        var skipped = 0
        func step(_ i:Int) {
            guard i < w.entries.count else {
                restoringSession = false
                front?.showWindows()
                front?.editor.window?.makeKeyAndOrderFront(nil)
                if let completion { completion(skipped); return }
                if documents.isEmpty { newDocument(nil) }
                if skipped > 0 { (currentDocument as? Note)?.statusMessage(ui("会话：跳过 \(skipped) 份不可用的文件","Session: skipped \(skipped) unavailable files")) }
                return
            }
            let entry = w.entries[i]
            guard Workspace.isLocalItem(entry.path) else { skipped += 1; step(i+1); return }
            openDocument(withContentsOf:URL(fileURLWithPath:entry.path),display:true) { doc,existing,_ in
                if let note = doc as? Note {
                    if !existing {
                        do { try entry.apply(note) } catch { skipped += 1 }
                    }
                    if i == w.active { front = note }
                } else { skipped += 1 }
                DispatchQueue.main.async { step(i+1) }
            }
        }
        step(0)
    }
}
