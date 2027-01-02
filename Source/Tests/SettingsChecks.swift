import Cocoa

func testSettings() throws {
    let prior = Interface.chinese
    defer { Interface.chinese = prior; EditorDefaults.store.removeObject(forKey:EditorDefaults.key) }
    let existing = Note()
    existing.makeWindowControllers()
    defer { existing.close() }
    let old = existing.editor!
    old.string = "untouched"
    let menu = applicationMenu.items.first { $0.action == #selector(Startup.openSettings(_:)) }
    verify(menu?.keyEquivalent == ",")
    EditorDefaults(mode:2,size:19,width:8,wrap:false,numbers:false,indent:false,tabs:true,suggest:true,smart:false,whitespace:true,preview:true).save()
    let panel = SettingsPanel()
    verify(panel.mode.indexOfSelectedItem == 2 && panel.size.indexOfSelectedItem == 10)
    let buttons = panel.window.contentView!.subviews.compactMap { $0 as? NSButton }
    let brackets = buttons.first { $0.title == ui("自动补全括号","Auto-close brackets") }!
    verify(brackets.state == .off && !EditorDefaults.load().brackets)
    verify(!buttons.contains { $0 !== brackets && $0.frame.intersects(brackets.frame) })
    brackets.performClick(nil)
    verify(EditorDefaults.load().brackets && !old.autoBrackets)
    panel.mode.selectItem(at:1)
    panel.save()
    let d = Note()
    d.language = .markdown
    d.makeWindowControllers()
    defer { d.close() }
    let t = d.editor!
    verify(t.autoBrackets)
    verify(t.mode == 1 && t.font?.pointSize == 19 && t.indentation.width == 8)
    verify(t.indentation.tabs && !t.indentation.enabled && t.autoSuggest && !t.smartHighlight && t.showInvisibles)
    verify(t.textContainer?.widthTracksTextView == false && d.gutter.isHidden && d.reader != nil)
    verify(old.mode == 0 && old.font?.pointSize == 15 && old.string == "untouched")
    panel.restore()
    verify(EditorDefaults.load() == EditorDefaults() && t.mode == 1)
    verify(brackets.state == .off && t.autoBrackets)
    print("PASS BRACKET DEFAULTS legacy v1, click, new tab, reset and frame")
    EditorDefaults(mode:99,size:999).save()
    verify(EditorDefaults.load() == EditorDefaults())
    panel.restore()
    if let path = ProcessInfo.processInfo.environment["SN_SETTINGS"] {
        for zh in [false,true] {
            Interface.chinese = zh
            let example = SettingsPanel()
            let w = example.window
            w.orderFront(nil)
            RunLoop.main.run(until:Date().addingTimeInterval(0.15))
            let root = w.contentView!.superview!
            root.layoutSubtreeIfNeeded()
            let views = w.contentView!.subviews
            let hint = views.compactMap { $0 as? NSTextField }.first { $0.stringValue.hasPrefix(ui("自动保存","Saved automatically")) }!
            let reset = views.compactMap { $0 as? NSButton }.first { $0.title == ui("恢复默认值","Restore Defaults") }!
            verify(hint.frame.midY == reset.frame.midY && hint.frame.minY >= 0 && hint.frame.maxY < 84)
            let rep = root.bitmapImageRepForCachingDisplay(in:root.bounds)!
            root.cacheDisplay(in:root.bounds,to:rep)
            try rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:path+(zh ? "-zh.png":"-en.png")))
            w.close()
        }
    }
    print("PASS SETTINGS Cmd-comma, saved defaults, new tab only, Markdown, keymap, wrap, indentation, reset and validation")
}
