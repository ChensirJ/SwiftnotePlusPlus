import Cocoa

struct EditorDefaults:Codable,Equatable {
    var mode = 0, size = 15, width = 4
    var wrap = true, numbers = true, indent = true, tabs = false
    var suggest = false, smart = true, whitespace = false, preview = false
    // Optional storage keeps v1 preferences readable without resetting other fields.
    var autoBrackets:Bool?
    var brackets:Bool {
        get { autoBrackets ?? false }
        set { autoBrackets = newValue ? true : nil }
    }
    static let key = "Swiftnote.editorDefaults.v1"
#if SELF_TEST
    static let store = UserDefaults(suiteName:"local.swiftnote.test."+UUID().uuidString)!
#else
    static let store = UserDefaults.standard
#endif
    static func load() -> Self {
        guard let data = store.data(forKey:key),
              let prefs = try? JSONDecoder().decode(Self.self,from:data),
              (0...2).contains(prefs.mode), (9...48).contains(prefs.size),
              [2,4,8].contains(prefs.width) else { return Self() }
        return prefs
    }
    func save() {
        if let data = try? JSONEncoder().encode(self) { Self.store.set(data,forKey:Self.key) }
    }
    func apply(to doc:Note) {
        guard let t = doc.editor else { return }
        t.indentation = Indentation(enabled:indent,width:width,tabs:tabs)
        t.smartHighlight = smart
        t.showInvisibles = whitespace
        t.autoSuggest = suggest
        t.autoBrackets = brackets
        if t.mode != mode { doc.switchMode(mode) }
        if t.textContainer?.widthTracksTextView != wrap { doc.toggleWrap(nil) }
        if doc.gutter.isHidden == numbers { doc.toggleNumbers(nil) }
        if size != 15 { doc.zoom(CGFloat(size-15)) }
        if preview && doc.active == .markdown && doc.pages == nil && t.backing.length <= 262144 && doc.reader == nil {
            doc.toggleReader(nil)
        }
    }
}

final class SettingsPanel:NSObject {
    static let shared = SettingsPanel()
    let window:NSWindow
    let mode = NSPopUpButton(), size = NSPopUpButton(), width = NSPopUpButton()
    private var switches:[(NSButton,WritableKeyPath<EditorDefaults,Bool>)] = []
    override init() {
        window = NSWindow(contentRect:NSRect(x:0,y:0,width:506,height:503),styleMask:[.titled,.closable],backing:.buffered,defer:false)
        super.init()
        window.title = ui("编辑器设置","Editor Settings")
        window.isReleasedWhenClosed = false
        window.isRestorable = false
        window.tabbingMode = .disallowed
        let root = window.contentView!
        func label(_ title:String,_ y:CGFloat,_ section:Bool = false) {
            let v = NSTextField(labelWithString:title)
            v.font = .systemFont(ofSize:section ? 14 : 13,weight:section ? .semibold : .regular)
            v.frame = NSRect(x:26,y:y,width:454,height:20)
            root.addSubview(v)
        }
        func popup(_ view:NSPopUpButton,_ title:String,_ values:[String],_ y:CGFloat) {
            label(title,y)
            view.addItems(withTitles:values)
            view.frame = NSRect(x:261,y:y-4,width:222,height:28)
            view.target = self; view.action = #selector(save)
            root.addSubview(view)
        }
        func check(_ title:String,_ path:WritableKeyPath<EditorDefaults,Bool>,_ x:CGFloat,_ y:CGFloat) {
            let v = NSButton(checkboxWithTitle:title,target:self,action:#selector(save))
            v.frame = NSRect(x:x,y:y,width:222,height:22)
            switches.append((v,path)); root.addSubview(v)
        }
        func rule(_ y:CGFloat) {
            let line = NSBox()
            line.boxType = .separator
            line.frame = NSRect(x:26,y:y,width:454,height:1)
            root.addSubview(line)
        }
        label(ui("新文档与新打开的文件","New and newly opened documents"),467,true)
        popup(mode,ui("默认键位","Key bindings"),["macOS","Vim","Emacs"],428)
        popup(size,ui("编辑器字号","Editor font size"),(9...48).map { String($0)+" pt" },394)
        popup(width,ui("缩进宽度","Indent width"),["2","4","8"],360)
        rule(339)
        label(ui("编辑","Editing"),305,true)
        check(ui("自动缩进","Auto-indent"),\.indent,24,275)
        check(ui("使用制表符缩进","Indent with tabs"),\.tabs,260,275)
        check(ui("自动补全建议","Automatic suggestions"),\.suggest,24,246)
        check(ui("高亮相同单词","Highlight matching words"),\.smart,260,246)
        check(ui("自动补全括号","Auto-close brackets"),\.brackets,24,217)
        rule(198)
        label(ui("显示","Display"),165,true)
        check(ui("自动换行","Wrap lines"),\.wrap,24,135)
        check(ui("显示行号","Line numbers"),\.numbers,260,135)
        check(ui("显示空白字符","Show whitespace"),\.whitespace,24,106)
        check(ui("自动预览 Markdown","Preview Markdown on open"),\.preview,260,106)
        rule(84)
        let hint = NSTextField(wrappingLabelWithString:ui("自动保存，不改变当前标签页。恢复会话时优先使用会话中的设置。","Saved automatically. Open tabs stay unchanged. Restored tabs use their saved settings."))
        hint.font = .systemFont(ofSize:12)
        hint.textColor = .secondaryLabelColor
        hint.preferredMaxLayoutWidth = 300
        root.addSubview(hint)
        let reset = NSButton(title:ui("恢复默认值","Restore Defaults"),target:self,action:#selector(restore))
        reset.frame = NSRect(x:333,y:24,width:150,height:32)
        let height = ceil(hint.fittingSize.height)
        hint.frame = NSRect(x:26,y:reset.frame.midY-height/2,width:300,height:height)
        root.addSubview(reset)
        window.center()
        refresh()
    }
    func refresh() {
        let p = EditorDefaults.load()
        mode.selectItem(at:p.mode)
        size.selectItem(at:p.size-9)
        width.selectItem(at:[2,4,8].firstIndex(of:p.width) ?? 1)
        for (button,path) in switches { button.state = p[keyPath:path] ? .on : .off }
    }
    @objc func save() {
        var p = EditorDefaults()
        p.mode = mode.indexOfSelectedItem
        p.size = 9 + size.indexOfSelectedItem
        p.width = [2,4,8][width.indexOfSelectedItem]
        for (button,path) in switches { p[keyPath:path] = button.state == .on }
        p.save()
    }
    @objc func restore() {
        EditorDefaults.store.removeObject(forKey:EditorDefaults.key)
        refresh()
    }
}
extension Startup {
    @objc func openSettings(_ sender:Any?) {
        let panel = SettingsPanel.shared
        panel.refresh()
        panel.window.makeKeyAndOrderFront(nil)
    }
}
