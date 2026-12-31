import Cocoa

func testPanelIndex() {
    let content = String(repeating:"## 中文🙂 Section\nSome **bold** and `code` text.\n",count:320)
    let source = String(repeating:content+"> Quote\n~~~swift\nlet n = 42\nprint(n)\n~~~\n",count:8)
    var lines = 0
    let aborted = MarkdownReader.render(source,cancelled:{ lines >= 37 }) { _,_ in lines += 1 }
    verify(lines == 37 && aborted.length == 0)
    let s = MarkdownReader.render(source)
    let whole = NSRange(location:0,length:s.length)
    let begin = ProcessInfo.processInfo.systemUptime
    let index = PanelIndex(s)
    let build = ProcessInfo.processInfo.systemUptime-begin
    func original(_ visible:NSRange) -> [PanelIndex.Panel] {
        var result:[PanelIndex.Panel] = []
        var i = visible.location
        while i < NSMaxRange(visible) {
            var r = NSRange()
            let tag = s.attribute(.mdPanel,at:i,longestEffectiveRange:&r,in:whole) as? String
            i = max(i+1,NSMaxRange(r))
            if let tag, r.length > 0 { result.append(.init(tag:tag,range:r)) }
        }
        return result
    }
    let panels = index.intersecting(whole)
    verify(panels.count == 16)
    var windows = (0..<300).map { NSRange(location:($0*373)%(s.length-1600),length:1600) }
    for block in panels {
        for p in [block.range.location-1,block.range.location,NSMaxRange(block.range)-1,NSMaxRange(block.range)] where p < s.length {
            windows.append(NSRange(location:p,length:1))
        }
    }
    let t0 = ProcessInfo.processInfo.systemUptime
    let expected = windows.map(original)
    let t1 = ProcessInfo.processInfo.systemUptime
    let actual = windows.map { Array(index.intersecting($0)) }
    let t2 = ProcessInfo.processInfo.systemUptime
    verify(actual == expected)
    print("PASS PANEL INDEX UTF16",source.utf16.count,"windows",windows.count,"original ms",(t1-t0)*1000,"index build ms",build*1000,"indexed ms",(t2-t1)*1000,"identical results, cancellation after 37 lines")
}
