import Cocoa

enum FoldIndex {
    // Track real indentation levels, not spaces divided by a fixed step.
    // An outer range absorbs deeper ranges. Ignore blank lines at block ends.
    static func ranges(_ text:NSString,width:Int,level:Int,cancelled:()->Bool = { false }) -> [NSRange]? {
        guard width > 0, level > 0 else { return nil }
        var result:[NSRange] = []
        var stack:[Int] = []
        var header:Int?
        var previousEnd = 0
        var start = 0
        var rows = 0
        while start < text.length {
            if rows % 256 == 0 && cancelled() { return nil }
            rows += 1
            var end = 0, content = 0
            text.getLineStart(nil,end:&end,contentsEnd:&content,for:NSRange(location:start,length:0))
            guard end > start else { return nil }
            var indent = 0, i = start
            while i < content {
                let c = text.character(at:i)
                if c == 32 { indent += 1 }
                else if c == 9 { indent += width-indent%width }
                else { break }
                i += 1
            }
            start = end
            if i == content { continue }
            while let top = stack.last, top > indent { stack.removeLast() }
            if stack.last != indent { stack.append(indent) }
            if stack.count <= level, let from = header {
                result.append(NSRange(location:from,length:previousEnd-from))
                if result.count > 8192 { return nil }
                header = nil
            }
            if stack.count > level && header == nil { header = previousEnd }
            previousEnd = content
        }
        if let from = header { result.append(NSRange(location:from,length:previousEnd-from)) }
        return result.count <= 8192 ? result : nil
    }
}

extension Note {
    @objc func foldAtLevel(_ item:NSMenuItem) { foldAll(level:max(1,item.tag)) }

    func foldAll(level:Int = 1) {
        guard (1...7).contains(level), !editor.hasMarkedText() else { return }
        folds.cancelScan()
        let version = revision, width = editor.indentation.width
        let snapshot = editor.string
        let finish:([NSRange]?) -> Void = { [weak self] result in
            guard let self, self.revision == version, self.editor.indentation.width == width,
                  self.editor.window != nil, !self.editor.hasMarkedText() else { return }
            guard let result else {
                self.statusMessage(ui("超过 8192 个折叠区块，请选择更深的层级","Over 8,192 folds. Choose a deeper level."))
                return
            }
            let t = self.editor!
            let caret = t.selectedRange().location
            t.endMulti()
            t.vim.reset()
            t.emacs.cancel()
            let target = result.first { caret > $0.location && caret <= NSMaxRange($0) }
            let position = target.map { t.row(at:$0.location).start } ?? caret
            t.setSelectedRange(NSRange(location:position,length:0))
            self.displayFolds(result)
            t.scrollRangeToVisible(t.selectedRange())
            self.update()
        }
        if editor.backing.length < 65536 {
            finish(FoldIndex.ranges(snapshot as NSString,width:width,level:level))
            return
        }
        let operation = BlockOperation()
        folds.scan = operation
        operation.addExecutionBlock { [weak operation,weak self] in
            guard let operation else { return }
            let ranges = FoldIndex.ranges(snapshot as NSString,width:width,level:level,cancelled:{ operation.isCancelled })
            DispatchQueue.main.async { [weak self] in
                guard let self, self.folds.scan === operation, !operation.isCancelled else { return }
                self.folds.scan = nil
                finish(ranges)
            }
        }
        DispatchQueue.global(qos:.userInitiated).async { operation.start() }
    }
}
