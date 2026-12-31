import Cocoa

func testVimOptions() throws {
    let doc = Note()
    doc.makeWindowControllers()
    defer { doc.close() }
    doc.switchMode(1)
    let t = doc.editor!
    t.string = "if True:"
    t.cursor(8)
    t.undoManager?.removeAllActions()
    let revision = doc.revision
    func command(_ input:String) { t.executePrompt(input,vim:true,doc:doc) }
    command(" :set nonu nowrap list noai noet sw=8 ft=elisp ")
    verify(doc.gutter.isHidden && t.textContainer?.widthTracksTextView == false && t.showInvisibles)
    verify(!t.indentation.enabled && t.indentation.tabs && t.indentation.width == 8 && doc.active == .lisp)
    verify(t.tabAt(8).0 == "\t")
    verify(!doc.setVimOptions("nu wrap nolist ai et sw=4 ft=bad"))
    verify(!doc.setVimOptions("nu wrap sw=0"))
    verify(doc.gutter.isHidden && t.textContainer?.widthTracksTextView == false && t.showInvisibles)
    verify(!t.indentation.enabled && t.indentation.tabs && t.indentation.width == 8 && doc.active == .lisp)
    command("setlocal invnumber wrap! list! autoindent expandtab shiftwidth=2 filetype=python")
    verify(!doc.gutter.isHidden && t.textContainer?.widthTracksTextView == true && !t.showInvisibles)
    verify(t.indentation.enabled && !t.indentation.tabs && t.tabAt(8).0 == "  " && doc.active == .python)
    verify(t.indentationAt(8,split:false).0 == "\n  ")
    t.matches = [NSRange(location:0,length:2)]
    command(":noh")
    verify(t.matches.isEmpty)
    command("se ft=vim")
    verify(doc.active == .vim && doc.revision == revision && t.string == "if True:" && t.undoManager?.canUndo == false)
    print("PASS VIMSET prompt aliases, multi-option rollback, mode changes, indentation, view toggles, nohlsearch, unchanged text")
}
