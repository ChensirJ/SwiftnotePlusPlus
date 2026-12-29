import Cocoa
func testCompletion() throws {
    let d = Note()
    d.makeWindowControllers()
    defer { d.close() }
    let t = d.editor!
    func setup(_ lang:Language,_ s:String) {
        d.language = lang
        t.string = s
        t.cursor(t.backing.length)
        t.undoManager?.removeAllActions()
    }
    func request() throws -> CompletionRequest {
        guard let request = CompletionRequest(t,automatic:false) else { throw SearchProblem("No completion request") }
        return request
    }
    for (lang,src,word) in [(Language.swift,"private fu","func"),(.swift,"let 项目名称 = 1\n项目","项目名称"),
                            (.vim,"function! s:Render()\ns:Re","s:Render"),(.lisp,"(defun read-data (x))\n(read-","read-data"),
                            (.js,"const $view = 0; $v","$view"),(.python,"clas","class")] {
        setup(lang,src)
        let items = try request().matches()
        if !items.contains(where:{$0.word == word}) { print("COMP missing",word,items) }
        verify(items.contains { $0.word == word })
    }
    setup(.swift,"var newValue = 1\nnew")
    let stale = try request()
    t.cursor(0)
    t.presentSuggestions(stale,stale.matches(),backward:false)
    verify(t.suggestions == nil)
    t.string = "abc"
    verify(!stale.valid(t))
    setup(.swift,"let otherValue = 1\noth")
    t.setPoints([t.span(0,0),t.span(t.backing.length,t.backing.length)])
    verify(CompletionRequest(t,automatic:false) == nil)
    t.endMulti()
    let demo = """
    // Swiftnote++  ·  代码补全
    struct Notebook {
        let noteTitle: String
        var noteCount: Int
        var notes: [String] = []

        func preview() {
            print(not
    """
    setup(.swift,demo)
    d.paint()
    let req = try request()
    let items = req.matches()
    verify(items.map(\.word) == ["notes","noteCount","noteTitle","Notebook"])
    t.presentSuggestions(req,items,backward:false)
    func key(_ s:String,_ code:UInt16,_ mods:NSEvent.ModifierFlags = []) {
        let e = NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:mods,timestamp:0,windowNumber:t.window!.windowNumber,context:nil,characters:s,charactersIgnoringModifiers:s,isARepeat:false,keyCode:code)!
        t.keyDown(with:e)
    }
    key("\u{f701}",125)
    verify(t.suggestions?.index == 1)
    if let path = ProcessInfo.processInfo.environment["SWIFTNOTE_COMPLETION_PREVIEW"],let root = t.window?.contentView {
        root.layoutSubtreeIfNeeded()
        let crop = NSRect(x:0,y:root.bounds.height-335,width:720,height:335)
        let rep = root.bitmapImageRepForCachingDisplay(in:crop)!
        root.cacheDisplay(in:crop,to:rep)
        try rep.representation(using:.png,properties:[ : ])!.write(to:URL(fileURLWithPath:path),options:.withoutOverwriting)
    }
    key("\t",48)
    verify(t.string.hasSuffix("print(noteCount") && t.suggestions == nil)
    t.undoManager?.undo()
    verify(t.string == demo)
    func wait() {
        let stop = Date().addingTimeInterval(2)
        while t.pendingCompletion != nil && Date() < stop { RunLoop.main.run(until:Date().addingTimeInterval(0.01)) }
    }
    d.switchMode(1)
    t.cursor(t.backing.length)
    t.vim.insert = true
    key("n",45,.control)
    wait()
    verify(t.suggestions?.index == 0)
    key("p",35,.control)
    verify(t.suggestions?.index == 3)
    key("\u{1b}",53)
    verify(t.suggestions == nil && t.vim.insert && t.string == demo)
    d.switchMode(0)
    setup(.swift,"let abcd = 1\na")
    t.autoSuggest = true
    key("b",11)
    wait()
    verify(t.suggestions?.entries.first?.word == "abcd")
    t.cursor(0)
    verify(t.suggestions == nil)
    t.cursor(6)
    verify(CompletionRequest(t,automatic:false) == nil)
    d.switchMode(2)
    setup(.lisp,"(defun read-data (x))\n(read-")
    key("/",44,.option)
    wait()
    verify(t.suggestions?.entries.first?.word == "read-data")
    key("\r",36)
    verify(t.string.hasSuffix("(read-data"))
    d.switchMode(0)
    setup(.swift,"let alternate = 1\nal")
    t.suggest(automatic:true)
    t.insertText("z",replacementRange:t.selectedRange())
    wait()
    verify(t.suggestions == nil && t.string.hasSuffix("alz"))
    print("PASS COMPLETE Swift Chinese Vimscript Lisp JS Python, nearest rank, stale + multi exclusion, arrow Tab undo, Vim Ctrl-N/P Esc, auto")
}
