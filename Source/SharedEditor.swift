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

    // Fixed diagnostics only: never log user paths, document names or contents.
    enum Preservation:String {
        case reused, revoked, replaced, moved, otherDocuments, changed, unsaved
        case multipleWindows, unavailable, sheet, composing
    }
    private(set) var preserved:Preservation?

    func disconnect(documents:[NSDocument],openedHere:Bool) -> Note? {
        precondition(Thread.isMainThread)
        defer { stop() }
        func keep(_ reason:Preservation) -> Note? {
            preserved = reason
            return nil
        }
        guard openedHere else { return keep(.reused) }
        guard let note else { return keep(.revoked) }
        guard note.sharing === self else { return keep(.replaced) }
        guard note.fileURL == url else { return keep(.moved) }
        guard documents.count == 1, documents.first === note else { return keep(.otherDocuments) }
        guard untouched else { return keep(.changed) }
        guard !note.isDocumentEdited else { return keep(.unsaved) }
        guard note.windowControllers.count == 1 else { return keep(.multipleWindows) }
        guard let window = note.windowControllers.first?.window else { return keep(.unavailable) }
        guard window.attachedSheet == nil else { return keep(.sheet) }
        guard !note.editor.hasMarkedText() else { return keep(.composing) }
        return note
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
    docs.openDocument(withContentsOf:file,display:true) { document,alreadyOpen,error in
        guard let note = document as? Note, error == nil else {
            fputs("Cannot open shared text document\n",stderr)
            exit(1)
        }
        let session = SharedEditor(note)
        DispatchQueue.global(qos:.userInitiated).async {
            MCPServer(session:session).serve()
            DispatchQueue.main.async {
                if let owned = session.disconnect(documents:docs.documents,openedHere:!alreadyOpen) {
                    owned.close()
                }
                if docs.documents.isEmpty {
                    NSApp.terminate(nil)
                    return
                }
                // A live editor may outlast the client. Release its pipes now;
                // do not leave closed descriptor numbers available for reuse.
                let reason = session.preserved?.rawValue ?? "remainingWindows"
                fputs("MCP disconnected; preserving editor state: \(reason).\n",stderr)
                detachTransport()
            }
        }
    }
}

func detachTransport() {
    fflush(stdout)
    fflush(stderr)
    let fd = open("/dev/null",O_RDWR)
    guard fd >= 0 else { return }
    for stream in [STDIN_FILENO,STDOUT_FILENO,STDERR_FILENO] where fd != stream {
        _ = dup2(fd,stream)
    }
    if fd > STDERR_FILENO { close(fd) }
}
