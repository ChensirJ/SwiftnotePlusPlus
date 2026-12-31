import Cocoa

extension Note: NSToolbarDelegate {
    func installToolbar(_ window:NSWindow) {
        let toolbar = NSToolbar(identifier:"Swiftnote.Document")
        toolbar.displayMode = .iconOnly
        toolbar.delegate = self
        toolbar.allowsUserCustomization = true
        toolbar.autosavesConfiguration = true
        window.toolbarStyle = .unified
        window.toolbar = toolbar
        window.contentMinSize = NSSize(width:460,height:240)
    }

    func toolbarDefaultItemIdentifiers(_ toolbar:NSToolbar) -> [NSToolbarItem.Identifier] {
        [.init("sidebar"),.flexibleSpace,.init("new"),.init("open"),.init("save"),.space,.init("mode"),.space,.init("wrap"),.init("reader"),.init("find"),.init("advanced")]
    }
    func toolbarAllowedItemIdentifiers(_ toolbar:NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar)+[.init("numbers"),.init("zoomIn"),.init("zoomOut")]
    }

    func toolbar(_ toolbar:NSToolbar,itemForItemIdentifier id:NSToolbarItem.Identifier,
                 willBeInsertedIntoToolbar flag:Bool) -> NSToolbarItem? {
        let item = NSToolbarItem(itemIdentifier:id)
        item.target = self
        item.autovalidates = false
        func button(_ title:String,_ icon:String,_ action:Selector) {
            item.label = title
            item.paletteLabel = title
            item.toolTip = title
            item.image = NSImage(systemSymbolName:icon,accessibilityDescription:title)
            item.action = action
        }
        switch id.rawValue {
        case "sidebar": button(ui("文件夹侧边栏  ⌃⌘S","Folder Sidebar  ⌃⌘S"),"sidebar.left",#selector(toggleExplorer(_:)))
        case "new": button(ui("新建  ⌘N","New  ⌘N"),"square.and.pencil",#selector(newTab))
        case "open": button(ui("打开  ⌘O","Open  ⌘O"),"folder",#selector(openFile))
        case "save": button(ui("保存  ⌘S","Save  ⌘S"),"square.and.arrow.down",#selector(saveFile))
        case "wrap": button(ui("自动换行  ⌥⌘W","Word Wrap  ⌥⌘W"),"return",#selector(toggleWrap(_:)))
        case "reader": button(ui("Markdown 预览  ⌃⌘V","Markdown Preview  ⌃⌘V"),"rectangle.split.2x1",#selector(toggleReader(_:)))
        case "numbers": button(ui("行号  ⌥⌘L","Line Numbers  ⌥⌘L"),"list.number",#selector(toggleNumbers(_:)))
        case "zoomIn": button(ui("放大","Zoom In"),"plus.magnifyingglass",#selector(zoomIn(_:)))
        case "zoomOut": button(ui("缩小","Zoom Out"),"minus.magnifyingglass",#selector(zoomOut(_:)))
        case "advanced": button(ui("高级查找与替换  ⌥⌘F","Advanced Find and Replace  ⌥⌘F"),"text.magnifyingglass",#selector(openAdvanced))
        case "find": button(ui("查找  ⌘F","Find  ⌘F"),"magnifyingglass",#selector(openFind))
        case "mode":
            let control = NSSegmentedControl(labels:["macOS","Vim","Emacs"],trackingMode:.selectOne,
                                              target:self,action:#selector(modeClicked(_:)))
            control.selectedSegment = editor?.mode ?? 0
            control.segmentStyle = .texturedRounded
            control.sizeToFit()
            control.toolTip = ui("键位  ⌥⌘1 / 2 / 3","Key Bindings  ⌥⌘1 / 2 / 3")
            if flag { modeControl = control }
            item.label = ui("键位","Keys")
            item.paletteLabel = ui("编辑键位","Editor Key Bindings")
            item.view = control
        default: return nil
        }
        return item
    }

    @objc func openFile() { docs.selectFiles(nil) }
    @objc func newTab() { docs.newDocument(nil) }
    @objc func saveFile() { save(nil) }
    @objc func openFind() {
        editor.window?.makeFirstResponder(editor)
        editor.showFind()
    }

    @objc func modeClicked(_ sender:NSSegmentedControl) {
        if (0...2).contains(sender.selectedSegment) { switchMode(sender.selectedSegment) }
    }
    func switchMode(_ mode:Int) {
        editor.mode = mode
        modeControl?.selectedSegment = mode
        editor.window?.makeFirstResponder(editor)
        update()
    }

    @objc func toggleNumbers(_ sender:Any?) {
        guard let scroll = editor.enclosingScrollView else { return }
        gutter.isHidden.toggle()
        let width = gutter.frame.minX + (gutter.isHidden ? 0 : gutter.frame.width)
        let rect = scroll.frame
        scroll.frame = NSRect(x:width,y:rect.minY,width:rect.maxX-width,height:rect.height)
        reader?.layoutPane()
        schedule()
    }

    @objc func toggleWrap(_ sender:Any?) {
        guard let scroll = editor.enclosingScrollView, let container = editor.textContainer else { return }
        let wrap = !container.widthTracksTextView
        scroll.hasHorizontalScroller = !wrap
        editor.isHorizontallyResizable = !wrap
        editor.autoresizingMask = wrap ? [.width] : []
        container.widthTracksTextView = wrap
        if wrap {
            editor.setFrameSize(NSSize(width:scroll.contentSize.width,height:editor.frame.height))
            container.containerSize = NSSize(width:max(1,scroll.contentSize.width-2*editor.textContainerInset.width),
                                             height:CGFloat.greatestFiniteMagnitude)
        } else {
            container.containerSize = NSSize(width:CGFloat.greatestFiniteMagnitude,height:CGFloat.greatestFiniteMagnitude)
        }
        editor.scrollRangeToVisible(editor.selectedRange())
        update()
        schedule()
    }

    @objc func zoomIn(_ sender:Any?) { zoom(1) }
    @objc func zoomOut(_ sender:Any?) { zoom(-1) }
    @objc func zoomReset(_ sender:Any?) { zoom(0) }
    func zoom(_ change:CGFloat) {
        let current = editor.font?.pointSize ?? 15
        let size:CGFloat = change == 0 ? 15 : min(48,max(9,current+change))
        editor.font = .monospacedSystemFont(ofSize:size,weight:.regular)
        gutter.font = .monospacedDigitSystemFont(ofSize:min(13,max(9,size-4)),weight:.medium)
        editor.scrollRangeToVisible(editor.selectedRange())
        update()
        schedule()
    }
}
