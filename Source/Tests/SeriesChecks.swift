import Cocoa

func testSeries() throws {
    let hex = NumberSeries(start:14,step:2,repeats:2,digits:3,radix:16)
    verify(hex.values(5) == ["00E","00E","010","010","012"])
    verify(NumberSeries(start:1,step:-2,repeats:1,digits:4,radix:2).values(3) == ["0001","-0001","-0011"])
    verify(NumberSeries(start:8,step:1,repeats:1,digits:0,radix:8).values(2) == ["10","11"])
    verify(NumberSeries(start:Int64.min,step:-1,repeats:1,digits:0,radix:10).values(1) == [String(Int64.min)])
    verify(NumberSeries(start:Int64.min,step:-1,repeats:1,digits:0,radix:10).values(2) == nil)
    verify(hex.values(4096)?.count == 4096 && hex.values(4097) == nil)
    let panel = NumberPanel(count:12)
    panel.fields[0].stringValue = String(Int64.max)
    panel.update()
    verify(panel.series == nil && !panel.alert.buttons[0].isEnabled)
    for (field,value) in zip(panel.fields,["10","5","1","3"]) { field.stringValue = value }
    panel.update()
    verify(panel.alert.buttons[0].isEnabled && panel.preview.stringValue.contains("065"))
    if let path = ProcessInfo.processInfo.environment["SN_SERIES"] {
        panel.alert.icon = NSImage(contentsOfFile:"Artwork/AppIcon.icns")
        panel.alert.layout()
        panel.alert.window.orderFront(nil)
        RunLoop.main.run(until:Date().addingTimeInterval(0.2))
        defer { panel.alert.window.orderOut(nil) }
        let root = panel.alert.window.contentView!
        root.layoutSubtreeIfNeeded()
        let rep = root.bitmapImageRepForCachingDisplay(in:root.bounds)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep:rep)
        NSColor.windowBackgroundColor.setFill()
        NSRect(x:0,y:0,width:CGFloat(rep.pixelsWide),height:CGFloat(rep.pixelsHigh)).fill()
        root.displayIgnoringOpacity(root.bounds,in:NSGraphicsContext.current!)
        NSGraphicsContext.restoreGraphicsState()
        try rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:path))
    }
    let d = Note()
    d.makeWindowControllers()
    defer { d.close() }
    let t = d.editor!
    let source = "aXX\r\nbXX\r\ncXX\r\ndXX"
    t.string = source
    t.selectRectangle(from:t.backing.length,to:1)
    let ranges = t.multi, revision = d.revision
    t.undoManager?.removeAllActions()
    let overflow = NumberSeries(start:Int64.max,step:1,repeats:1,digits:0,radix:10)
    verify(!t.insertSeries(overflow,revision:revision,ranges:ranges) && t.string == source)
    verify(!t.insertSeries(hex,revision:revision+1,ranges:ranges))
    verify(!t.insertSeries(hex,revision:revision,ranges:Array(ranges.reversed())))
    verify(t.insertSeries(hex,revision:revision,ranges:ranges))
    verify(t.string == "a00E\r\nb00E\r\nc010\r\nd010" && t.columnMode)
    t.undoManager?.undo()
    verify(t.string == source)
    t.setPoints([t.span(5,5),t.span(0,0)])
    verify(t.insertSeries(panel.series!,revision:d.revision,ranges:t.multi))
    verify(t.string == "010aXX\r\n015bXX\r\ncXX\r\ndXX")
    print("PASS SERIES preview, signed 64-bit, bases 2/8/10/16, repeat, overflow, stale guards, reversed columns, carets and undo")
}
