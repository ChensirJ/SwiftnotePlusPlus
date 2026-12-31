import Cocoa

// Semantic editor actions, never global keyboard events or serialized selectors.
final class MacroTape {
    enum Step {
        case text(String), command(String), vim(String), escape
        case emacs(String,NSEvent.ModifierFlags,UInt16)
    }
    struct Recording { let mode:Int; var steps:[Step] = [] }
    var slots:[String:Recording] = [:]
    var recording:String?
    var last = ""
    var draft:[Step] = []
    var units = 0
    var playing = false
    var fromKeyboard = false
    var commandDepth = 0
    var error = false
    var status:String {
        if let recording { return "● REC \(recording) · \(draft.count)  " }
        return ""
    }
    func cancel() { recording = nil; draft = []; units = 0 }
    static let commands = Set(commandList)
    static let commandList = [
        "moveForward:","moveBackward:","moveLeft:","moveRight:","moveUp:","moveDown:",
        "moveWordLeft:","moveWordRight:","moveWordForward:","moveWordBackward:",
        "moveToBeginningOfLine:","moveToEndOfLine:","moveToLeftEndOfLine:","moveToRightEndOfLine:",
        "moveToBeginningOfParagraph:","moveToEndOfParagraph:",
        "moveLeftAndModifySelection:","moveRightAndModifySelection:","moveUpAndModifySelection:",
        "moveDownAndModifySelection:","moveWordLeftAndModifySelection:","moveWordRightAndModifySelection:",
        "deleteBackward:","deleteForward:","deleteWordBackward:","deleteWordForward:",
        "insertNewline:","insertTab:","insertBacktab:"
    ]
}

extension Editor {
    func capture(_ step:MacroTape.Step) {
        guard tape.recording != nil, !tape.playing else { return }
        if case .text(let s) = step { tape.units += s.utf16.count }
        if tape.draft.count >= 2048 || tape.units > 65536 {
            tape.cancel(); refresh(); NSSound.beep(); return
        }
        tape.draft.append(step)
    }
    func beginTape(_ name:String) {
        if mode == 1 { vim.pending = ""; vim.count = 0; vim.outer = 0; vim.argument = nil }
        guard !tape.playing,tape.recording == nil,multi.isEmpty,!hasMarkedText(),!transforming,
              !(mode == 1 && (vim.insert || vim.anchor != nil)) else { NSSound.beep(); return }
        tape.cancel()
        tape.recording = name
        refresh()
    }
    func finishTape() {
        guard let name = tape.recording else { return }
        if !tape.draft.isEmpty {
            tape.slots[name] = .init(mode:mode,steps:tape.draft)
            tape.last = name
        }
        tape.cancel()
        refresh()
    }
    @objc func switchRecording(_ sender:Any?) {
        if tape.recording != nil { finishTape() } else { beginTape("•") }
    }
    @objc func discardMacros(_ sender:Any?) {
        tape.cancel(); tape.slots.removeAll(); tape.last = ""; refresh()
    }
    @objc func playRecording(_ sender:Any?) { replay(tape.last,count:1) }
    @objc func repeatRecording(_ sender:Any?) {
        guard tape.recording == nil,let recorded = tape.slots[tape.last] else { NSSound.beep(); return }
        let limit = min(999,10000/max(1,recorded.steps.count))
        let alert = NSAlert()
        alert.messageText = ui("重复宏（1 – \(limit)）","Repeat Macro (1–\(limit))")
        alert.informativeText = ui("在当前文档从光标处开始执行，⌘Z 一次撤销。","Starts at the cursor. Undo all steps with ⌘Z.")
        let field = NSTextField(frame:NSRect(x:0,y:0,width:200,height:26))
        field.integerValue = min(limit,2)
        alert.accessoryView = field
        alert.window.initialFirstResponder = field
        alert.addButton(withTitle:ui("执行","Run"))
        alert.addButton(withTitle:ui("取消","Cancel"))
        if alert.runModal() == .alertFirstButtonReturn,let n = Int(field.stringValue) { replay(tape.last,count:n) }
    }

    func replay(_ name:String,count:Int) {
        guard !tape.playing,tape.recording == nil, multi.isEmpty,isEditable,!hasMarkedText(),!transforming,
              let item = tape.slots[name], item.mode == mode,!item.steps.isEmpty,
              (1...999).contains(count), count*item.steps.count <= 10000,
              !(mode == 1 && (vim.insert || vim.anchor != nil)),let undo = undoManager else { NSSound.beep(); return }
        let oldLength = backing.length
        tape.playing = true; tape.last = name; tape.error = false
        breakUndoCoalescing()
        undo.beginUndoGrouping()
        let start = DispatchTime.now().uptimeNanoseconds
        defer {
            breakUndoCoalescing()
            undo.setActionName(ui("回放宏","Replay Macro"))
            undo.endUndoGrouping()
            tape.playing = false
            emacs.argument = EmacsArgument()
            refresh()
            if tape.error { (delegate as? Note)?.statusMessage(ui("宏已中断：状态变化或超出限制。已执行的编辑可用 ⌘Z 撤销。","Macro stopped due to a state change or limit. Undo edits with ⌘Z.")) }
        }
        for _ in 0..<count {
            for step in item.steps {
                if tape.error || backing.length-oldLength > 4*1024*1024 || DispatchTime.now().uptimeNanoseconds-start > 1_500_000_000 {
                    tape.error = true; return
                }
                switch step {
                case .text(let s):
                    guard mode != 1 || vim.insert else { tape.error = true; return }
                    insertText(s,replacementRange:selectedRange())
                case .command(let s):
                    guard MacroTape.commands.contains(s) else { tape.error = true; return }
                    doCommand(by:NSSelectorFromString(s))
                case .vim(let key):
                    guard !vim.insert, vimMacroKey(key) else { tape.error = true; return }
                    normal(key)
                case .escape:
                    leaveSelection(); vim.reset(); breakUndoCoalescing()
                case .emacs(let key,let flags,let code):
                    guard !emacs.chord, key != "x" else { tape.error = true; return }
                    _ = emacsKey(key,mods:flags,code:code)
                }
            }
        }
    }
    // A bare u would undo unrelated edits, but gu and Visual u are case commands.
    private func vimMacroKey(_ key:String) -> Bool {
        if vim.argument != nil { return true }
        if key == "u" { return vim.anchor != nil || vim.pending == "g" || vim.pending == "gu" }
        return ![":","/","?","@","q","n","N"].contains(key)
    }
    func vimTape(_ key:String,count:Int) -> Bool {
        if tape.playing { return false }
        if vim.pending == "q" || vim.pending == "@" {
            let action = vim.pending
            vim.reset()
            if action == "@" && key == "@" { replay(tape.last,count:count); return true }
            guard key.utf8.count == 1,let c = key.utf8.first,(97...122).contains(c) else { NSSound.beep(); return true }
            if action == "q" { beginTape(key) } else { replay(key,count:count) }
            return true
        }
        if vim.argument == nil && vim.pending.isEmpty && (key == "q" || key == "@") {
            if key == "q" && tape.recording != nil { finishTape() }
            else if tape.recording == nil { vim.pending = key }
            else { NSSound.beep() }
            return true
        }
        if vimMacroKey(key) { capture(.vim(key)) }
        return false
    }
}
