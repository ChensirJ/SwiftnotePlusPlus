import Cocoa

// Parse into values first. A failed :set must not leave a half-applied view.
private struct VimOptions {
    var numbers:Bool
    var wrap:Bool
    var list:Bool
    var indent:Indentation
    var language:Language

    static let syntax:[String:Language] = [
        "auto":.automatic, "text":.plain, "plain":.plain, "vim":.vim,
        "lisp":.lisp, "elisp":.lisp, "swift":.swift, "python":.python,
        "javascript":.js, "typescript":.js, "c":.c, "cpp":.c, "json":.json,
        "sh":.shell, "zsh":.shell, "sql":.sql, "rust":.rust, "go":.go,
        "md":.markdown, "markdown":.markdown, "html":.html, "xml":.xml, "svg":.xml,
        "java":.java, "kotlin":.kotlin, "lua":.lua, "ruby":.ruby
    ]

    mutating func apply(_ token:Substring) -> Bool {
        let pair = token.split(separator:"=",maxSplits:1,omittingEmptySubsequences:false)
        if pair.count == 2 {
            switch pair[0] {
            case "sw","shiftwidth":
                guard let width = Int(pair[1]), [2,4,8].contains(width) else { return false }
                indent.width = width
            case "ft","filetype":
                guard let value = Self.syntax[String(pair[1])] else { return false }
                language = value
            default: return false
            }
            return true
        }
        var key = token
        let invert = key.hasPrefix("inv") || key.hasSuffix("!")
        if key.hasPrefix("inv") { key = key.dropFirst(3) }
        else if key.hasSuffix("!") { key = key.dropLast() }
        let off = key.hasPrefix("no")
        if off {
            guard !invert else { return false }
            key = key.dropFirst(2)
        }
        func value(_ prior:Bool) -> Bool { invert ? !prior : !off }
        switch key {
        case "nu","number": numbers = value(numbers)
        case "wrap": wrap = value(wrap)
        case "list": list = value(list)
        case "ai","autoindent": indent.enabled = value(indent.enabled)
        case "et","expandtab": indent.tabs = !value(!indent.tabs)
        default: return false
        }
        return true
    }
}

extension Note {
    @discardableResult func setVimOptions(_ arguments:Substring) -> Bool {
        let tokens = arguments.split(whereSeparator:{ $0.isWhitespace })
        guard !tokens.isEmpty, let editor, let container = editor.textContainer else { return false }
        var options = VimOptions(numbers:!gutter.isHidden,wrap:container.widthTracksTextView,
                                 list:editor.showInvisibles,indent:editor.indentation,language:language)
        for token in tokens {
            guard options.apply(token) else {
                statusMessage(ui("未应用设置，无法识别：","No settings applied. Unsupported option: ") + String(token.prefix(80)))
                return false
            }
        }
        if options.numbers == gutter.isHidden { toggleNumbers(nil) }
        if options.wrap != container.widthTracksTextView { toggleWrap(nil) }
        editor.showInvisibles = options.list
        editor.indentation = options.indent
        if language != options.language {
            editor.clearSuggestions()
            language = options.language
        }
        update()
        schedule()
        return true
    }
}
