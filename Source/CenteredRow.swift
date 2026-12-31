import Cocoa

extension NSTableView {
    func centeredCell(_ id:NSUserInterfaceItemIdentifier, icon:Bool = false) -> NSTableCellView {
        if let cell = makeView(withIdentifier:id,owner:nil) as? NSTableCellView { return cell }
        let cell = NSTableCellView()
        cell.identifier = id
        let label = NSTextField(labelWithString:"")
        label.translatesAutoresizingMaskIntoConstraints = false
        label.maximumNumberOfLines = 1
        label.lineBreakMode = .byTruncatingMiddle
        label.setContentCompressionResistancePriority(.defaultLow,for:.horizontal)
        cell.addSubview(label)
        cell.textField = label
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo:cell.leadingAnchor,constant:icon ? 22 : 0),
            label.trailingAnchor.constraint(equalTo:cell.trailingAnchor),
            label.centerYAnchor.constraint(equalTo:cell.centerYAnchor)
        ])
        if icon {
            let image = NSImageView()
            image.translatesAutoresizingMaskIntoConstraints = false
            cell.addSubview(image)
            cell.imageView = image
            NSLayoutConstraint.activate([
                image.leadingAnchor.constraint(equalTo:cell.leadingAnchor),
                image.centerYAnchor.constraint(equalTo:cell.centerYAnchor),
                image.widthAnchor.constraint(equalToConstant:17),
                image.heightAnchor.constraint(equalToConstant:17)
            ])
        }
        return cell
    }
}

extension NSString {
    func drawCenteredRow(_ rect:NSRect,withAttributes attributes:[NSAttributedString.Key:Any]) {
        let h = ceil(size(withAttributes:attributes).height)
        draw(in:NSRect(x:rect.minX,y:rect.midY-h/2,width:rect.width,height:h),withAttributes:attributes)
    }
}
