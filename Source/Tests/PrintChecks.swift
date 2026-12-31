import Cocoa
import PDFKit

func testPrinting() throws {
    let doc = Note()
    doc.makeWindowControllers()
    defer { doc.close() }
    let t = doc.editor!
    let settings = NSPrintInfo.shared.copy() as! NSPrintInfo
    settings.paperSize = NSSize(width:595,height:842)
    settings.leftMargin = 42
    settings.rightMargin = 42
    settings.topMargin = 42
    settings.bottomMargin = 42
    func pdf(_ selection:Bool,markdown:Bool = false) throws -> PDFDocument {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+".pdf")
        defer { try? FileManager.default.removeItem(at:url) }
        let info = settings.copy() as! NSPrintInfo
        info.jobDisposition = .save
        info.dictionary()[NSPrintInfo.AttributeKey.jobSavingURL] = url
        let job = (markdown ? doc.makeMarkdownJob(settings:info) : doc.makePrintJob(selectionOnly:selection,settings:info))!
        job.showsPrintPanel = false
        job.showsProgressPanel = false
        guard job.printInfo.jobDisposition == .save,
              job.printInfo.dictionary()[NSPrintInfo.AttributeKey.jobSavingURL] as? URL == url,
              job.run() else { throw CocoaError(.fileWriteUnknown) }
        let data = try Data(contentsOf:url)
        if !selection, let path = ProcessInfo.processInfo.environment[markdown ? "SN_READER_PDF" : "SN_PRINT"] {
            try data.write(to:URL(fileURLWithPath:path))
        }
        return PDFDocument(data:data)!
    }
    verify(doc.makePrintJob(selectionOnly:true,settings:settings) == nil)
    let lines = (1...180).map { String(format:"record_%03d", $0) }
    let sample = "HEAD\r\n" + lines.joined(separator:"\r\n") + "\r\n中文选择\r\nTAIL"
    t.string = sample
    t.showInvisibles = true
    let selected = t.backing.range(of:"中文选择")
    t.setSelectedRange(selected)
    t.undoManager?.removeAllActions()
    let revision = doc.revision
    let full = try pdf(false)
    let content = full.string ?? ""
    verify(full.pageCount >= 3 && content.contains("HEAD") && content.contains("TAIL"))
    for line in lines { verify(content.components(separatedBy:line).count == 2) }
    let part = try pdf(true)
    verify(part.pageCount == 1 && part.string?.trimmingCharacters(in:.whitespacesAndNewlines) == "中文选择")
    verify(t.selectedRange() == selected && t.string == sample && doc.revision == revision && t.undoManager?.canUndo == false)
    print("PASS PRINT PDF pages",full.pageCount,"180 unique lines, Chinese selection only, unchanged text, selection, revision and undo")
    verify(doc.makeMarkdownJob(settings:settings) == nil)
    doc.toggleReader(nil)
    t.string = "# Old"
    let markdown = """
    # Swiftnote++ · 笔记

    ## Keyboard reference

    | Mode | Command | Keys |
    | :--- | :---: | ---: |
    | **Vim** | Select paragraph | `vip` |
    | Emacs | Mark paragraph | Option-H |

    ## Code

    ```swift
    let value = 42
    ```

    **Ready** for review.
    """
    t.string = markdown
    t.setSelectedRange(t.backing.range(of:"Ready"))
    let mark = t.selectedRange(), version = doc.revision
    verify(doc.makeMarkdownJob(settings:settings) == nil)
    let deadline = Date().addingTimeInterval(3)
    while doc.reader?.printable != true && Date() < deadline {
        RunLoop.main.run(until:Date().addingTimeInterval(0.03))
    }
    verify(doc.reader?.printable == true)
    let formatted = try pdf(false,markdown:true)
    let body = formatted.string ?? ""
    let page = formatted.page(at:0)!
    let headerY = ["Mode","Command","Keys"].compactMap { formatted.findString($0,withOptions:[]).first?.bounds(for:page).midY }
    print("PDF header baselines",headerY)
    verify(headerY.count == 3 && headerY.max()! - headerY.min()! < 3)
    verify(formatted.pageCount == 1 && body.contains("Swiftnote++") && body.contains("笔记"))
    verify(body.contains("vip") && body.contains("Emacs") && body.contains("let value = 42"))
    verify(!body.contains("Old") && !body.contains("**") && !body.contains("# ") && !body.contains("---"))
    verify(t.string == markdown && t.selectedRange() == mark && doc.revision == version)
    t.string = "# Next"
    verify(doc.makeMarkdownJob(settings:settings) == nil)
    doc.toggleReader(nil)
    verify(doc.makeMarkdownJob(settings:settings) == nil)
    print("PASS RENDERED PDF heading, Chinese, table, fenced code, stale and closed preview rejected, source intact")
}
