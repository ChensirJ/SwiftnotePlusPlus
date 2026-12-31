import Cocoa

// Immutable per rendered generation. A viewport may begin inside a long block.
struct PanelIndex {
    struct Panel:Equatable {
        let tag:String
        let range:NSRange
    }
    private var panels:[Panel] = []
    init(_ source:NSAttributedString? = nil) {
        guard let source else { return }
        source.enumerateAttribute(.mdPanel,in:NSRange(location:0,length:source.length)) { value,r,_ in
            if let tag = value as? String { panels.append(Panel(tag:tag,range:r)) }
        }
    }
    func intersecting(_ area:NSRange) -> ArraySlice<Panel> {
        guard area.length > 0 else { return panels[0..<0] }
        var lo = 0, hi = panels.count
        while lo < hi {
            let mid = (lo+hi)/2
            if NSMaxRange(panels[mid].range) <= area.location { lo = mid+1 }
            else { hi = mid }
        }
        var stop = lo
        while stop < panels.count && panels[stop].range.location < NSMaxRange(area) { stop += 1 }
        return panels[lo..<stop]
    }
}
