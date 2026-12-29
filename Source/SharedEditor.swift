import Cocoa

// AppKit and the selection token are only touched on the main thread.
// The server retains this capability, not a global "current document".
final class SharedEditor {
    private weak var note: Note?
    private let url: URL?
    private var ticket: (String,NSRange)?
    private var revision: UInt64 = 0
    var untouched:Bool { revision == 0 }

    init(_ note: Note) {
        self.note = note
        url = note.fileURL
        note.sharing = self
        note.update()
    }

    func validate() throws {
        guard let note, note.sharing === self, note.fileURL == url,
              !note.windowControllers.isEmpty else { throw MCPError.closed }
    }

    func changed(text:Bool) {
        if text { revision &+= 1 }
        ticket = nil
    }

    func stop() {
        ticket = nil
        if let note, note.sharing === self {
            note.sharing = nil
            note.update()
        }
        note = nil
    }

    func language() throws -> Language { try validate(); return note?.active ?? .common }
    func validateVersion(_ version:UInt64?) throws {
        try validate()
        guard revision == version else { throw MCPError.stale }
    }
    func snapshot(after version:UInt64?) throws -> (UInt64,String)? {
        try validate()
        guard revision != version else { return nil }
        guard let editor = note?.editor, let storage = editor.textStorage,
              storage.length <= 32*1024*1024 else { throw MCPError.large }
        return (revision,editor.string)
    }

    private func current() throws -> (Editor,NSRange,String) {
        try validate()
        guard let editor = note?.editor, editor.isEditable, !editor.hasMarkedText(),
              editor.multi.isEmpty, editor.selectedRanges.count == 1, let s = editor.textStorage else { throw MCPError.busy }
        let range = editor.selectedRange()
        guard range.length > 0 else { throw MCPError.empty }
        guard range.length <= 65536, NSMaxRange(range) <= s.length else { throw MCPError.large }
        return (editor,range,s.mutableString.substring(with:range))
    }

    func selection() throws -> Object {
        let (_,range,text) = try current()
        let token = UUID().uuidString
        ticket = (token,range)
        return ["token":token,"text":text,"offset":range.location,"length":range.length]
    }

    func replace(token:String,expected:String,text:String) throws {
        let (editor,range,original) = try current()
        guard ticket?.0 == token, ticket?.1 == range,
              original.utf8.elementsEqual(expected.utf8) else { throw MCPError.changed }
        ticket = nil
        editor.breakUndoCoalescing()
        editor.insertText(text,replacementRange:range)
        editor.breakUndoCoalescing()
        editor.undoManager?.setActionName(ui("MCP 替换选区","MCP Replace Selection"))
    }
}

func startSharing(_ file:URL) {
    docs.openDocument(withContentsOf:file,display:true) { document,_,error in
        guard let note = document as? Note, error == nil else {
            fputs("Cannot open shared text document\n",stderr)
            exit(1)
        }
        let session = SharedEditor(note)
        DispatchQueue.global(qos:.userInitiated).async {
            MCPServer(session:session).serve()
            DispatchQueue.main.async {
                session.stop()
                // Never close another document or discard a user's edits on EOF.
                if session.untouched, docs.documents.count == 1, docs.documents.first === note, !note.isDocumentEdited {
                    note.close()
                    NSApp.terminate(nil)
                }
            }
        }
    }
}
