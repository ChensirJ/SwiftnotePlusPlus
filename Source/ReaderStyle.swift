import Cocoa

extension NSAttributedString.Key {
    static let mdPanel = Self("SwiftnotePanel")
    static let mdChip = Self("SwiftnoteCodeChip")
}

enum MarkdownAlert:String {
    case note = "NOTE", tip = "TIP", important = "IMPORTANT", warning = "WARNING", caution = "CAUTION"

    var title:String {
        switch self {
        case .note: return ui("备注","Note")
        case .tip: return ui("技巧","Tip")
        case .important: return ui("重要","Important")
        case .warning: return ui("警告","Warning")
        case .caution: return ui("注意","Caution")
        }
    }
    var color:NSColor {
        switch self {
        case .note: return .systemBlue
        case .tip: return .systemGreen
        case .important: return .systemPurple
        case .warning: return .systemOrange
        case .caution: return .systemRed
        }
    }
    static func marker(_ text:String) -> MarkdownAlert? {
        guard text.utf8.count <= 32 else { return nil }
        let trimmed = text.trimmingCharacters(in:.whitespaces)
        guard trimmed.hasPrefix("[!"), trimmed.hasSuffix("]") else { return nil }
        return MarkdownAlert(rawValue:String(trimmed.dropFirst(2).dropLast()).uppercased())
    }
}

extension ReaderText {
    func drawPanels(_ dirty:NSRect) {
        guard let lm = layoutManager, let tc = textContainer,let s = textStorage,s.length > 0 else { return }
        let origin = textContainerOrigin
        let query = dirty.insetBy(dx:0,dy:-65).offsetBy(dx:-origin.x,dy:-origin.y)
        let glyphs = lm.glyphRange(forBoundingRect:query,in:tc)
        let visible = lm.characterRange(forGlyphRange:glyphs,actualGlyphRange:nil)
        guard visible.length > 0 else { return }
        for panel in panels.intersecting(visible) {
            let tag = panel.tag, r = panel.range
            guard NSMaxRange(r) <= s.length else { continue }
            let start = lm.glyphIndexForCharacter(at:r.location)
            let end = lm.glyphIndexForCharacter(at:NSMaxRange(r)-1)
            let first = lm.lineFragmentUsedRect(forGlyphAt:start,effectiveRange:nil)
            let last = lm.lineFragmentUsedRect(forGlyphAt:end,effectiveRange:nil)
            let alert = tag.hasPrefix("alert:") ? MarkdownAlert(rawValue:String(tag.split(separator:":").last ?? "")) : nil
            let tint = alert?.color ?? NSColor.systemTeal
            let quote = tag == "quote" || alert != nil
            let top = first.minY+origin.y-(quote ? 7 : 41)
            let box = NSRect(x:origin.x+4,y:top,width:max(1,tc.containerSize.width-8),height:last.maxY+origin.y-top+(quote ? 7 : 12))
            let path = NSBezierPath(roundedRect:box,xRadius:9,yRadius:9)
            (quote ? tint.withAlphaComponent(0.085) : NSColor.labelColor.withAlphaComponent(0.042)).setFill()
            path.fill()
            if quote {
                tint.setFill()
                NSBezierPath(roundedRect:NSRect(x:box.minX,y:box.minY+3,width:3,height:box.height-6),xRadius:1.5,yRadius:1.5).fill()
                continue
            }
            NSColor.labelColor.withAlphaComponent(0.10).setStroke()
            path.lineWidth = 1
            path.stroke()
            let label = String(tag.split(separator:":").last ?? "code").uppercased()
            let divider = box.minY+31
            NSColor.labelColor.withAlphaComponent(0.085).setFill()
            NSRect(x:box.minX,y:divider,width:box.width,height:1).fill()
            let heading:[NSAttributedString.Key:Any] = [.font:NSFont.monospacedSystemFont(ofSize:11,weight:.semibold),.foregroundColor:NSColor.secondaryLabelColor,.kern:0.8]
            (label as NSString).drawCenteredRow(NSRect(x:box.minX+14,y:top,width:max(0,box.width-108),height:31),withAttributes:heading)
            if box.width >= 126 {
                let button = NSRect(x:box.maxX-78,y:top+3,width:70,height:25)
                let done = copied == r.location
                let title = done ? ui("已复制","Copied") : ui("复制","Copy")
                let color:NSColor = done ? .systemGreen : .secondaryLabelColor
                let symbol = NSImage(systemSymbolName:done ? "checkmark" : "doc.on.doc",accessibilityDescription:title)
                symbol?.withSymbolConfiguration(.init(paletteColors:[color]))?.draw(in:NSRect(x:button.minX+7,y:button.minY+6,width:13,height:13),from:.zero,operation:.sourceOver,fraction:1,respectFlipped:true,hints:nil)
                (title as NSString).drawCenteredRow(NSRect(x:button.minX+25,y:button.minY,width:45,height:button.height),withAttributes:[.font:NSFont.systemFont(ofSize:12,weight:.medium),.foregroundColor:color])
                buttons[r.location] = (button,r)
            }
        }
        s.enumerateAttribute(.mdChip,in:visible) { attr,r,_ in
            guard attr != nil else { return }
            let range = lm.glyphRange(forCharacterRange:r,actualCharacterRange:nil)
            lm.enumerateEnclosingRects(forGlyphRange:range,withinSelectedGlyphRange:NSRange(location:NSNotFound,length:0),in:tc) { rect,_ in
                NSColor.systemIndigo.withAlphaComponent(0.09).setFill()
                NSBezierPath(roundedRect:rect.offsetBy(dx:origin.x,dy:origin.y).insetBy(dx:-2,dy:0),xRadius:4,yRadius:4).fill()
            }
        }
    }

    func copyBlock(at point:NSPoint,to board:NSPasteboard) -> Bool {
        guard reader?.printable == true, let s = textStorage else { return false }
        for (index,(rect,r)) in buttons where rect.contains(point) && NSMaxRange(r) <= s.length {
            let value = s.mutableString.substring(with:NSRange(location:r.location,length:r.length-1))
            board.clearContents()
            guard board.setString(value,forType:.string) else { return false }
            copied = index
            needsDisplay = true
            DispatchQueue.main.asyncAfter(deadline:.now()+1.3) { [weak self] in
                self?.copied = nil
                self?.needsDisplay = true
            }
            return true
        }
        return false
    }
}

enum ReaderInk {
    static func ink(_ day:Int,_ night:Int) -> NSColor {
        NSColor(name:nil) { appearance in
            let hex = appearance.bestMatch(from:[.darkAqua,.aqua]) == .darkAqua ? night : day
            return NSColor(srgbRed:CGFloat(hex >> 16)/255,green:CGFloat((hex >> 8)&255)/255,blue:CGFloat(hex&255)/255,alpha:1)
        }
    }
    static let title = ink(0x245989,0x91c7ff)
    static let teal = ink(0x08756f,0x67dace)
    static let violet = ink(0x6542ae,0xc4a3ff)
    static let string = ink(0x9d4325,0xffb087)
    static let number = ink(0x235cab,0x85c1ff)
    static func token(_ color:NSColor) -> NSColor {
        if color == .systemPurple { return violet }
        if color == .systemRed { return teal }
        if color == .systemOrange { return number }
        if color == .systemGreen { return .secondaryLabelColor }
        return color
    }
}
