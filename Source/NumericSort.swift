import Foundation

// Positions into the original UTF-8 buffer. No per-row string or floating-point conversion.
struct NumericKey {
    let rank:Int
    let whole:Range<Int>
    let fraction:Range<Int>

    init(_ bytes:[UInt8],_ body:Range<Int>,separator:UInt8?) {
        let end = body.upperBound
        func digit(_ i:Int) -> Bool { i < end && (48...57).contains(bytes[i]) }
        var i = body.lowerBound
        while i < end && !digit(i) {
            if bytes[i] == separator && digit(i+1) { break }
            i += 1
        }
        let missing = i == end
        let negative = i > body.lowerBound && bytes[i-1] == 45
        while i < end && bytes[i] == 48 { i += 1 }
        let a = i
        while digit(i) { i += 1 }
        whole = a..<i
        if i < end && bytes[i] == separator {
            i += 1
            let b = i
            while digit(i) { i += 1 }
            while i > b && bytes[i-1] == 48 { i -= 1 }
            fraction = b..<i
        } else { fraction = i..<i }
        rank = missing ? -2 : whole.isEmpty && fraction.isEmpty ? 0 : negative ? -1 : 1
    }

    func compare(_ other:Self,_ base:UnsafePointer<UInt8>) -> Int {
        if rank != other.rank { return rank-other.rank }
        if rank == 0 || rank == -2 { return 0 }
        if whole.count != other.whole.count { return rank*(whole.count-other.whole.count) }
        if !whole.isEmpty {
            let cmp = memcmp(base+whole.lowerBound,base+other.whole.lowerBound,whole.count)
            if cmp != 0 { return rank*Int(cmp) }
        }
        let n = min(fraction.count,other.fraction.count)
        if n > 0 {
            let cmp = memcmp(base+fraction.lowerBound,base+other.fraction.lowerBound,n)
            if cmp != 0 { return rank*Int(cmp) }
        }
        return rank*(fraction.count-other.fraction.count)
    }
}

extension RowAction {
    var numeric:Bool {
        switch self {
        case .integer,.integerDesc,.decimal,.decimalDesc,.comma,.commaDesc: return true
        default: return false
        }
    }
}
