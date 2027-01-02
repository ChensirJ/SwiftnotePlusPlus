import Cocoa

struct TextCounts {
    var lines = 1, words = 0, characters = 0, visible = 0
    let bytes:Int, units:Int
    init(_ text:String) {
        bytes = text.utf8.count
        // ASCII is one grapheme per byte except for CRLF. Check the
        // entire buffer before counting: a later combining mark can
        // attach to an ASCII base and change the character boundary.
        if let counts = text.utf8.withContiguousStorageIfAvailable({ buffer -> (Int,Int,Int,Int)? in
            guard !buffer.contains(where:{ $0 >= 128 }) else { return nil }
            var breaks = 0, words = 0, nonspace = 0, pairs = 0
            var previousCR = false, inWord = false
            for byte in buffer {
                let pair = previousCR && byte == 10
                if pair { pairs += 1 }
                previousCR = byte == 13
                if previousCR || (byte == 10 && !pair) { breaks += 1 }
                if byte != 32 && !(9...13).contains(byte) { nonspace += 1 }
                let word = (byte | 32) &- 97 < 26 || byte &- 48 < 10 || byte == 95
                if word && !inWord { words += 1 }
                inWord = word
            }
            return (breaks+1,words,buffer.count-pairs,nonspace)
        }) ?? nil {
            units = bytes
            (lines,words,characters,visible) = counts
            return
        }
        if let mixed = Self.simpleMixed(text) {
            (lines,words,characters,visible,units) = mixed
            return
        }
        units = text.utf16.count
        var inside = false
        for ch in text {
            characters += 1
            if ch == "\n" || ch == "\r\n" || ch == "\r" || ch == "\u{85}" || ch == "\u{2028}" || ch == "\u{2029}" { lines += 1 }
            if !ch.isWhitespace { visible += 1 }
            let word = ch.isLetter || ch.isNumber || ch == "_"
            if word && !inside { words += 1 }
            inside = word
        }
    }
    // Only accept scalars that form independent graphemes in this alphabet
    // (except CRLF). A combining mark, selector, ZWJ or unknown scalar
    // invalidates the entire pass, including the previous character.
    private static func simpleMixed(_ text:String) -> (Int,Int,Int,Int,Int)? {
        var lines = 1, words = 0, chars = 0, visible = 0, units = 0
        var cr = false, inside = false
        for scalar in text.unicodeScalars {
            let n = scalar.value
            let word:Bool
            if n < 128 {
                word = (n | 32) &- 97 < 26 || n &- 48 < 10 || n == 95
                if n == 13 || (n == 10 && !cr) { lines += 1 }
                if n != 32 && !(9...13).contains(n) { visible += 1 }
            } else {
                switch n {
                case 0x3400...0x4DBF, 0x4E00...0x9FFF:
                    word = true
                    visible += 1
                case 0x3000: word = false
                case 0x3001,0x3002,0xFF0C,0xFF01,0xFF1A,0xFF1B,0xFF1F,
                     0xFF08,0xFF09,0x2018...0x201D,0x2014,0x2026,0x1F600...0x1F64F:
                    word = false
                    visible += 1
                default: return nil
                }
            }
            if word && !inside { words += 1 }
            inside = word
            if !(cr && n == 10) { chars += 1 }
            cr = n == 13
            units += n > 0xFFFF ? 2 : 1
        }
        return (lines,words,chars,visible,units)
    }
    var values:[Int] { [lines,words,characters,visible,units,bytes] }
}

extension Note {
    @objc func showStatistics(_ sender:Any?) {
        guard !counting, let t = editor, let window = t.window, window.attachedSheet == nil,
              !t.hasMarkedText() else { return }
        let range = t.selectedRange()
        let single = t.multi.isEmpty && t.selectedRanges.count == 1 && range.length > 0
        let version = revision
        let points = t.multi
        let text = t.string
        counting = true
        statusMessage(ui("正在统计…","Counting…"))
        DispatchQueue.global(qos:.userInitiated).async { [weak self, weak window] in
            let full = TextCounts(text)
            let part = single ? (range.length == full.units ? full : TextCounts((text as NSString).substring(with:range))) : nil
            DispatchQueue.main.async { [weak self, weak window] in
                guard let self else { return }
                self.counting = false
                guard let window, self.editor?.window === window, window.isVisible else { return }
                self.update()
                guard self.revision == version, self.editor.multi == points, self.editor.selectedRange() == range,
                      window.attachedSheet == nil, !self.editor.hasMarkedText() else { return }
                self.presentStatistics(full,part,in:window)
            }
        }
    }

    private func presentStatistics(_ full:TextCounts,_ part:TextCounts?,in window:NSWindow) {
        let alert = NSAlert()
        alert.messageText = ui("文档统计","Document Statistics")
        alert.informativeText = ui("词数按连续字母、数字和下划线计算。","Words are runs of letters, numbers or underscores.")
        let names = [ui("行数","Lines"),ui("词数","Words"),ui("字符","Characters"),ui("非空白字符","Non-whitespace"),"UTF-16 "+ui("单元","units"),"UTF-8 "+ui("字节","bytes")]
        let title = pages == nil ? ui("全文","Document") : ui("当前页","Current page")
        let grid = NSView(frame:NSRect(x:0,y:0,width:396,height:217))
        var report = ""
        for i in 0...names.count {
            let row = i == 0 ? ["",title,ui("单个选区","Selection")] :
                [names[i-1],full.values[i-1].formatted(),part?.values[i-1].formatted() ?? "—"]
            report += row.joined(separator:"\t")+"\n"
            let line = NSView(frame:NSRect(x:0,y:CGFloat(6-i)*31,width:396,height:31))
            grid.addSubview(line)
            if i.isMultiple(of:2) {
                line.wantsLayer = true
                line.layer?.backgroundColor = NSColor.labelColor.withAlphaComponent(0.055).cgColor
                line.layer?.cornerRadius = 6
            }
            for (column,value) in row.enumerated() {
                let label = NSTextField(labelWithString:value)
                label.font = .monospacedDigitSystemFont(ofSize:13,weight:i == 0 ? .semibold : .regular)
                label.textColor = i == 0 || column == 0 ? .secondaryLabelColor : .labelColor
                label.alignment = column == 0 ? .left : .right
                label.translatesAutoresizingMaskIntoConstraints = false
                line.addSubview(label)
                NSLayoutConstraint.activate([
                    label.centerYAnchor.constraint(equalTo:line.centerYAnchor),
                    label.leadingAnchor.constraint(equalTo:line.leadingAnchor,constant:CGFloat(column*132+6)),
                    label.widthAnchor.constraint(equalToConstant:120)
                ])
            }
        }
        alert.accessoryView = grid
        alert.addButton(withTitle:ui("完成","Done"))
        alert.addButton(withTitle:ui("复制统计","Copy Counts"))
        alert.beginSheetModal(for:window) { response in
            if response == .alertSecondButtonReturn {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(report,forType:.string)
            }
        }
    }
}
