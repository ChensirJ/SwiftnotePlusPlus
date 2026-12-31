import Foundation

extension LineReader {
    func resolve(line:Int,column:Int) throws -> Object {
        guard column > 0, let start = map.offset(text,line:line) else { throw MCPError.invalid }
        let next = map.offset(text,line:line+1)
        var end = next ?? text.length
        if next != nil {
            end -= 1
            if end > start && text.character(at:end) == 10 && text.character(at:end-1) == 13 { end -= 1 }
        }
        guard column-1 <= end-start else { throw MCPError.invalid }
        let offset = start + (column-1)
        guard offset == end || !(0xDC00...0xDFFF).contains(text.character(at:offset)) else { throw MCPError.invalid }
        return ["line":line,"column":column,"offset":offset,"lineOffset":start,
                "lineLength":end-start,"endingLength":(next ?? end)-end]
    }
}
