import Cocoa
enum Interface {
    static let key = "InterfaceLanguage"
    static var chinese = UserDefaults.standard.string(forKey:key) == "zh-Hans"
}
func ui(_ zh:@autoclosure () -> String,_ en:@autoclosure () -> String) -> String {
    Interface.chinese ? zh() : en()
}
// Keep serialized enum values stable across language changes.
func localizedTitle(_ value:String) -> String {
    guard !Interface.chinese else { return value }
    switch value {
    case "按字典序升序": return "Sort A–Z"
    case "按字典序降序": return "Sort Z–A"
    case "自然排序升序": return "Natural Sort Ascending"
    case "自然排序降序": return "Natural Sort Descending"
    case "忽略大小写升序": return "Sort A–Z (Ignore Case)"
    case "忽略大小写降序": return "Sort Z–A (Ignore Case)"
    case "整数升序": return "Integer Ascending"
    case "整数降序": return "Integer Descending"
    case "小数点升序": return "Decimal Point Ascending"
    case "小数点降序": return "Decimal Point Descending"
    case "小数逗号升序": return "Decimal Comma Ascending"
    case "小数逗号降序": return "Decimal Comma Descending"
    case "短行在前": return "Shortest First"
    case "长行在前": return "Longest First"
    case "随机打乱行序": return "Shuffle Lines"
    case "反转行序": return "Reverse Lines"
    case "删除重复行": return "Remove Duplicate Lines"
    case "删除相邻重复行": return "Remove Adjacent Duplicates"
    case "移除空行": return "Remove Empty Lines"
    case "移除空行和纯空白行": return "Remove Blank Lines"
    case "清理行首空白": return "Trim Leading Whitespace"
    case "清理行尾空白": return "Trim Trailing Whitespace"
    case "制表符转空格（含行内）": return "Tabs to Spaces (Entire Lines)"
    case "空格转制表符（含行内）": return "Spaces to Tabs (Entire Lines)"
    case "行首缩进转为空格": return "Convert Leading Indentation to Spaces"
    case "行首缩进转为制表符": return "Convert Leading Indentation to Tabs"
    case "清理两端空白": return "Trim Both Ends"
    case "自动检测": return "Auto Detect"
    case "纯文本": return "Plain Text"
    case "通用代码": return "Generic Code"
    default: return value
    }
}
extension Startup {
    @objc func chooseInterface(_ item:NSMenuItem) {
        let chinese = item.tag == 1
        UserDefaults.standard.set(chinese ? "zh-Hans":"en",forKey:Interface.key)
        for other in item.menu?.items ?? [] { other.state = other === item ? .on : .off }
        if chinese != Interface.chinese {
            let alert = NSAlert()
            alert.messageText = chinese ? "退出并重新打开 Swiftnote++ 后生效。" : "Quit and reopen Swiftnote++ to apply English."
            alert.runModal()
        }
    }
    @objc func aboutNote(_ sender:Any?) {
        let panel = NSAlert()
        let version = Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? ""
        panel.messageText = "Swiftnote++  " + version + ui(" · 开发预览"," · Development Preview") + " (" + (Bundle.main.object(forInfoDictionaryKey:"CFBundleVersion") as? String ?? "–") + ")"
        panel.informativeText = ui("原生 Swift 与 AppKit 文本编辑器。支持大文件分区编辑、语法高亮、跨文件搜索、宏、Vim 和 Emacs 键位。通过 MCP 可读取文档快照或显式共享编辑窗口。","A native Swift and AppKit text editor with paged large-file editing, syntax highlighting, multi-file search, macros and Vim and Emacs key bindings. MCP supports document snapshots and explicitly shared editor windows.")
        panel.addButton(withTitle:ui("关闭","Close"))
        panel.addButton(withTitle:"GitHub")
        if panel.runModal() == .alertSecondButtonReturn {
            NSWorkspace.shared.open(URL(string:"https://github.com/ChensirJ/SwiftnotePlusPlus")!)
        }
    }
}
