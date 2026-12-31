import Cocoa

final class SaveAll:NSObject,NSMenuItemValidation {
    var available:Bool {
        guard !liveMode, !docs.restoringSession else { return false }
        var changed = false
        for document in docs.documents {
            guard let note = document as? Note, note.sharing == nil else { return false }
            guard note.isDocumentEdited else { continue }
            guard let editor = note.editor, !editor.hasMarkedText(), !editor.transforming,
                  !editor.tape.playing, editor.window?.attachedSheet == nil else { return false }
            changed = true
        }
        return changed
    }

    func validateMenuItem(_ item:NSMenuItem) -> Bool { available }

    @objc func saveChangedDocuments(_ sender:Any?) {
        guard available else { return }
        docs.saveAllDocuments(sender)
    }
}
