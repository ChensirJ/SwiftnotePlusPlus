import Cocoa

if CommandLine.arguments.dropFirst().first == "--mcp" {
    do {
        let file = try mcpFile()
        let (_,text) = try Encoding.decode(Data(contentsOf:file))
        MCPServer(snapshot:text,language:Language.detect(file)).serve()
    } catch { fputs("Cannot read MCP document\n",stderr); exit(1) }
    exit(0)
}

#if SELF_TEST
if CommandLine.arguments.dropFirst().first == "--integration" {
    do { try checkProductionTransport() }
    catch { fputs("FAIL MCP integration: \(error.localizedDescription)\n",stderr); exit(1) }
    exit(0)
}
if CommandLine.arguments.dropFirst().first == "--transport-test" {
    fputs("final response\n",stdout)
    fputs("preserved\n",stderr)
    detachTransport()
    fputs("must not reach the client\n",stderr)
    usleep(500000)
    exit(getchar() == EOF ? 0 : 1)
}
#endif

let liveMode = CommandLine.arguments.dropFirst().first == "--mcp-editor"
final class SwiftnoteApp:NSApplication {
    // A stdio client launches a separate process, not a continuation of
    // the user's desktop session. Do not import other document windows.
    override func restoreWindow(withIdentifier identifier:NSUserInterfaceItemIdentifier,
                                state:NSCoder,completionHandler:@escaping (NSWindow?,Error?)->Void) -> Bool {
        if liveMode { return false }
        return super.restoreWindow(withIdentifier:identifier,state:state,completionHandler:completionHandler)
    }

    override func terminate(_ sender:Any?) {
        if !liveMode && Workspace.enabled && !docs.restoringSession {
            startup.pendingSession = try? Workspace.capture().encoded()
        }
        super.terminate(sender)
    }
}
let app = SwiftnoteApp.shared
if liveMode { app.disableRelaunchOnLogin() }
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
            _ = Timer.scheduledTimer(withTimeInterval:0.15,repeats:false) { _ in
                do { try testPalette(); exit(0) }
                catch { fputs("FAIL palette: \(error)\n",stderr); exit(1) }
            }
            return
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
let applicationMenu = menu("Swiftnote++")
_ = applicationMenu.bind(ui("关于 Swiftnote++","About Swiftnote++"),"aboutNote:","",startup)
if !liveMode { _ = applicationMenu.bind(ui("设置…","Settings…"),"openSettings:",",",startup) }
let interfaceMenu = NSMenu()
applicationMenu.addItem(withTitle:"Interface Language / 界面语言",action:nil,keyEquivalent:"").submenu = interfaceMenu
for (index,title) in ["English","简体中文"].enumerated() {
    let choice = interfaceMenu.bind(title,"chooseInterface:","",startup)
    choice.tag = index
    choice.state = Interface.chinese == (index == 1) ? .on : .off
}
applicationMenu.addItem(.separator())
_ = applicationMenu.bind(ui("退出 Swiftnote++","Quit Swiftnote++"),"terminate:","q",app)
let file = menu(ui("文件","File"))
_ = file.bind(ui("新建","New"),"newDocument:","n",docs)
_ = file.bind(ui("打开…","Open…"),"selectFiles:","o",docs)
file.bind(ui("打开文件夹…","Open Folder…"),"chooseFolder:","o").keyEquivalentModifierMask = [.command,.option]
if !liveMode {
    _ = file.bind(ui("重新打开上次关闭的文件","Reopen Last Closed File"),"reopenClosed:","T",docs.closedFiles)
    let title = ui("打开最近使用","Open Recent")
    let recent = NSMenu(title:title)
    recent.delegate = docs
    file.addItem(withTitle:title,action:nil,keyEquivalent:"").submenu = recent
}
_ = file.bind(ui("保存","Save"),"saveDocument:","s")
_ = file.bind(ui("另存为…","Save As…"),"saveDocumentAs:","S")
if !liveMode {
    file.bind(ui("创建文档副本","Duplicate Document"),"duplicateBuffer:","d").keyEquivalentModifierMask = [.command,.option,.shift]
    file.bind(ui("全部保存","Save All"),"saveChangedDocuments:","s",docs.saveAll).keyEquivalentModifierMask = [.command,.option,.shift]
}
file.addItem(.separator())
file.bind(ui("在 Finder 中显示","Reveal in Finder"),"revealFile:","r").keyEquivalentModifierMask = [.command,.option]
for kind in FileLocation.allCases {
    let item = file.bind(kind.title,"copyFileLocation:",kind == .path ? "c":"")
    item.tag = kind.rawValue
    if kind == .path { item.keyEquivalentModifierMask = [.command,.option] }
}
file.addItem(.separator())
_ = file.bind(ui("打印…","Print…"),"printText:","p")
file.bind(ui("打印选区…","Print Selection…"),"printText:","p").keyEquivalentModifierMask = [.option,.command]
file.items.last?.tag = 1
file.bind(ui("打印 Markdown 预览…","Print Markdown Preview…"),"printMarkdown:","p").keyEquivalentModifierMask = [.command,.option,.shift]
_ = file.bind(ui("关闭","Close"),"performClose:","w")
_ = file.bind(ui("停止共享当前文档 (MCP)","Stop Sharing Document (MCP)"),"stopSharing:","")
if !liveMode {
    file.addItem(.separator())
    file.bind(ui("保存会话…","Save Session…"),"exportWorkspace:","s",docs).keyEquivalentModifierMask = [.option,.command]
    file.bind(ui("载入会话…","Load Session…"),"importWorkspace:","o",docs).keyEquivalentModifierMask = [.control,.command]
    file.bind(ui("启动时恢复上次会话","Restore Last Session at Launch"),"toggleRestore:","",docs).state = Workspace.enabled ? .on : .off
}
let edit = menu(ui("编辑","Edit"))
for (title,action,key) in [(ui("撤销","Undo"),"undo:","z"),(ui("重做","Redo"),"redo:","Z"),(ui("剪切","Cut"),"cut:","x"),(ui("复制","Copy"),"copy:","c"),(ui("粘贴","Paste"),"paste:","v"),(ui("全选","Select All"),"selectAll:","a"),(ui("查找","Find"),"showFind","f"),(ui("替换","Replace"),"replacePanel","r")] {
    _ = edit.bind(title,action,key)
}
edit.bind(ui("代码补全","Code Completion"),"suggestCode:","/").keyEquivalentModifierMask = [.option]
_ = edit.bind(ui("键入时自动补全","Complete as You Type"),"autoSuggest:","")
_ = edit.bind(ui("跳转到位置…","Go to Location…"),"jump","l")
edit.bind(ui("跳到配对括号","Jump to Matching Bracket"),"matchPair:","m").keyEquivalentModifierMask = [.control,.command]
edit.bind(ui("选中括号及内容","Select Bracket Pair and Contents"),"selectPair:","m").keyEquivalentModifierMask = [.shift,.control,.command]
edit.addItem(.separator())
_ = edit.bind(ui("增加缩进","Indent"),"indentLines:","]")
_ = edit.bind(ui("减少缩进","Outdent"),"outdentLines:","[")
_ = edit.bind(ui("复制整行到剪贴板","Copy Lines to Clipboard"),"copyWholeLines:","C")
_ = edit.bind(ui("剪切整行","Cut Lines"),"cutWholeLines:","X")
_ = edit.bind(ui("原地复制行","Duplicate Line"),"duplicateLines:","D")
_ = edit.bind(ui("删除当前行","Delete Line"),"deleteLines:","K")
_ = edit.bind(ui("合并行","Join Lines"),"joinSelected:","J")
_ = edit.bind(ui("仅移除换行","Remove Line Breaks"),"joinRaw:","")
for (i,title) in [ui("向上移动行","Move Line Up"),ui("向下移动行","Move Line Down")].enumerated() {
    let key = String(UnicodeScalar(i == 0 ? NSUpArrowFunctionKey : NSDownArrowFunctionKey)!)
    let item = edit.bind(title,"moveLines:",key)
    item.tag = i
    item.keyEquivalentModifierMask = [.command,.option]
}
// SEARCH_MENU
edit.addItem(.separator())
_ = edit.bind(ui("选中下一个相同项","Select Next Occurrence"),"selectOccurrences:","d")
let allMatches = edit.bind(ui("选中所有相同项","Select All Occurrences"),"selectOccurrences:","g")
allMatches.keyEquivalentModifierMask = [.command,.control]
allMatches.tag = 1
for (index,title) in [ui("下方添加光标","Add Cursor Below"),ui("上方添加光标","Add Cursor Above")].enumerated() {
    let key = String(UnicodeScalar(index == 0 ? NSDownArrowFunctionKey : NSUpArrowFunctionKey)!)
    let item = edit.bind(title,"addCursor:",key)
    item.tag = index
    item.keyEquivalentModifierMask = [.option,.command,.shift]
}
edit.bind(ui("转换为列选区","Convert to Column Selection"),"rectangularSelection:","c").keyEquivalentModifierMask = [.control,.option,.command]
edit.bind(ui("插入数字序列…","Insert Number Series…"),"promptSeries:","n").keyEquivalentModifierMask = [.option,.command]
edit.bind(ui("撤回最后一个光标","Remove Last Cursor"),"fewerCursors:","u").keyEquivalentModifierMask = [.command,.option]
let searchMenu = menu(ui("搜索","Search"))
_ = searchMenu.bind(ui("命令面板…","Command Palette…"),"showPalette:","k")
_ = searchMenu.bind(ui("前往符号…","Go to Symbol…"),"showSymbols:","P")
searchMenu.bind(ui("高级查找与替换…","Advanced Find and Replace…"),"advancedFind:","f").keyEquivalentModifierMask = [.option,.command]
searchMenu.bind(ui("在选区中查找…","Find in Selection…"),"advancedFind:","").tag = 1
searchMenu.bind(ui("在所有打开的文档中查找…","Find in Open Documents…"),"advancedFind:","").tag = 2
searchMenu.bind(ui("在文件夹中查找…","Find in Folder…"),"advancedFind:","F").tag = 3
_ = searchMenu.bind(ui("清除搜索高亮","Clear Highlights"),"clearSearchMarks:","")
searchMenu.addItem(.separator())
_ = searchMenu.bind(ui("查找下一个","Find Next"),"nextMatch:","g")
searchMenu.bind(ui("查找上一个","Find Previous"),"nextMatch:","G").tag = 1
searchMenu.addItem(.separator())
_ = searchMenu.bind(ui("切换书签","Toggle Bookmark"),"toggleBookmark:","b")
searchMenu.bind(ui("下一书签","Next Bookmark"),"visitBookmark:","b").keyEquivalentModifierMask = [.command,.option]
let previousMark = searchMenu.bind(ui("上一书签","Previous Bookmark"),"visitBookmark:","b")
previousMark.keyEquivalentModifierMask = [.command,.option,.shift]
previousMark.tag = 1
_ = searchMenu.bind(ui("复制书签行","Copy Bookmarked Lines"),"copyBookmarks:","")
_ = searchMenu.bind(ui("剪切书签行","Cut Bookmarked Lines"),"cutMarkedRows:","")
_ = searchMenu.bind(ui("用剪贴板单行替换书签行","Replace Bookmarked Lines with Clipboard Line"),"pasteMarkedRows:","")
_ = searchMenu.bind(ui("反选书签","Invert Bookmarks"),"invertBookmarks:","")
_ = searchMenu.bind(ui("删除书签行","Remove Bookmarked Lines"),"filterBookmarks:","")
searchMenu.bind(ui("仅保留书签行","Keep Only Bookmarked Lines"),"filterBookmarks:","").tag = 1
_ = searchMenu.bind(ui("清除所有书签","Clear Bookmarks"),"clearBookmarks:","")
let macros = menu(ui("宏","Macro"))
macros.bind(ui("开始或停止录制","Start or Stop Recording"),"switchRecording:","r").keyEquivalentModifierMask = [.control,.command]
macros.bind(ui("回放上次录制","Replay Last Recording"),"playRecording:","r").keyEquivalentModifierMask = [.shift,.command]
_ = macros.bind(ui("重复回放…","Repeat…"),"repeatRecording:","")
macros.addItem(.separator())
_ = macros.bind(ui("保存上次录制…","Save Last Recording…"),"saveTape:","")
_ = macros.bind(ui("载入宏…","Load Macro…"),"loadTape:","")
_ = macros.bind(ui("查看上次录制…","Review Last Recording…"),"inspectTape:","")
macros.addItem(.separator())
_ = macros.bind(ui("清除当前文档的宏","Clear Document Macro"),"discardMacros:","")
let modes = menu(ui("键位","Keys"))
for (i,title) in ["macOS","Vim","Emacs"].enumerated() {
    let item = modes.bind(title,"chooseMode:",String(i+1))
    item.tag = i
    item.keyEquivalentModifierMask = [.option,.command]
}
let format = menu(ui("格式","Format"))
for action in LetterCase.allCases {
    let shortcut = action == .upper ? "U" : action == .lower ? "L" : ""
    format.bind(action.label,"changeLetterCase:",shortcut).tag = action.rawValue
}
format.addItem(.separator())
for action in SelectionCodec.allCases {
    format.bind(action.label,"convertSelection:","").tag = action.rawValue
}
format.addItem(.separator())
_ = format.bind(ui("自动补全括号","Auto-Close Brackets"),"toggleBrackets:","")
_ = format.bind(ui("自动缩进","Auto Indent"),"toggleIndent:","")
for (width,label) in [(2,ui("缩进：2 空格","Indent: 2 Spaces")),(4,ui("缩进：4 空格","Indent: 4 Spaces")),(8,ui("缩进：8 空格","Indent: 8 Spaces")),(0,ui("缩进：制表符","Indent: Tabs"))] {
    format.bind(label,"chooseIndent:","").tag = width
}
format.addItem(.separator())
_ = format.bind(ui("切换行注释","Toggle Line Comment"),"toggleLineComment:","/")
format.bind(ui("切换 Markdown 任务","Toggle Markdown Tasks"),"toggleMarkdownTasks:","\r").keyEquivalentModifierMask = [.command]
format.addItem(.separator())
let numericSort = NSMenu()
for (i,action) in RowAction.allCases.enumerated() {
    if action.numeric {
        if numericSort.items.isEmpty {
            format.addItem(withTitle:ui("按数值排序","Sort by Number"),action:nil,keyEquivalent:"").submenu = numericSort
        }
        numericSort.bind(localizedTitle(action.rawValue),"processRows:","").tag = i
        continue
    }
    if action == .reverse || action == .empty || action == .toSpaces { format.addItem(.separator()) }
    format.bind(localizedTitle(action.rawValue),"processRows:","").tag = i
}
format.addItem(.separator())
for (i,f) in Encoding.allCases.enumerated() {
    format.bind(ui("转为 ","Convert to ") + f.rawValue,"chooseEncoding:","").tag = i
}
format.addItem(.separator())
for (i,f) in Ending.allCases.enumerated() {
    format.bind(ui("换行转为 ","Line Endings: ") + f.rawValue,"chooseEnding:","").tag = i
}
let languages = menu(ui("语言","Syntax"))
for (index,lang) in Language.allCases.enumerated() {
    languages.bind(localizedTitle(lang.rawValue),"chooseLanguage:","").tag = index
}
let windows = menu(ui("窗口","Window"))
windows.bind(ui("快速切换文档…","Switch Document…"),"switchDocument:","p").keyEquivalentModifierMask = [.command,.control]
let viewMenu = menu(ui("显示","View"))
_ = viewMenu.bind(ui("文档统计…","Document Statistics…"),"showStatistics:","i")
viewMenu.bind(ui("Markdown 预览","Markdown Preview"),"toggleReader:","v").keyEquivalentModifierMask = [.control,.command]
_ = viewMenu.bind(ui("预览跟随源码滚动","Preview Follows Source"),"toggleReaderFollow:","")
_ = viewMenu.bind(ui("放大","Zoom In"),"zoomIn:","=")
_ = viewMenu.bind(ui("缩小","Zoom Out"),"zoomOut:","-")
_ = viewMenu.bind(ui("实际大小","Actual Size"),"zoomReset:","0")
viewMenu.addItem(.separator())
viewMenu.bind(ui("文件夹侧边栏","Folder Sidebar"),"toggleExplorer:","s").keyEquivalentModifierMask = [.command,.control]
viewMenu.bind(ui("折叠或展开当前块","Toggle Fold"),"toggleFold:","[").keyEquivalentModifierMask = [.control,.command]
viewMenu.bind(ui("全部折叠","Fold All"),"foldAtLevel:","[").keyEquivalentModifierMask = [.control,.option,.command]
let levelMenu = NSMenu()
viewMenu.addItem(withTitle:ui("按层级折叠","Fold at Level"),action:nil,keyEquivalent:"").submenu = levelMenu
for depth in 1...7 {
    levelMenu.bind(ui("层级 ","Level ") + String(depth),"foldAtLevel:","").tag = depth
}
viewMenu.bind(ui("全部展开","Unfold All"),"expandFolds:","]").keyEquivalentModifierMask = [.control,.command]
viewMenu.bind(ui("自动换行","Wrap"),"toggleWrap:","w").keyEquivalentModifierMask = [.option,.command]
_ = viewMenu.bind(ui("高亮选中的同名标识符","Highlight Selected Identifier"),"toggleSmartHighlight:","")
viewMenu.bind(ui("显示空白字符","Show Invisibles"),"toggleInvisibles:",".").keyEquivalentModifierMask = [.command,.option]
viewMenu.bind(ui("显示行号","Show Line Numbers"),"toggleNumbers:","l").keyEquivalentModifierMask = [.option,.command]
viewMenu.bind(ui("显示或隐藏工具栏","Toggle Toolbar"),"toggleToolbarShown:","t").keyEquivalentModifierMask = [.command,.option]
_ = viewMenu.bind(ui("自定义工具栏…","Customize Toolbar…"),"runToolbarCustomizationPalette:","")
viewMenu.addItem(.separator())
for (tag,label) in [ui("首个区块","First Page"),ui("上一区块","Previous Page"),ui("下一区块","Next Page"),ui("最后区块","Last Page")].enumerated() {
    let key = tag == 1 ? "[" : tag == 2 ? "]" : ""
    let item = viewMenu.bind(label,"changePage:",key)
    item.tag = tag
    item.keyEquivalentModifierMask = [.option,.command]
}
viewMenu.bind(ui("跳转到区块…","Go to Page…"),"promptPage:","j").keyEquivalentModifierMask = [.option,.command]
_ = windows.bind(ui("最小化","Minimize"),"performMiniaturize:","m")
_ = windows.bind(ui("上一标签","Previous Tab"),"selectPreviousTab:","{")
_ = windows.bind(ui("下一标签","Next Tab"),"selectNextTab:","}")
app.windowsMenu = windows
app.mainMenu = bar
app.setActivationPolicy(.regular)
#if SELF_TEST
if CommandLine.arguments.contains("--large-test") {
    do { try testPaged() } catch { fputs("FAIL: \(error)\n",stderr); exit(1) }
    exit(0)
}
if CommandLine.arguments.contains("--test") {
    do { try testInterface(); try testEditor() } catch { fputs("FAIL: \(error)\n",stderr); exit(1) }
    exit(0)
}
#endif
app.activate(ignoringOtherApps:true)
app.run()
