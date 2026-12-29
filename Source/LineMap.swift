import Foundation

/// Relative line ends in bounded UTF-16 blocks. An end belongs to the
/// block containing the final separator code unit, including LF in CRLF.
final class LineMap {
    private struct Block {
        var start: Int
        var previous: Int
        let length: Int
        let ends: [UInt16]
        var limit: Int { start + length }
        var count: Int { previous + ends.count }
    }

    private static let capacity = 16384
    private var blocks: [Block] = []
    private var covered: Int { blocks.last?.limit ?? 0 }
    private var buffer = [UInt16](repeating: 0, count: capacity + 1)

    private func scan(_ text: NSString, _ start: Int, _ end: Int, _ previous: Int) -> Block {
        let n = end - start
        let size = n + (end < text.length ? 1 : 0)
        text.getCharacters(&buffer, range: NSRange(location: start, length: size))
        var ends: [UInt16] = []
        buffer.withUnsafeBufferPointer { p in
            for i in 0..<n {
                switch p[i] {
                case 13 where i+1 < size && p[i+1] == 10: continue
                case 10, 13, 0x85, 0x2028, 0x2029: ends.append(UInt16(i+1))
                default: break
                }
            }
        }
        return Block(start: start, previous: previous, length: n, ends: ends)
    }

    private func extend(_ text: NSString, through offset: Int, lines: Int = .max) {
        let limit = min(text.length, offset)
        while covered < limit && (blocks.last?.count ?? 0) < lines {
            let start = covered
            let block = scan(text, start, min(start + Self.capacity, text.length), blocks.last?.count ?? 0)
            blocks.append(block)
        }
    }

    private func first(_ matches: (Block) -> Bool) -> Int {
        var lo = 0, hi = blocks.count
        while lo < hi {
            let mid = (lo + hi) / 2
            if matches(blocks[mid]) { hi = mid } else { lo = mid + 1 }
        }
        return lo
    }

    func edited(_ text: NSString, range: NSRange, delta: Int) {
        guard !blocks.isEmpty, range.location <= covered else { return }
        let oldEnd = NSMaxRange(range) - delta
        // Include the left neighbour: adding/removing LF changes a preceding CR.
        let left = first { $0.limit > max(0, range.location - 1) }
        var right = first { $0.start >= oldEnd }
        if right < blocks.count && blocks[right].start + delta - blocks[left].start < Self.capacity / 3 { right += 1 }
        let start = blocks[left].start
        let end = min(text.length, (right == blocks.count ? covered : blocks[right].start) + delta)
        var cursor = start, previous = blocks[left].previous
        var replacement: [Block] = []
        while cursor < end {
            let parts = (end - cursor + Self.capacity - 1) / Self.capacity
            let b = scan(text, cursor, cursor + (end - cursor) / parts, previous)
            replacement.append(b)
            previous = b.count
            cursor = b.limit
        }
        let change = previous - (right == blocks.count ? blocks.last!.count : blocks[right].previous)
        if change != 0 || delta != 0 {
            for i in right..<blocks.count {
                blocks[i].start += delta
                blocks[i].previous += change
            }
        }
        blocks.replaceSubrange(left..<right, with: replacement)
    }

    func offset(_ text: NSString, line: Int) -> Int? {
        guard line > 0 else { return nil }
        if line == 1 { return 0 }
        let target = line - 1
        extend(text, through: text.length, lines: target)
        let i = first { $0.count >= target }
        guard i < blocks.count else { return nil }
        let b = blocks[i]
        return b.start + Int(b.ends[target - b.previous - 1])
    }

    func position(_ text: NSString, at index: Int) -> (Int,Int) {
        let pos = min(max(0,index),text.length)
        if pos == 0 { return (1,1) }
        extend(text, through: pos)
        let b = blocks[first { $0.limit >= pos }]
        var lo = 0, hi = b.ends.count
        while lo < hi {
            let mid = (lo + hi) / 2
            if Int(b.ends[mid]) <= pos - b.start { lo = mid+1 } else { hi = mid }
        }
        let line = b.previous + lo + 1
        let start = lo > 0 ? b.start + Int(b.ends[lo-1]) : offset(text, line: line)!
        return (line, pos-start+1)
    }
}
