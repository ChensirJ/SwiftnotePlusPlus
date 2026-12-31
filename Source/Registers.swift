import Cocoa

extension VimState {
    typealias Clip = (text:String,linewise:Bool)
    static func validRegister(_ key:String) -> Bool {
        guard key.utf8.count == 1, let c = key.utf8.first else { return false }
        return (65...90).contains(c) || (97...122).contains(c) || (48...57).contains(c)
            || key == "_" || key == "\"" || key == "-"
    }

    func clip(_ name:String?) -> Clip? {
        guard let name, name != "\"" else { return register }
        return clips[name.lowercased()]
    }

    // Keep the extra register bank per editor, with a bounded FIFO of writes.
    // The existing unnamed register still accepts a single large operation.
    private func store(_ value:Clip,_ key:String) {
        let units = value.text.utf16.count
        if let old = clips.removeValue(forKey:key) { clipUnits -= old.text.utf16.count }
        clipOrder.removeAll { $0 == key }
        guard units <= Self.clipBudget else { return }
        while clipUnits > Self.clipBudget-units, let oldest = clipOrder.first {
            clipOrder.removeFirst()
            if let old = clips.removeValue(forKey:oldest) { clipUnits -= old.text.utf16.count }
        }
        clips[key] = value
        clipOrder.append(key)
        clipUnits += units
    }

    func saveClip(_ value:Clip,operation:String,name:String?,ending:String) -> Bool {
        if name == "_" { return true }
        if let name, name != "\"" {
            let key = name.lowercased()
            var result = value
            if name != key, let previous = clips[key] {
                let gap = (previous.linewise || value.linewise) && previous.text.last?.isNewline != true ? ending : ""
                guard previous.text.utf16.count + gap.utf16.count + value.text.utf16.count <= Self.clipBudget else { return false }
                result = (previous.text + gap + value.text,previous.linewise || value.linewise)
            }
            guard result.text.utf16.count <= Self.clipBudget else { return false }
            store(result,key)
            register = result
            return true
        }
        register = value
        if operation == "y" {
            store(value,"0")
        } else if value.linewise || value.text.contains(where:{ $0.isNewline }) {
            // Rename existing entries rather than copying the deleted strings.
            if let last = clips.removeValue(forKey:"9") { clipUnits -= last.text.utf16.count }
            clipOrder.removeAll { $0 == "9" }
            for n in (1...8).reversed() {
                let from = String(n), to = String(n+1)
                if let prior = clips.removeValue(forKey:from), let i = clipOrder.firstIndex(of:from) {
                    clips[to] = prior
                    clipOrder[i] = to
                }
            }
            store(value,"1")
        } else { store(value,"-") }
        return true
    }
}
