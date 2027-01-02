import Cocoa

func testMarkdown() throws {
    let source = "# 项目🙂 ###\r\n- **Notes** [guide](guide.md) `swift`\r\n~~~~txt\n# hidden\n~~~\n## hidden\n~~~~\n  ## C#\n#no\n####### skip\n### 结论\n```\n# sample"
    let s = source as NSString
    verify(Language.detect(URL(fileURLWithPath:"README.MD")) == .markdown)
    let headings = SymbolIndex.scan(s,language:.markdown)
    verify(headings.map(\.name) == ["项目🙂","C#","结论"] && headings.map(\.line) == [1,8,11])
    verify(headings[1].column == 6 && headings[1].kind == "h2")
    verify(headings.allSatisfy { s.substring(with:$0.range) == $0.name })
    verify(SymbolIndex.scan(s,language:.markdown,start:4,limit:1).first?.name == "C#")
    var tokens:[String:NSColor] = [:]
    Language.markdown.highlight(source) { r,c in tokens[s.substring(with:r)] = c }
    verify(tokens["# hidden"] == ReaderInk.teal && tokens["# 项目🙂 ###"] == ReaderInk.title)
    verify(tokens["-"] == ReaderInk.teal && tokens["**Notes**"] == ReaderInk.violet && tokens["[guide](guide.md)"] == ReaderInk.title && tokens["`swift`"] == ReaderInk.violet)
    let setext = "  项目🙂  \r\n=====  \r\n\r\nOverview\n  ---\n\n# End\n"
    let outline = SymbolIndex.scan(setext as NSString,language:.markdown)
    verify(outline.map(\.name) == ["项目🙂","Overview","End"])
    verify(outline.map(\.line) == [1,4,7] && outline.map(\.kind) == ["h1","h2","h1"])
    verify(outline[0].column == 3 && outline[0].length == 4)
    verify(SymbolIndex.scan(setext as NSString,language:.markdown,start:2,limit:1).first?.name == "Overview")
    let preview = MarkdownReader.render(setext)
    verify(preview.string.contains("项目🙂\n") && !preview.string.contains("===") && !preview.string.contains("━━"))
    let h1 = preview.attribute(.font,at:0,effectiveRange:nil) as! NSFont
    let h2 = preview.attribute(.font,at:(preview.string as NSString).range(of:"Overview").location,effectiveRange:nil) as! NSFont
    verify(h1.pointSize > h2.pointSize && h2.pointSize > 15)
    var underlined = [String]()
    Language.markdown.highlight(setext) { r,c in
        if c == ReaderInk.title { underlined.append((setext as NSString).substring(with:r)) }
    }
    verify(underlined.count == 3)
    let exclusions = "~~~\nHidden\n===\n~~~\n- item\n---\n\n> quote\n===\n\nTitle\n--- extra\n\n    code\n---\n"
    verify(SymbolIndex.scan(exclusions as NSString,language:.markdown).isEmpty)
    verify(MarkdownReader.render(exclusions).string.contains("━━"))
    print("PASS SETEXT Markdown H1/H2, styling, CRLF, Unicode offsets, pagination and exclusions")
    for kind in [MarkdownAlert.note,.tip,.important,.warning,.caution] {
        let sample = "> [!\(kind.rawValue)]\r\n> **First**\r\n>\r\n> Second | value\r\n\r\n> Plain"
        let rendered = MarkdownReader.render(sample)
        verify(rendered.string.hasPrefix(kind.title+"\nFirst\n\nSecond | value\n"))
        let panels = PanelIndex(rendered).intersecting(NSRange(location:0,length:rendered.length))
        verify(panels.count == 2 && panels.first!.tag == "alert:0:"+kind.rawValue && panels.last!.tag == "quote")
        verify(rendered.attribute(.foregroundColor,at:0,effectiveRange:nil) as? NSColor == kind.color)
    }
    let separate = MarkdownReader.render("> [!NOTE]\n> A\n> [!NOTE]\n> B\n\n~~~\n> [!TIP]\n~~~\n> [!OTHER]")
    verify(separate.string.contains("> [!TIP]") && separate.string.contains("[!OTHER]"))
    verify(PanelIndex(separate).intersecting(NSRange(location:0,length:separate.length)).count == 4)
    print("PASS ALERTS five kinds, multiline, blank quote, adjacent cards, inline text and fenced exclusions")
    let server = MCPServer(snapshot:source,language:.markdown)
    _ = server.handle(#"{"jsonrpc":"2.0","id":1,"method":"initialize"}"#)
    let response = server.handle(#"{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"document_symbols","arguments":{"start":4,"query":"c#"}}}"#)!
    let content = (response["result"] as! Object)["content"] as! [[String:String]]
    let result = try JSONSerialization.jsonObject(with:Data(content[0]["text"]!.utf8)) as! Object
    let hits = result["symbols"] as! [Object]
    verify(hits.count == 1 && hits[0]["line"] as? Int == 8)
    let doc = Note()
    doc.makeWindowControllers()
    defer { doc.close() }
    verify(doc.setVimOptions("ft=md") && doc.active == .markdown)
    let t = doc.editor!
    t.string = "笔记"
    t.cursor(0)
    t.toggleLineComment(nil)
    verify(t.string == "<!--笔记-->")
    t.toggleLineComment(nil)
    verify(t.string == "笔记")
    let table = MarkdownReader.render("A | B | C\r\n:---|:---:|---:\r\n**甲** | ab\\|cd | `42`\r\n\r\n~~~\nX|Y\n---|---\n~~~")
    let tableText = table.string as NSString
    verify(table.string.contains("甲\nab|cd\n42\n") && table.string.contains("X|Y\n---|---"))
    for (column,word) in ["甲","ab|cd","42"].enumerated() {
        let pos = tableText.range(of:word).location
        let style = table.attribute(.paragraphStyle,at:pos,effectiveRange:nil) as! NSParagraphStyle
        let block = style.textBlocks.first as! NSTextTableBlock
        verify(block.startingRow == 1 && block.startingColumn == column && block.table.numberOfColumns == 3)
        verify(style.alignment == [NSTextAlignment.left,.center,.right][column])
    }
    verify(MarkdownReader.render("x|y\nnot|table").string == "x|y\nnot|table\n")
    print("PASS TABLE native cells, alignment, inline styles, escaped pipe, CRLF, fenced and malformed rows")
    let originalWidth = t.enclosingScrollView!.frame.width
    t.string = "# Before"
    doc.toggleReader(nil)
    let reader = doc.reader!
    verify(!reader.text.isEditable && t.enclosingScrollView!.frame.width < originalWidth)
    t.string = "# After🙂\n- [x] **完成**\n[site](https://example.org)\n![test](https://example.org/a.png)"
    RunLoop.main.run(until:Date().addingTimeInterval(0.6))
    verify(reader.text.string.hasPrefix("After🙂") && reader.text.string.contains("☑  完成"))
    let storage = reader.text.textStorage!
    storage.enumerateAttributes(in:NSRange(location:0,length:storage.length)) { attrs,_,_ in
        verify(attrs[.attachment] == nil && attrs[.link] == nil)
    }
    verify((storage.attribute(.font,at:0,effectiveRange:nil) as! NSFont).pointSize == 27)
    doc.toggleNumbers(nil)
    verify(reader.pane.frame.minX == t.enclosingScrollView!.frame.maxX)
    doc.toggleNumbers(nil)
    let snapshot = t.string
    doc.toggleReader(nil)
    verify(doc.reader == nil && t.string == snapshot && t.enclosingScrollView!.frame.width == originalWidth)
    print("PASS PREVIEW latest edit, heading, task, no URL actions or attachments, gutter resize, source preserved")
    if let path = ProcessInfo.processInfo.environment["SN_MARKDOWN"] {
        t.string = """
        Field notes · 开发笔记
        ======================

        > [!TIP]
        > Press **⌘K** to find a command.

        > [!IMPORTANT]
        > Save a copy before editing.

        Swift example
        -------------

        ```swift
        let message = "Hello, 世界!"
        for index in 1...3 {
            print(index, message)
        }
        ```

        ## Checklist

        - [x] **Preview**  [Markdown guide](guide.md)
        - [ ] Try `⌘Return` to complete a task

        | Mode | Action | Keys |
        | :--- | :---: | ---: |
        | **Vim** | 选中段落 | `vip` |
        | Emacs | 标记段落 | `⌥H` |
        """
        t.cursor(0)
        let window = t.window!
        window.setContentSize(NSSize(width:1100,height:800))
        window.title = "Notebook.md"
        window.appearance = NSAppearance(named:.aqua)
        window.orderFront(nil)
        doc.toggleReader(nil)
        doc.paint(); doc.update()
        RunLoop.main.run(until:Date().addingTimeInterval(0.7))
        let root = window.contentView!.superview!
        root.layoutSubtreeIfNeeded()
        let rep = root.bitmapImageRepForCachingDisplay(in:root.bounds)!
        root.cacheDisplay(in:root.bounds,to:rep)
        try rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:path))
        window.appearance = NSAppearance(named:.darkAqua)
        RunLoop.main.run(until:Date().addingTimeInterval(0.25))
        root.cacheDisplay(in:root.bounds,to:rep)
        try rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:path+".dark.png"))
        let v = doc.reader!.text
        verify(v.buttons.count == 1)
        let box = v.buttons.first!.value.0
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        verify(v.copyBlock(at:NSPoint(x:box.midX,y:box.midY),to:board))
        let copied = board.string(forType:.string)!
        verify(copied.hasPrefix("let message") && copied.hasSuffix("}") && !copied.contains("Swift example"))
        print("PASS CARD light/dark, isolated clipboard contains only code")

    }
    print("PASS MARKDOWN headings, fences, UTF16 offsets, colors, Vim ft=md, comments, MCP filtering")
}
