import Foundation

extension LineReader {
    func context(at point:Int,before:Int,after:Int) throws -> Object {
        func low(_ i:Int) -> Bool {
            i < text.length && (0xDC00...0xDFFF).contains(text.character(at:i))
        }
        guard (0...text.length).contains(point), (0...50).contains(before),
              (0...50).contains(after), !low(point) else { throw MCPError.invalid }
        let (line,column) = map.position(text,at:point)
        guard let first = map.offset(text,line:max(1,line-before)) else { throw MCPError.invalid }
        let last = map.offset(text,line:line+after+1) ?? text.length
        // Keep the anchor in view even for a single, very long minified line.
        let limit = 65536
        var left = max(first,min(point-limit/2,last-limit))
        var right = min(last,left+limit)
        if low(left) { left += 1 }
        if low(right) { right -= 1 }
        let (startLine,startColumn) = map.position(text,at:left)
        let range = NSRange(location:left,length:right-left)
        return ["text":text.substring(with:range),"offset":left,"length":range.length,
                "startLine":startLine,"startColumn":startColumn,
                "anchorOffset":point,"line":line,"column":column,
                "clippedBefore":left > first,"clippedAfter":right < last]
    }
}
