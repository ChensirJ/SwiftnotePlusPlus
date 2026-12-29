import Cocoa
func testInterface() throws {
    let initial = Interface.chinese
    defer { Interface.chinese = initial }
    verify(file.title == (initial ? "文件":"File"))
    for zh in [false,true] {
        Interface.chinese = zh
        verify(localizedTitle(Language.plain.rawValue) == (zh ? "纯文本":"Plain Text"))
        let d = Note()
        d.makeWindowControllers()
        defer { d.close() }
        let t = d.editor!
        d.language = .swift
        t.string = """
        // Swiftnote++   /   \(ui("本地代码补全","Local code completion"))

        struct Notebook {
            let noteTitle: String
            var notes: [String] = []

            var noteCount: Int {
                notes.count
            }

            mutating func append(_ text: String) {
                guard !text.isEmpty else { return }
                notes.append(text)
            }

            func preview() {
                print(not
            }
        }
        """
        t.cursor((t.string as NSString).range(of:"print(not").location+9)
        d.paint()
        d.update()
        guard let path = ProcessInfo.processInfo.environment["SN_SCREEN"] else { continue }
        d.showFolder(URL(fileURLWithPath:FileManager.default.currentDirectoryPath))
        let window = t.window!
        window.title = "Notebook.swift"
        window.orderFront(nil)
        RunLoop.main.run(until:Date().addingTimeInterval(0.4))
        let request = CompletionRequest(t,automatic:false)!
        t.presentSuggestions(request,request.matches(),backward:false)
        let root = window.contentView!.superview!
        root.layoutSubtreeIfNeeded()
        let rep = root.bitmapImageRepForCachingDisplay(in:root.bounds)!
        root.cacheDisplay(in:root.bounds,to:rep)
        try rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:path+(zh ? "-zh.png":"-en.png")))
    }
    print("PASS LOCALE English / 简体中文")
}
