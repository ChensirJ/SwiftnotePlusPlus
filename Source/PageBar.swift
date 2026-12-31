import Cocoa

final class PageBar:NSView {
    private weak var note:Note?
    private let position = NSTextField(labelWithString:"")
    private let slider = NSSlider(value:1,minValue:1,maxValue:2,target:nil,action:nil)
    private let buttons = NSSegmentedControl(labels:[ui("首区","First"),ui("上一区","Previous"),ui("下一区","Next"),ui("末区","Last")],trackingMode:.momentary,target:nil,action:nil)
    private let jump = NSButton(title:ui("跳转…","Go to…"),target:nil,action:nil)

    init(_ note:Note,in host:NSView) {
        self.note = note
        super.init(frame:NSRect(x:0,y:30,width:host.bounds.width,height:38))
        autoresizingMask = [.width]
        position.frame = NSRect(x:14,y:9,width:275,height:19)
        position.font = .monospacedDigitSystemFont(ofSize:12,weight:.medium)
        position.textColor = .secondaryLabelColor
        position.lineBreakMode = .byTruncatingMiddle
        slider.frame = NSRect(x:297,y:8,width:max(40,frame.width-606),height:22)
        slider.autoresizingMask = [.width]
        slider.isContinuous = false
        slider.target = self
        slider.action = #selector(slid)
        slider.setAccessibilityLabel(ui("区块位置","Page Position"))
        buttons.frame = NSRect(x:frame.width-300,y:5,width:216,height:28)
        buttons.autoresizingMask = [.minXMargin]
        buttons.target = self
        buttons.action = #selector(move)
        jump.frame = NSRect(x:frame.width-83,y:4,width:77,height:30)
        jump.autoresizingMask = [.minXMargin]
        jump.target = note
        jump.action = #selector(Note.promptPage(_:))
        for view in [position,slider,buttons,jump] as [NSView] { addSubview(view) }
        toolTip = ui("大文件模式：行号、查找、全选及撤销按区块工作。切换区块保留修改，但会清空撤销历史。保存写入完整文件。","Large file: line numbers, search, selection and undo are per page. Switching preserves edits but clears undo history. Save writes the entire file.")
        host.addSubview(self)
    }

    required init?(coder:NSCoder) { nil }

    func sync() {
        guard let pages = note?.pages else { return }
        let size = ByteCountFormatter.string(fromByteCount:Int64(pages.size),countStyle:.file)
        position.stringValue = ui("大文件 · \(size) · 区块 \(pages.current+1) / \(pages.count)","Large file · \(size) · Page \(pages.current+1) / \(pages.count)")
        slider.maxValue = Double(pages.count)
        slider.doubleValue = Double(pages.current+1)
        for i in 0..<4 {
            buttons.setEnabled(i < 2 ? pages.current > 0 : pages.current+1 < pages.count,forSegment:i)
        }
    }

    @objc private func slid() { note?.requestPage(Int(slider.doubleValue.rounded())-1) }
    @objc private func move() { note?.navigate(buttons.selectedSegment) }
}

extension Note {
    func configurePages() {
        guard let host = editor.window?.contentView, let scroll = editor.enclosingScrollView else { return }
        let bottom:CGFloat = pages == nil ? 30 : 68
        if pages != nil {
            if pageBar == nil { pageBar = PageBar(self,in:host) }
            pageBar?.sync()
            editor.window?.contentMinSize = NSSize(width:660,height:300)
        } else if pageBar != nil {
            pageBar?.removeFromSuperview()
            pageBar = nil
            editor.window?.contentMinSize = NSSize(width:460,height:240)
        } else { return }
        let h = max(40,host.bounds.height-bottom)
        scroll.frame = NSRect(x:scroll.frame.minX,y:bottom,width:scroll.frame.width,height:h)
        reader?.layoutPane()
        gutter.frame = NSRect(x:gutter.frame.minX,y:bottom,width:gutter.frame.width,height:h)
        if let e = explorer { e.frame = NSRect(x:0,y:bottom,width:e.frame.width,height:h) }
        editor.minSize = NSSize(width:0,height:h)
    }

    func showPage(_ index:Int) throws {
        guard let pages, (0..<pages.count).contains(index), index != pages.current,
              !editor.hasMarkedText() else { return }
        editor.breakUndoCoalescing()
        let prior = pages.current
        let hadEdits = isDocumentEdited || pages.dirty
        let value = try pages.switchTo(index,contents:editor.string)
        pages.bookmarksByPage[prior] = bookmarks
        bookmarks = []
        pages.catchup = true
        defer { pages.catchup = false }
        // Old NSTextView undo ranges are meaningless on a different page.
        undoManager?.removeAllActions()
        editor.tape.cancel()
        editor.vim.reset()
        editor.vim.marks.removeAll()
        editor.emacs.cancel()
        editor.matches = []
        expandFolds(nil)
        editor.string = value
        editor.cursor(0)
        bookmarks = pages.bookmarksByPage[index] ?? []
        undoManager?.removeAllActions()
        if hadEdits && !isDocumentEdited { updateChangeCount(.changeDone) }
        pageBar?.sync()
        editor.window?.makeFirstResponder(editor)
        update()
        schedule()
    }

    func requestPage(_ index:Int) {
        do { try showPage(index) }
        catch { NSApp.presentError(error) }
        pageBar?.sync()
    }

    func navigate(_ tag:Int) {
        guard let pages else { return }
        switch tag {
        case 0: requestPage(0)
        case 1: requestPage(pages.current-1)
        case 2: requestPage(pages.current+1)
        case 3: requestPage(pages.count-1)
        default: break
        }
    }

    @objc func changePage(_ sender:NSMenuItem) { navigate(sender.tag) }
    @objc func promptPage(_ sender:Any?) {
        guard let pages else { return }
        let panel = NSAlert()
        panel.messageText = ui("跳转到区块（1 – \(pages.count)）","Go to Page (1–\(pages.count))")
        panel.informativeText = ui("修改会保留，切换后只能撤销新区块内的操作。","Edits are preserved but undo resets on page change.")
        let field = NSTextField(frame:NSRect(x:0,y:0,width:240,height:25))
        field.integerValue = pages.current+1
        panel.accessoryView = field
        panel.addButton(withTitle:ui("跳转","Go"))
        panel.addButton(withTitle:ui("取消","Cancel"))
        panel.window.initialFirstResponder = field
        if panel.runModal() == .alertFirstButtonReturn {
            guard (1...pages.count).contains(field.integerValue) else { NSSound.beep(); return }
            requestPage(field.integerValue-1)
        }
    }
}
