import Cocoa

func testMacroFiles() throws {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+".snmacro")
    defer { try? FileManager.default.removeItem(at:url) }
    let d = Note()
    d.makeWindowControllers()
    defer { d.close() }
    let t = d.editor!
    let sample = try MacroFile.read(URL(fileURLWithPath:"Examples/Comment.snmacro"))
    let preview = t.makeMacroPreview(sample,loading:true)
    let body = (preview.accessoryView as? NSScrollView)?.documentView as? NSTextView
    verify(body?.isEditable == false && body?.string == sample.preview && sample.preview.contains("// "))
    verify(preview.buttons.map(\.title) == [ui("仅载入","Load Only"),ui("取消","Cancel")])
    t.string = "let value = 1"
    t.cursor(0)
    try t.installMacro(sample)
    verify(t.string == "let value = 1")
    t.playRecording(nil)
    verify(t.string == "// let value = 1")
    t.undoManager?.undo()
    verify(t.string == "let value = 1")
    t.discardMacros(nil)
    d.switchMode(1)
    verify(t.makeMacroPreview(sample,loading:true).buttons.map(\.title) == [ui("关闭","Close")])
    print("PASS SAMPLE Comment.snmacro AppKit preview text, buttons, no edit before playback, undo, incompatible mode")
    let cases:[(Int,[MacroTape.Step],String)] = [
        (0,[.command("moveRight:"),.text("🙂界")],"a🙂界b"),
        (1,[.vim("A"),.text("界"),.escape],"ab界"),
        (2,[.emacs("e",.control,14),.text("!")],"ab!")]
    for (mode,steps,result) in cases {
        let file = try MacroFile(.init(mode:mode,steps:steps))
        try file.save(url)
        let loaded = try MacroFile.read(url)
        verify(file.preview == loaded.preview)
        t.string = "ab"
        d.switchMode((mode+1)%3)
        verify((try? t.installMacro(loaded)) == nil)
        d.switchMode(mode)
        t.cursor(0)
        try t.installMacro(loaded)
        verify(t.string == "ab")
        t.playRecording(nil)
        verify(t.string == result)
        t.undoManager?.undo()
        verify(t.string == "ab")
        t.discardMacros(nil)
    }
    verify(MacroFile.commands.count == MacroTape.commands.count)
    for (type,value,mode) in [("moveOrEdit","saveDocument:",0),("moveOrEdit","terminate:",0),("shell","echo",0),("emacs","x",2),("text","abc",3),("vim","abc",1)] {
        let record:Object = ["version":1,"mode":mode,"actions":[["type":type,"value":value,"modifiers":0] as Object]]
        try JSONSerialization.data(withJSONObject:record).write(to:url)
        verify((try? MacroFile.read(url)) == nil)
    }
    try Data(repeating:32,count:MacroFile.maxBytes+1).write(to:url)
    verify((try? MacroFile.read(url)) == nil)
    verify((try? MacroFile(.init(mode:0,steps:Array(repeating:.text("a"),count:2049)))) == nil)
    verify((try? MacroFile(.init(mode:0,steps:[.text(String(repeating:"a",count:65536)),.text("b")]))) == nil)
    print("PASS MACROFILE save/load/preview/no auto-run/undo 3 modes, mismatched mode, invalid command, oversized file/input/step count")
}
