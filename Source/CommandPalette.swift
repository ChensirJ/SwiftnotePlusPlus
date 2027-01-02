import Cocoa

extension Note {
    @objc func showPalette(_ sender:Any?) {
        guard let window = editor.window, window.attachedSheet == nil, switcher == nil,
              !editor.hasMarkedText() else { return }
        editor.clearSuggestions()
        window.makeFirstResponder(editor)
        let sheet = DocumentSwitcher(commands:true)
        switcher = sheet
        sheet.loadCommands()
        window.beginSheet(sheet.panel) { [weak self,weak sheet] result in
            guard let self, let sheet else { return }
            self.switcher = nil
            guard result == .OK, self.editor.window === window, window.isVisible else { return }
            window.makeFirstResponder(self.editor)
            DispatchQueue.main.async { [weak self] in
                guard let self, self.editor.window === window, window.isKeyWindow,
                      window.attachedSheet == nil, !self.editor.hasMarkedText() else { return }
                sheet.runCommand()
            }
        }
        sheet.panel.makeFirstResponder(sheet.search)
    }
}

extension NSMenuItem {
    var shortcutLabel:String {
        guard !keyEquivalent.isEmpty else { return "" }
        let flags = keyEquivalentModifierMask
        var result = ""
        if flags.contains(.control) { result += "⌃" }
        if flags.contains(.option) { result += "⌥" }
        if flags.contains(.shift) || keyEquivalent.first?.isUppercase == true { result += "⇧" }
        if flags.contains(.command) { result += "⌘" }
        switch keyEquivalent {
        case "\r": return result+"↩"
        case " ": return result+"Space"
        case "\t": return result+"⇥"
        default: return result+keyEquivalent.uppercased()
        }
    }
}

extension NSMenuItem {
    // Only searchable names, never selectors supplied by the user.
    var commandName:String? {
        guard let action else { return nil }
        switch NSStringFromSelector(action) {
        case "selectFiles:": return "find-file"
        case "saveDocument:": return "save-buffer"
        case "copyWholeLines:": return "copy-lines"
        case "cutWholeLines:": return "cut-lines"
        case "duplicateBuffer:": return "duplicate-buffer"
        case "saveChangedDocuments:": return "save-all-buffers"
        case "saveDocumentAs:": return "write-file"
        case "selectAll:": return "mark-whole-buffer"
        case "showStatistics:": return "count-words"
        case "jump": return "goto-line"
        case "undo:": return "undo"
        case "redo:": return "undo-redo"
        case "toggleLineComment:": return "comment-dwim"
        case "suggestCode:": return "completion-at-point"
        case "showSymbols:": return "imenu"
        case "convertSelection:":
            switch SelectionCodec(rawValue:tag) {
            case .hex: return "hex-encode-region"
            case .fromHex: return "hex-decode-region"
            case .json: return "json-quote-region"
            case .fromJSON: return "json-unquote-region"
            case .base64: return "base64-encode-region"
            case .fromBase64: return "base64-decode-region"
            case .percent: return "url-encode-region"
            case .fromPercent: return "url-decode-region"
            default: return nil
            }
        case "changeLetterCase:":
            switch LetterCase(rawValue:tag) {
            case .upper: return "upcase-region"
            case .lower: return "downcase-region"
            case .title: return "capitalize-region"
            case .sentence: return "sentence-case-region"
            case .sentencePreserving: return "capitalize-sentence-initials"
            default: return nil
            }
        case "processRows:":
            guard RowAction.allCases.indices.contains(tag) else { return nil }
            switch RowAction.allCases[tag] {
            case .asc: return "sort-lines"
            case .shuffle: return "shuffle-lines"
            case .reverse: return "reverse-region"
            case .expandAll: return "untabify"
            case .compactAll: return "tabify"
            case .unique: return "delete-duplicate-lines"
            case .right: return "delete-trailing-whitespace"
            default: return nil
            }
        default: return nil
        }
    }
}
