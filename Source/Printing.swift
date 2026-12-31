import Cocoa

extension Note {
    // Separate TextKit stack: printing never expands folds, changes zoom,
    // inserts view overlays or moves the live selection.
    func makePrintJob(selectionOnly:Bool,settings:NSPrintInfo) -> NSPrintOperation? {
        guard let editor else { return nil }
        let selected = editor.selectedRange()
        if selectionOnly && (selected.length == 0 || !editor.multi.isEmpty) { return nil }
        let range = selectionOnly ? selected : NSRange(location:0,length:editor.backing.length)
        guard range.length > 0 && range.length <= 2_097_152 else { return nil }
        return printSnapshot(settings:settings,plain:editor.backing.substring(with:range))
    }

    func makeMarkdownJob(settings:NSPrintInfo) -> NSPrintOperation? {
        guard let reader, reader.printable, let storage = reader.text.textStorage else { return nil }
        // Copy only the completed generation. Never parse or wait on the main thread.
        return printSnapshot(settings:settings,rich:NSAttributedString(attributedString:storage))
    }

    @objc func printMarkdown(_ sender:Any?) {
        guard let window = editor.window, window.attachedSheet == nil,
              let job = makeMarkdownJob(settings:printInfo) else { return }
        job.runModal(for:window,delegate:nil,didRun:nil,contextInfo:nil)
    }

    private func printSnapshot(settings:NSPrintInfo,plain:String = "",rich:NSAttributedString? = nil) -> NSPrintOperation {
        let info = settings.copy() as! NSPrintInfo
        info.horizontalPagination = .fit
        info.verticalPagination = .automatic
        info.isHorizontallyCentered = false
        info.isVerticallyCentered = false
        let width = max(72,info.paperSize.width-info.leftMargin-info.rightMargin)
        let view = NSTextView(frame:NSRect(x:0,y:0,width:width,height:1))
        view.isRichText = rich != nil
        view.isEditable = false
        view.drawsBackground = false
        view.isHorizontallyResizable = false
        view.isVerticallyResizable = true
        view.minSize = NSSize(width:width,height:1)
        view.maxSize = NSSize(width:width,height:CGFloat.greatestFiniteMagnitude)
        view.textContainer?.widthTracksTextView = true
        view.textContainer?.lineFragmentPadding = 0
        view.textContainer?.containerSize = NSSize(width:width,height:CGFloat.greatestFiniteMagnitude)
        if let rich {
            _ = view.layoutManager // TextKit 1 lays out NSTextTableBlock rows as a unit.
            view.appearance = NSAppearance(named:.aqua)
            view.textStorage?.setAttributedString(rich)
            view.textStorage?.addAttribute(.foregroundColor,value:NSColor.black,range:NSRange(location:0,length:rich.length))
        } else {
            view.string = plain
            view.font = .monospacedSystemFont(ofSize:10,weight:.regular)
            view.textColor = .black
        }
        view.sizeToFit()
        let job = NSPrintOperation(view:view,printInfo:info)
        job.jobTitle = displayName ?? "Swiftnote++"
        return job
    }

    @objc func printText(_ item:NSMenuItem) {
        guard let window = editor.window, window.attachedSheet == nil else { return }
        guard let job = makePrintJob(selectionOnly:item.tag == 1,settings:printInfo) else {
            statusMessage(ui("请选择单个非空范围，最多 2,097,152 个 UTF-16 单元。","Choose one nonempty range of up to 2,097,152 UTF-16 units."))
            return
        }
        job.runModal(for:window,delegate:nil,didRun:nil,contextInfo:nil)
    }
}
