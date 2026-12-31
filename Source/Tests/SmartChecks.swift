import Cocoa

func testSmartHighlight() throws {
    for (lang,word,other) in [(Language.vim,"s:name","g:name s:name#extra"),(.lisp,"my-name","my-name? x-my-name"),(.swift,"名称","名称2 旧名称"),(.java,"$id","x$id $id_"),(.swift,"foo","Foo foobar 𐐀foo foo𐐀")] {
        let source = (word+" "+other+" 🙂 "+word) as NSString
        let spans = SmartHighlight.occurrences(in:source,selection:source.range(of:word),
            visible:NSRange(location:0,length:source.length),language:lang)
        verify(spans == [source.range(of:word,options:.backwards)])
    }
    let large = ("title "+String(repeating:"title ",count:200000)+"title") as NSString
    let last = NSRange(location:large.length-5,length:5)
    let tail = SmartHighlight.occurrences(in:large,selection:NSRange(location:0,length:5),
        visible:NSRange(location:last.location+2,length:3),language:.swift)
    verify(tail == [last])
    let doc = Note()
    doc.makeWindowControllers()
    defer { doc.close() }
    let t = doc.editor!
    doc.language = .swift
    let sample = """
    struct Notebook {
        let title: String
        let subtitle: String

        func preview() {
            print(title, subtitle)
            print(title.uppercased())
        }
    }
    """
    t.string = sample
    t.undoManager?.removeAllActions()
    let rev = doc.revision
    let original = try doc.data(ofType:"public.text")
    let selection = t.backing.range(of:"title")
    t.setSelectedRange(selection)
    doc.paint()
    verify(t.occurrences.count == 2)
    let root = t.window!.contentView!
    root.layoutSubtreeIfNeeded()
    let crop = NSRect(x:0,y:root.bounds.height-240,width:610,height:240)
    func capture() -> Data {
        let rep = root.bitmapImageRepForCachingDisplay(in:crop)!
        root.cacheDisplay(in:crop,to:rep)
        return rep.representation(using:.png,properties:[:])!
    }
    let on = capture()
    if let path = ProcessInfo.processInfo.environment["SN_SMART"] {
        try on.write(to:URL(fileURLWithPath:path))
    }
    doc.toggleSmartHighlight(nil)
    verify(t.occurrences.isEmpty && capture() != on)
    doc.toggleSmartHighlight(nil)
    verify(t.occurrences.count == 2)
    t.setSelectedRange(NSRange(location:selection.location,length:3))
    verify(t.occurrences.isEmpty)
    let after = try doc.data(ofType:"public.text")
    verify(after == original && doc.revision == rev && t.undoManager?.canUndo == false)
    print("PASS SMART visible only, token boundaries, Vim, Lisp, Java, Unicode, render, no edits")
}
