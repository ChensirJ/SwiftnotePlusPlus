import Cocoa
import UniformTypeIdentifiers

// File operations are deliberately separate from the editor's execution path.
// Use stable action IDs; never deserialize Objective-C selectors from a file.
struct MacroFile:Codable {
    struct Action:Codable {
        let type:String
        let value:String
        var modifiers:Int = 0
    }
    let version:Int
    let mode:Int
    let actions:[Action]
    static let maxBytes = 1024*1024
    static let commandNames = [
        "forward","back","left","right","up","down","wordLeft","wordRight","wordForward","wordBack",
        "lineStart","lineEnd","leftEdge","rightEdge","paragraphStart","paragraphEnd",
        "selectLeft","selectRight","selectUp","selectDown","selectWordLeft","selectWordRight",
        "backspace","delete","eraseWordLeft","eraseWordRight","newline","tab","backtab"
    ]
    static let commands:[String:String] = Dictionary(uniqueKeysWithValues:zip(commandNames,MacroTape.commandList))
    static let invalid = SearchProblem(ui("无效或不支持的宏文件，未载入","Invalid or unsupported macro. Nothing loaded."))
    var modeTitle:String { ["macOS","Vim","Emacs"][mode] }
    init(_ item:MacroTape.Recording) throws {
        version = 1
        mode = item.mode
        actions = try item.steps.map { step in
            switch step {
            case .text(let s): return Action(type:"text",value:s)
            case .command(let s):
                guard let key = Self.commands.first(where:{$0.value == s})?.key else { throw Self.invalid }
                return Action(type:"moveOrEdit",value:key)
            case .escape: return Action(type:"escape",value:"")
            case .vim(let key): return Action(type:"vim",value:key)
            case .emacs(let key,let flags,_):
                let bits = (flags.contains(.control) ? 1 : 0) | (flags.contains(.option) ? 2 : 0)
                return Action(type:"emacs",value:key,modifiers:bits)
            }
        }
        _ = try recording()
    }
    func recording() throws -> MacroTape.Recording {
        guard version == 1,(0...2).contains(mode),(1...2048).contains(actions.count) else { throw Self.invalid }
        var steps:[MacroTape.Step] = []
        var units = 0, typed = 0
        for a in actions {
            let s = a.value
            units += s.utf16.count
            guard !s.utf8.contains(0),units <= 131072 else { throw Self.invalid }
            guard a.type == "emacs" || a.modifiers == 0 else { throw Self.invalid }
            switch a.type {
            case "text":
                typed += s.utf16.count
                guard !s.isEmpty,typed <= 65536 else { throw Self.invalid }
                steps.append(.text(s))
            case "moveOrEdit":
                guard let command = Self.commands[s],MacroTape.commands.contains(command) else { throw Self.invalid }
                steps.append(.command(command))
            case "escape":
                guard mode == 1,s.isEmpty else { throw Self.invalid }
                steps.append(.escape)
            case "vim":
                guard mode == 1,s.count == 1,s.utf16.count <= 32,!s.unicodeScalars.contains(where:CharacterSet.controlCharacters.contains) else { throw Self.invalid }
                steps.append(.vim(s))
            case "emacs":
                guard mode == 2,(1...3).contains(a.modifiers),s.count == 1,
                      ((a.modifiers == 1 && "abdefghknoptuwy @".contains(s)) || (a.modifiers == 2 && "fbdwy<>ulct^{}hmi0123456789- \\".contains(s)) || (a.modifiers == 3 && "fbk ".contains(s))) else { throw Self.invalid }
                var mods:NSEvent.ModifierFlags = []
                if a.modifiers & 1 != 0 { mods.insert(.control) }
                if a.modifiers & 2 != 0 { mods.insert(.option) }
                steps.append(.emacs(s,mods,0))
            default: throw Self.invalid
            }
        }
        return MacroTape.Recording(mode:mode,steps:steps)
    }
    static func read(_ url:URL) throws -> MacroFile {
        guard url.isFileURL,Workspace.isLocalItem(url.path) else { throw invalid }
        let f = try FileHandle(forReadingFrom:url)
        defer { try? f.close() }
        guard let data = try f.read(upToCount:maxBytes+1),data.count <= maxBytes else { throw invalid }
        let file = try JSONDecoder().decode(Self.self,from:data)
        _ = try file.recording()
        return file
    }
    func save(_ url:URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted,.sortedKeys]
        let data = try encoder.encode(self)
        guard data.count <= Self.maxBytes else { throw Self.invalid }
        try data.write(to:url,options:.atomic)
    }
    var preview:String {
        actions.enumerated().map { i,a in
            let flags = (a.modifiers & 1 == 1 ? "C-":"") + (a.modifiers & 2 == 2 ? "M-":"")
            return "\(i+1).  \(a.type)   \(flags)\(a.value.debugDescription)"
        }.joined(separator:"\n")
    }
}

extension Editor {
    func latestMacro() throws -> MacroFile {
        guard tape.recording == nil,let recording = tape.slots[tape.last] else { throw SearchProblem(ui("请先录制并停止，或载入宏。","Stop recording or load a macro first.")) }
        return try MacroFile(recording)
    }
    @objc func saveTape(_ sender:Any?) {
        do {
            let file = try latestMacro()
            let panel = NSSavePanel()
            panel.nameFieldStringValue = "Macro.snmacro"
            panel.message = ui("\(file.modeTitle) · \(file.actions.count) 步。输入文字会以明文保存，请勿包含敏感信息。","\(file.modeTitle) · \(file.actions.count) steps. Typed text is saved in plain text. Avoid sensitive data.")
            if let type = UTType(filenameExtension:"snmacro") { panel.allowedContentTypes = [type] }
            panel.begin { result in
                guard result == .OK,let url = panel.url else { return }
                do {
                    guard url.pathExtension == "snmacro",docs.document(for:url) == nil else { throw SearchProblem(ui("请选择未打开的 .snmacro 文件","Select a .snmacro file not open in the editor.")) }
                    try file.save(url)
                } catch { NSApp.presentError(error) }
            }
        } catch { NSApp.presentError(error) }
    }
    @objc func inspectTape(_ sender:Any?) {
        do { previewMacro(try latestMacro(),loading:false) } catch { NSApp.presentError(error) }
    }
    @objc func loadTape(_ sender:Any?) {
        guard tape.recording == nil else { NSSound.beep(); return }
        let panel = NSOpenPanel()
        panel.title = ui("载入宏","Load Macro")
        if let type = UTType(filenameExtension:"snmacro") { panel.allowedContentTypes = [type] }
        panel.begin { [weak self] result in
            guard result == .OK,let url = panel.url,let self,self.window != nil else { return }
            do { self.previewMacro(try MacroFile.read(url),loading:true) }
            catch { NSApp.presentError(error) }
        }
    }
    func installMacro(_ file:MacroFile) throws {
        guard mode == file.mode,tape.recording == nil,!tape.playing else { throw SearchProblem(ui("请先切换到对应键位并停止录制。","Switch key bindings and stop recording first.")) }
        let item = try file.recording()
        tape.slots["loaded"] = item
        tape.last = "loaded"
        (delegate as? Note)?.statusMessage(ui("已载入 \(item.steps.count) 步 · ⇧⌘R 回放，⌘Z 撤销","Loaded \(item.steps.count) steps · ⇧⌘R to replay, ⌘Z to undo"))
    }
    func makeMacroPreview(_ file:MacroFile,loading:Bool) -> NSAlert {
        let alert = NSAlert()
        alert.messageText = ui("\(file.modeTitle) · \(file.actions.count) 步","\(file.modeTitle) · \(file.actions.count) steps")
        let compatible = file.mode == mode
        alert.informativeText = !loading ? ui("当前文档的上次录制","Last recording in this document") : compatible ?
            ui("请核对动作。载入不会立即执行，回放可能改变或删除文本。","Review actions before replay. Loading does not execute them. Replay may change or delete text.") :
            ui("键位不同。请先切换到 \(file.modeTitle)，再载入。","Switch to \(file.modeTitle) before loading.")
        let sc = NSTextView.scrollableTextView()
        sc.frame = NSRect(x:0,y:0,width:420,height:220)
        if let view = sc.documentView as? NSTextView {
            view.font = .monospacedSystemFont(ofSize:13,weight:.regular)
            view.isEditable = false
            view.string = file.preview
        }
        alert.accessoryView = sc
        alert.addButton(withTitle:loading && compatible ? ui("仅载入","Load Only"):ui("关闭","Close"))
        if loading && compatible { alert.addButton(withTitle:ui("取消","Cancel")) }
        return alert
    }
    func previewMacro(_ file:MacroFile,loading:Bool) {
        let alert = makeMacroPreview(file,loading:loading)
        if alert.runModal() == .alertFirstButtonReturn && loading && file.mode == mode {
            do { try installMacro(file) } catch { NSApp.presentError(error) }
        }
    }
}
