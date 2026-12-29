import Cocoa

if CommandLine.arguments.dropFirst().first == "--mcp" {
    do {
        let file = try mcpFile()
        let (_,text) = try Encoding.decode(Data(contentsOf:file))
        MCPServer(snapshot:text,language:Language.detect(file)).serve()
    } catch { fputs("Cannot read MCP document\n",stderr); exit(1) }
    exit(0)
}

let liveMode = CommandLine.arguments.dropFirst().first == "--mcp-editor"
final class SwiftnoteApp:NSApplication {
    override func terminate(_ sender:Any?) {
        if !liveMode && Workspace.enabled && !docs.restoringSession {
            startup.pendingSession = try? Workspace.capture().encoded()
        }
        super.terminate(sender)
    }
}
let app = SwiftnoteApp.shared
final class Startup: NSObject, NSApplicationDelegate {
    var pendingSession:Data?
    func applicationShouldOpenUntitledFile(_ sender:NSApplication) -> Bool {
        !liveMode && Workspace.previous == nil
    }
    func applicationWillTerminate(_ notification:Notification) {
        if !liveMode && Workspace.enabled, let data = pendingSession {
            UserDefaults.standard.set(data,forKey:Workspace.storage)
        }
    }
    func applicationDidFinishLaunching(_ notification:Notification) {
        if liveMode {
            do { startSharing(try mcpFile()) }
            catch { fputs("Invalid MCP document\n",stderr); exit(1) }
            return
        }
#if SELF_TEST
        if CommandLine.arguments.contains("--launch-test") {
            verify(docs.documents.first is Note)
            print("PASS launch", docs.documents.count, "documents")
            exit(0)
        }
#endif
        if docs.documents.isEmpty, let session = Workspace.previous {
            docs.restore(session)
        }
    }
}
let startup = Startup()
app.delegate = startup
let docs = Documents()
let bar = NSMenu()
func menu(_ name:String) -> NSMenu {
    let root = bar.addItem(withTitle:name,action:nil,keyEquivalent:"")
    let menu = NSMenu(title:name)
    root.submenu = menu
    return menu
}
extension NSMenu {
    func bind(_ name:String,_ action:String,_ key:String,_ target:AnyObject? = nil) -> NSMenuItem {
        let item = addItem(withTitle:name,action:NSSelectorFromString(action),keyEquivalent:key)
        item.target = target
        return item
    }
}
_ = menu("Swiftnote++").bind("退出 Swiftnote++","terminate:","q",app)
let file = menu("文件")
_ = file.bind("新建","newDocument:","n",docs)
_ = file.bind("打开…","selectFiles:","o",docs)
file.bind("打开文件夹…","chooseFolder:","o").keyEquivalentModifierMask = [.command,.option]
_ = file.bind("保存","saveDocument:","s")
_ = file.bind("另存为…","saveDocumentAs:","S")
_ = file.bind("关闭","performClose:","w")
_ = file.bind("停止共享当前文档 (MCP)","stopSharing:","")
if !liveMode {
    file.addItem(.separator())
    file.bind("保存会话…","exportWorkspace:","s",docs).keyEquivalentModifierMask = [.option,.command]
    file.bind("载入会话…","importWorkspace:","o",docs).keyEquivalentModifierMask = [.control,.command]
    file.bind("启动时恢复上次会话","toggleRestore:","",docs).state = Workspace.enabled ? .on : .off
}
let edit = menu("编辑")
for (title,action,key) in [("撤销","undo:","z"),("重做","redo:","Z"),("剪切","cut:","x"),("复制","copy:","c"),("粘贴","paste:","v"),("全选","selectAll:","a"),("查找","showFind","f"),("替换","replacePanel","r")] {
    _ = edit.bind(title,action,key)
}
edit.bind("代码补全","suggestCode:","/").keyEquivalentModifierMask = [.option]
_ = edit.bind("键入时自动补全","autoSuggest:","")
_ = edit.bind("跳转到行…","jump","l")
edit.bind("跳到配对括号","matchPair:","m").keyEquivalentModifierMask = [.control,.command]
edit.bind("选中括号及内容","selectPair:","m").keyEquivalentModifierMask = [.shift,.control,.command]
edit.addItem(.separator())
_ = edit.bind("增加缩进","indentLines:","]")
_ = edit.bind("减少缩进","outdentLines:","[")
_ = edit.bind("复制当前行","duplicateLines:","D")
_ = edit.bind("删除当前行","deleteLines:","K")
_ = edit.bind("合并行","joinSelected:","J")
for (i,title) in ["向上移动行","向下移动行"].enumerated() {
    let key = String(UnicodeScalar(i == 0 ? NSUpArrowFunctionKey : NSDownArrowFunctionKey)!)
    let item = edit.bind(title,"moveLines:",key)
    item.tag = i
    item.keyEquivalentModifierMask = [.command,.option]
}
// SEARCH_MENU
edit.addItem(.separator())
_ = edit.bind("选中下一个相同项","selectOccurrences:","d")
let allMatches = edit.bind("选中所有相同项","selectOccurrences:","g")
allMatches.keyEquivalentModifierMask = [.command,.control]
allMatches.tag = 1
for (index,title) in ["下方添加光标","上方添加光标"].enumerated() {
    let key = String(UnicodeScalar(index == 0 ? NSDownArrowFunctionKey : NSUpArrowFunctionKey)!)
    let item = edit.bind(title,"addCursor:",key)
    item.tag = index
    item.keyEquivalentModifierMask = [.option,.command,.shift]
}
edit.bind("撤回最后一个光标","fewerCursors:","u").keyEquivalentModifierMask = [.command,.option]
let searchMenu = menu("搜索")
_ = searchMenu.bind("前往符号…","showSymbols:","P")
searchMenu.bind("高级查找与替换…","advancedFind:","f").keyEquivalentModifierMask = [.option,.command]
searchMenu.bind("在选区中查找…","advancedFind:","").tag = 1
searchMenu.bind("在所有打开的文档中查找…","advancedFind:","").tag = 2
searchMenu.bind("在文件夹中查找…","advancedFind:","F").tag = 3
_ = searchMenu.bind("清除搜索高亮","clearSearchMarks:","")
searchMenu.addItem(.separator())
_ = searchMenu.bind("查找下一个","nextMatch:","g")
searchMenu.bind("查找上一个","nextMatch:","G").tag = 1
searchMenu.addItem(.separator())
_ = searchMenu.bind("切换书签","toggleBookmark:","b")
searchMenu.bind("下一书签","visitBookmark:","b").keyEquivalentModifierMask = [.command,.option]
let previousMark = searchMenu.bind("上一书签","visitBookmark:","b")
previousMark.keyEquivalentModifierMask = [.command,.option,.shift]
previousMark.tag = 1
_ = searchMenu.bind("复制书签行","copyBookmarks:","")
_ = searchMenu.bind("清除所有书签","clearBookmarks:","")
let macros = menu("宏")
macros.bind("开始或停止录制","switchRecording:","r").keyEquivalentModifierMask = [.control,.command]
macros.bind("回放上次录制","playRecording:","r").keyEquivalentModifierMask = [.shift,.command]
_ = macros.bind("重复回放…","repeatRecording:","")
macros.addItem(.separator())
_ = macros.bind("保存上次录制…","saveTape:","")
_ = macros.bind("载入宏…","loadTape:","")
_ = macros.bind("查看上次录制…","inspectTape:","")
macros.addItem(.separator())
_ = macros.bind("清除当前文档的宏","discardMacros:","")
let modes = menu("键位")
for (i,title) in ["macOS","Vim","Emacs"].enumerated() {
    let item = modes.bind(title,"chooseMode:",String(i+1))
    item.tag = i
    item.keyEquivalentModifierMask = [.option,.command]
}
let format = menu("格式")
_ = format.bind("自动缩进","toggleIndent:","")
for (width,label) in [(2,"缩进：2 空格"),(4,"缩进：4 空格"),(8,"缩进：8 空格"),(0,"缩进：制表符")] {
    format.bind(label,"chooseIndent:","").tag = width
}
format.addItem(.separator())
_ = format.bind("切换行注释","toggleLineComment:","/")
format.addItem(.separator())
for (i,action) in RowAction.allCases.enumerated() {
    if i == 8 || i == 11 { format.addItem(.separator()) }
    format.bind(action.rawValue,"processRows:","").tag = i
}
format.addItem(.separator())
for (i,f) in Encoding.allCases.enumerated() {
    format.bind("转为 " + f.rawValue,"chooseEncoding:","").tag = i
}
format.addItem(.separator())
for (i,f) in Ending.allCases.enumerated() {
    format.bind("换行转为 " + f.rawValue,"chooseEnding:","").tag = i
}
let languages = menu("语言")
for (index,lang) in Language.allCases.enumerated() {
    languages.bind(lang.rawValue,"chooseLanguage:","").tag = index
}
let windows = menu("窗口")
let viewMenu = menu("显示")
_ = viewMenu.bind("放大","zoomIn:","=")
_ = viewMenu.bind("缩小","zoomOut:","-")
_ = viewMenu.bind("实际大小","zoomReset:","0")
viewMenu.addItem(.separator())
viewMenu.bind("文件夹侧边栏","toggleExplorer:","s").keyEquivalentModifierMask = [.command,.control]
viewMenu.bind("折叠或展开当前块","toggleFold:","[").keyEquivalentModifierMask = [.control,.command]
viewMenu.bind("全部展开","expandFolds:","]").keyEquivalentModifierMask = [.control,.command]
viewMenu.bind("自动换行","toggleWrap:","w").keyEquivalentModifierMask = [.option,.command]
viewMenu.bind("显示行号","toggleNumbers:","l").keyEquivalentModifierMask = [.option,.command]
viewMenu.bind("显示或隐藏工具栏","toggleToolbarShown:","t").keyEquivalentModifierMask = [.command,.option]
_ = viewMenu.bind("自定义工具栏…","runToolbarCustomizationPalette:","")
viewMenu.addItem(.separator())
for (tag,label) in ["首个区块","上一区块","下一区块","最后区块"].enumerated() {
    let key = tag == 1 ? "[" : tag == 2 ? "]" : ""
    let item = viewMenu.bind(label,"changePage:",key)
    item.tag = tag
    item.keyEquivalentModifierMask = [.option,.command]
}
viewMenu.bind("跳转到区块…","promptPage:","j").keyEquivalentModifierMask = [.option,.command]
_ = windows.bind("最小化","performMiniaturize:","m")
_ = windows.bind("上一标签","selectPreviousTab:","{")
_ = windows.bind("下一标签","selectNextTab:","}")
app.windowsMenu = windows
app.mainMenu = bar
app.setActivationPolicy(.regular)
#if SELF_TEST
if CommandLine.arguments.contains("--large-test") {
    do { try testPaged() } catch { fputs("FAIL: \(error)\n",stderr); exit(1) }
    exit(0)
}
if CommandLine.arguments.contains("--test") {
    do { try testEditor() } catch { fputs("FAIL: \(error)\n",stderr); exit(1) }
    exit(0)
}
#endif
app.activate(ignoringOtherApps:true)
app.run()
