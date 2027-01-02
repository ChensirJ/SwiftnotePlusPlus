import Foundation
struct ReferenceCounts {
    var lines = 1, words = 0, characters = 0, visible = 0
    let bytes:Int, units:Int
    init(_ text:String) {
        bytes = text.utf8.count
        units = text.utf16.count
        var inside = false
        for ch in text {
            characters += 1
            if ch == "\n" || ch == "\r\n" || ch == "\r" || ch == "\u{85}" || ch == "\u{2028}" || ch == "\u{2029}" { lines += 1 }
            if !ch.isWhitespace { visible += 1 }
            let word = ch.isLetter || ch.isNumber || ch == "_"
            if word && !inside { words += 1 }
            inside = word
        }
    }
    var values:[Int] { [lines,words,characters,visible,units,bytes] }
}

func testFastCounts() {
    let ascii = String(decoding:Array(UInt8(0)...127),as:UTF8.self)
    for value in ["", ascii, ascii+ascii, "a\r\n\n\r\rb\u{b}\u{c}0_\t", "世界🍎\r\n", "e\u{301} 🇨🇳",ascii+"🙂"] {
        verify(TextCounts(value).values == ReferenceCounts(value).values)
    }
    for range in [0x3400...0x4DBF,0x4E00...0x9FFF,0x1F600...0x1F64F] {
        var all = ""
        for n in range { all.unicodeScalars.append(Unicode.Scalar(n)!); all.append(" ") }
        verify(TextCounts(all).values == ReferenceCounts(all).values)
    }
    let prefix = "中a_9　B、。！？，：；（）‘’‚‛“”—…🙂\r\n"
    for tail in ["", "中\u{FE00}", "a\u{301}", "🙂‍↔️", "🇨🇳", "👩🏽‍💻", "1️⃣", "𠮷", "\u{2029}"] {
        let sample = prefix + tail
        verify(TextCounts(sample).values == ReferenceCounts(sample).values)
    }
    var seed:UInt64 = 19
    for length in 0..<256 {
        let sample = String(decoding:(0..<length).map { _ -> UInt8 in
            seed = seed &* 6364136223846793005 &+ 1
            return UInt8(seed >> 57)
        },as:UTF8.self)
        verify(TextCounts(sample).values == ReferenceCounts(sample).values)
    }
    let large = String(repeating:"let alpha_42 = 12 + beta;\r\n",count:400000)
    func measure(_ f:() -> [Int]) -> ([Int],Double) {
        let start = ProcessInfo.processInfo.systemUptime
        let result = f()
        return (result,(ProcessInfo.processInfo.systemUptime-start)*1000)
    }
    var old = [Double](), new = [Double]()
    for _ in 0..<3 {
        let baseline = measure { ReferenceCounts(large).values }
        let fast = measure { TextCounts(large).values }
        verify(baseline.0 == fast.0)
        old.append(baseline.1); new.append(fast.1)
    }
    print("PASS FAST COUNTS bytes",large.utf8.count,"baseline ms",old,"fast ms",new,"median ratio",old.sorted()[1]/new.sorted()[1])
    let mixed = String(repeating:"hello_1 世界🙂\r\n",count:100000)
    old.removeAll(); new.removeAll()
    for _ in 0..<3 {
        let baseline = measure { ReferenceCounts(mixed).values }
        let fast = measure { TextCounts(mixed).values }
        verify(baseline.0 == fast.0)
        old.append(baseline.1); new.append(fast.1)
    }
    print("PASS MIXED COUNTS bytes",mixed.utf8.count,"baseline ms",old,"fast ms",new,"median ratio",old.sorted()[1]/new.sorted()[1])

}
