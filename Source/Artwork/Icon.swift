import Cocoa

func color(_ rgb:Int, _ alpha:CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat(rgb >> 16)/255,green: CGFloat((rgb >> 8)&255)/255,
            blue:CGFloat(rgb&255)/255,alpha:alpha)
}

func icon(_ n:Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:n,pixelsHigh:n,bitsPerSample:8,
        samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
    NSGraphicsContext.saveGraphicsState()
    let ctx = NSGraphicsContext(bitmapImageRep:rep)!
    NSGraphicsContext.current = ctx
    let cg = ctx.cgContext
    let scale = CGFloat(n)/1024
    cg.scaleBy(x:scale,y:scale)
    func tile(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat,_ radius:CGFloat) -> NSBezierPath {
        NSBezierPath(roundedRect:NSRect(x:x,y:y,width:w,height:h),xRadius:radius,yRadius:radius)
    }
    func gradient(_ path:NSBezierPath,_ colors:[Int],_ angle:CGFloat = 75) {
        NSGradient(colors:colors.map {color($0)})!.draw(in:path,angle:angle)
    }
    func shadow(_ path:NSBezierPath,_ dy:CGFloat,_ blur:CGFloat) {
        cg.saveGState()
        cg.setShadow(offset:CGSize(width:0,height:dy*scale),blur:blur*scale,color:color(0x001530,0.45).cgColor)
        color(0x173663).setFill()
        path.fill()
        cg.restoreGState()
    }
    let base = tile(100,100,824,824,190)
    shadow(base,-14,26)
    gradient(base,[0x102048,0x184a85,0x14a7bf],65)
    color(0xffffff,0.26).setStroke()
    base.lineWidth = 5
    base.stroke()

    // Folded page. The long slash doubles as the spine of the code glyph.
    let sheet = NSBezierPath()
    sheet.move(to:.init(x:326,y:218))
    sheet.line(to:.init(x:698,y:218))
    sheet.curve(to:.init(x:778,y:298),controlPoint1:.init(x:750,y:218),controlPoint2:.init(x:778,y:246))
    sheet.line(to:.init(x:778,y:652))
    sheet.line(to:.init(x:624,y:806))
    sheet.line(to:.init(x:326,y:806))
    sheet.curve(to:.init(x:246,y:726),controlPoint1:.init(x:274,y:806),controlPoint2:.init(x:246,y:778))
    sheet.line(to:.init(x:246,y:298))
    sheet.curve(to:.init(x:326,y:218),controlPoint1:.init(x:246,y:246),controlPoint2:.init(x:274,y:218))
    sheet.close()
    shadow(sheet,-15,22)
    gradient(sheet,[0xb9def5,0xf0fcff,0xffffff])
    let fold = NSBezierPath()
    fold.move(to:.init(x:624,y:806))
    fold.line(to:.init(x:624,y:700))
    fold.curve(to:.init(x:672,y:652),controlPoint1:.init(x:624,y:668),controlPoint2:.init(x:640,y:652))
    fold.line(to:.init(x:778,y:652))
    fold.close()
    shadow(fold,-6,12)
    gradient(fold,[0x77bce1,0xc5faff],45)
    let mark = NSBezierPath()
    mark.move(to:.init(x:505,y:660))
    mark.line(to:.init(x:360,y:518))
    mark.line(to:.init(x:505,y:376))
    mark.lineJoinStyle = .round
    mark.lineCapStyle = .round
    mark.lineWidth = n < 64 ? 88 : 76
    color(0x124476).setStroke()
    mark.stroke()
    for x:CGFloat in [647,817] {
        let plus = NSBezierPath()
        plus.move(to:.init(x:x-54,y:487))
        plus.line(to:.init(x:x+54,y:487))
        plus.move(to:.init(x:x,y:433))
        plus.line(to:.init(x:x,y:541))
        plus.lineWidth = 95
        plus.lineCapStyle = .round
        color(0x123863).setStroke()
        plus.stroke()
        plus.lineWidth = 56
        color(0x53fcd8).setStroke()
        plus.stroke()
    }
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using:.png,properties:[:])!
}
let folder = URL(fileURLWithPath:CommandLine.arguments[1])
for size in [16,32,128,256,512] {
    for k in [1,2] {
        let name = "icon_\(size)x\(size)" + (k == 2 ? "@2x" : "") + ".png"
        try icon(size*k).write(to:folder.appendingPathComponent(name))
    }
}
