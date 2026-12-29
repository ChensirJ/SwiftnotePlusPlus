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
        [.init("sidebar"),.flexibleSpace,.init("new"),.init("open"),.init("save"),.space,.init("mode"),.space,.init("wrap"),.init("find"),.init("advanced")]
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
        case "sidebar": button("文件夹侧边栏  ⌃⌘S","sidebar.left",#selector(toggleExplorer(_:)))
        case "new": button("新建  ⌘N","square.and.pencil",#selector(newTab))
        case "open": button("打开  ⌘O","folder",#selector(openFile))
        case "save": button("保存  ⌘S","square.and.arrow.down",#selector(saveFile))
        case "wrap": button("自动换行  ⌥⌘W","return",#selector(toggleWrap(_:)))
        case "numbers": button("行号  ⌥⌘L","list.number",#selector(toggleNumbers(_:)))
        case "zoomIn": button("放大","plus.magnifyingglass",#selector(zoomIn(_:)))
        case "zoomOut": button("缩小","minus.magnifyingglass",#selector(zoomOut(_:)))
        case "advanced": button("高级查找与替换  ⌥⌘F","text.magnifyingglass",#selector(openAdvanced))
        case "find": button("查找  ⌘F","magnifyingglass",#selector(openFind))
        case "mode":
            let control = NSSegmentedControl(labels:["macOS","Vim","Emacs"],trackingMode:.selectOne,
                                              target:self,action:#selector(modeClicked(_:)))
            control.selectedSegment = editor?.mode ?? 0
            control.segmentStyle = .texturedRounded
            control.sizeToFit()
            control.toolTip = "键位  ⌥⌘1 / 2 / 3"
            if flag { modeControl = control }
            item.label = "键位"
            item.paletteLabel = "编辑键位"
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
