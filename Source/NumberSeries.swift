import Cocoa

struct NumberSeries {
    let start:Int64, step:Int64, repeats:Int, digits:Int, radix:Int
    func values(_ count:Int) -> [String]? {
        guard (1...4096).contains(count), (1...4096).contains(repeats),
              (0...64).contains(digits), [2,8,10,16].contains(radix) else { return nil }
        var number = start
        var output:[String] = []
        output.reserveCapacity(count)
        for i in 0..<count {
            if i > 0 && i % repeats == 0 {
                let (next,overflow) = number.addingReportingOverflow(step)
                guard !overflow else { return nil }
                number = next
            }
            let body = String(number.magnitude,radix:radix,uppercase:true)
            output.append((number < 0 ? "-" : "") + String(repeating:"0",count:max(0,digits-body.utf8.count)) + body)
        }
        return output
    }
}

final class NumberPanel:NSObject,NSTextFieldDelegate {
    let alert = NSAlert()
    let fields = ["1","1","1","0"].map { NSTextField(string:$0) }
    let base = NSPopUpButton()
    let preview = NSTextField(labelWithString:"")
    let count:Int
    private(set) var series:NumberSeries?
    init(count:Int) {
        self.count = count
        super.init()
        alert.messageText = ui("插入数字序列","Insert Number Series")
        alert.informativeText = ui("按文档顺序替换各选区或插入光标处。⌘Z 一次撤销。","Insert at carets or replace selections in document order. Undo with ⌘Z.")
        alert.addButton(withTitle:ui("插入","Insert"))
        alert.addButton(withTitle:ui("取消","Cancel"))
        let root = NSView(frame:NSRect(x:0,y:0,width:362,height:176))
        let labels = [ui("起始值","Start"),ui("步长","Step"),ui("重复次数","Repeat"),ui("最少位数","Min digits")]
        for (i,field) in fields.enumerated() {
            let x = CGFloat(i%2)*184, y = CGFloat(136-i/2*37)
            let label = NSTextField(labelWithString:labels[i])
            label.frame = NSRect(x:x,y:y+3,width:80,height:19)
            field.frame = NSRect(x:x+79,y:y,width:98,height:25)
            field.delegate = self
            root.addSubview(label)
            root.addSubview(field)
        }
        let title = NSTextField(labelWithString:ui("进制","Base"))
        title.frame = NSRect(x:0,y:63,width:75,height:22)
        root.addSubview(title)
        base.frame = NSRect(x:75,y:59,width:105,height:28)
        base.addItems(withTitles:["10","16","8","2"])
        base.target = self
        base.action = #selector(update)
        root.addSubview(base)
        preview.frame = NSRect(x:0,y:11,width:360,height:30)
        preview.font = .monospacedSystemFont(ofSize:12,weight:.medium)
        preview.lineBreakMode = .byTruncatingMiddle
        root.addSubview(preview)
        alert.accessoryView = root
        alert.window.initialFirstResponder = fields[0]
        update()
    }
    func controlTextDidChange(_ obj:Notification) { update() }
    @objc func update() {
        series = nil
        alert.buttons[0].isEnabled = false
        preview.textColor = .systemRed
        preview.stringValue = ui("输入无效或超出范围","Invalid input or overflow")
        let numbers = fields.map { $0.stringValue.trimmingCharacters(in:.whitespaces) }
        guard let start = Int64(numbers[0]), let step = Int64(numbers[1]),
              let repeats = Int(numbers[2]), let digits = Int(numbers[3]),
              let radix = Int(base.titleOfSelectedItem ?? "") else { return }
        let model = NumberSeries(start:start,step:step,repeats:repeats,digits:digits,radix:radix)
        guard let values = model.values(count) else { return }
        series = model
        preview.textColor = .labelColor
        let summary = values.prefix(4).joined(separator:"  ")
        preview.stringValue = "×\(count)   " + summary + (values.count > 4 ? "  …  " + values.last! : "")
        alert.buttons[0].isEnabled = true
    }
}

extension Editor {
    @objc func promptSeries(_ sender:Any?) {
        guard mode == 0, !multi.isEmpty, let doc = delegate as? Note, !hasMarkedText(), isEditable else {
            (delegate as? Note)?.statusMessage(ui("请先在 macOS 模式创建列选区或多个光标","Create a column selection or multiple carets in macOS mode first."))
            return
        }
        let revision = doc.revision, original = multi
        let panel = NumberPanel(count:original.count)
        guard panel.alert.runModal() == .alertFirstButtonReturn else { return }
        panel.update()
        guard let model = panel.series, insertSeries(model,revision:revision,ranges:original) else {
            doc.statusMessage(ui("文档或选区已变化，未插入","Document or selection changed. Nothing inserted."))
            return
        }
    }
    @discardableResult func insertSeries(_ model:NumberSeries,revision:UInt64,ranges:[NSRange]) -> Bool {
        guard let doc = delegate as? Note, doc.revision == revision, mode == 0,
              !multi.isEmpty, multi == ranges, !hasMarkedText(), isEditable, !transforming,
              !tape.playing, let values = model.values(ranges.count) else { return false }
        var i = 0
        multiEdit("",custom:{ _ in
            let value = values[i]; i += 1
            return (value,value.utf16.count)
        })
        guard doc.revision != revision else { return false }
        undoManager?.setActionName(ui("插入数字序列","Insert Number Series"))
        return true
    }
}
