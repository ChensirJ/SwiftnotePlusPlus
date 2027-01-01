import Cocoa

enum Language: String, CaseIterable {
    case automatic = "自动检测", plain = "纯文本", common = "通用代码"
    case vim = "Vimscript", lisp = "Emacs Lisp", swift = "Swift", python = "Python"
    case js = "JavaScript / TypeScript", c = "C / C++", json = "JSON", shell = "Shell", sql = "SQL"

    case html = "HTML", xml = "XML / SVG"
    case rust = "Rust", go = "Go", java = "Java", kotlin = "Kotlin", lua = "Lua", ruby = "Ruby"
    case markdown = "Markdown"

    static func detect(_ url: URL?) -> Language {
        guard let url else { return .common }
        switch url.lastPathComponent.lowercased() {
        case ".vimrc","vimrc",".gvimrc","gvimrc","_vimrc","_gvimrc",".exrc": return .vim
        case "gemfile","rakefile","podfile": return .ruby
        case ".emacs","_emacs": return .lisp
        case ".bashrc",".zshrc",".profile": return .shell
        default: break
        }
        switch url.pathExtension.lowercased() {
        case "md","markdown","mdown","mkd","mkdn": return .markdown
        case "vim": return .vim
        case "el","elisp": return .lisp
        case "swift": return .swift
        case "py","pyi": return .python
        case "js","mjs","ts","tsx","jsx","cjs": return .js
        case "c","cpp","cc","h","hpp","m","mm","cxx": return .c
        case "json","jsonl": return .json
        case "sh","zsh","bash": return .shell
        case "htm","html": return .html
        case "xml","xhtml","svg","xsl","xslt","xsd","rss": return .xml
        case "rs": return .rust
        case "go": return .go
        case "java": return .java
        case "kt","kts": return .kotlin
        case "lua": return .lua
        case "rb","rake","gemspec","ru": return .ruby
        case "sql": return .sql
        case "txt","log": return .plain
        default: return .common
        }
    }

    var keywords: String {
        switch self {
        case .automatic,.plain,.markdown: return ""
        case .vim: return "vim9script import export final class endclass interface endinterface enum endenum extends implements abstract static public this super null let const var unlet set setlocal setglobal call echo echom echoerr function endfunction def enddef if elseif else endif for in endfor while endwhile try catch finally endtry throw return finish break continue execute source runtime autocmd augroup command map nmap imap vmap nnoremap inoremap vnoremap noremap silent normal syntax highlight colorscheme filetype plugin true false"
        case .lisp: return "cl-defun cl-defmacro cl-defstruct cl-loop cl-letf defsubst defalias defgroup defface define-minor-mode define-derived-mode define-key setopt setq-default set-default pcase pcase-let pcase-let* if-let if-let* when-let when-let* condition-case unwind-protect save-restriction save-match-data with-temp-buffer with-eval-after-load with-output-to-string defun defvar defcustom defconst defmacro lambda let let* setq setq-local setf if when unless cond and or not progn prog1 while dolist dotimes interactive require provide load autoload add-hook use-package quote function nil t catch throw save-excursion with-current-buffer current-buffer message global-set-key kbd"
        case .swift: return "import struct actor class enum protocol extension associatedtype typealias func init deinit subscript var let static private fileprivate open public internal final override weak unowned mutating nonmutating inout guard if else switch case default for in while repeat break continue return defer throw throws rethrows try catch do as is nil true false async await some any self Self super where get set didSet willSet"
        case .python: return "and as assert async await break class continue def del elif else except False finally for from global if import in is lambda None nonlocal not or pass raise return True try while with yield match case"
        case .js: return "import export from default function class extends implements interface enum type const let var if else for in of while do switch case return throw try catch finally break continue new typeof void delete this super true false null undefined async await yield as static readonly"
        case .c: return "auto bool break case catch char class const constexpr continue default delete do double else enum explicit extern false float for friend if inline int long namespace new nullptr operator private protected public register return short signed sizeof static struct switch template this throw true try typedef typename union unsigned using virtual void volatile while"
        case .shell: return "if then elif else fi case esac for in while until do done function select echo export local readonly declare source return exit break continue"
        case .html: return "html head body meta title link style script main section article nav aside header footer div span form input label button img figure table tbody thead tr td th pre code strong class href type id name src alt role data- aria-label placeholder"
        case .xml: return "xmlns version encoding schemaLocation svg path rect circle viewBox width height fill stroke"
        case .rust: return "as async await break const continue crate dyn else enum extern false fn for if impl in let loop match mod move mut pub ref return self Self static struct super trait true type unsafe use where while yield"
        case .go: return "break case chan const continue default defer else fallthrough for func go goto if import interface map package range return select struct switch type var true false nil iota"
        case .java: return "abstract assert boolean break byte case catch char class const continue default do double else enum extends final finally float for goto if implements import instanceof int interface long native new package private protected public record return sealed short static strictfp super switch synchronized this throw throws transient try var void volatile while yield true false null"
        case .kotlin: return "as break class continue do else false for fun if in interface is null object package return super this throw true try typealias typeof val var when while by catch constructor delegate dynamic field file finally get import init param property receiver set abstract actual annotation companion const crossinline data enum expect external final infix inline inner internal lateinit open operator out override private protected public reified sealed suspend tailrec vararg"
        case .lua: return "and break do else elseif end false for function goto if in local nil not or repeat return then true until while"
        case .ruby: return "alias and begin break case class def defined do else elsif end ensure false for if in module next nil not or redo rescue retry return self super then true undef unless until when while yield require include attr_reader attr_writer attr_accessor private public protected"
        case .json: return "true false null"
        case .sql: return "select from where and or not as group by order asc desc having join inner left outer right on distinct null is insert into values update set delete create table drop alter index primary key default with union all limit offset case when then else end"
        case .common: return "class struct import if else for while switch case return var let const func def enum public private async await function true false nil null in try guard throw static final"
        }
    }

    private func makeLexer() -> NSRegularExpression {
        let comment: String
        switch self {
        case .vim: comment = #"^[\t ]*"[^\r\n]*|(?:^|[ \t])#[^\r\n]*"#
        case .lisp: comment = #";[^\r\n]*"#
        case .lua: comment = #"--(?:\[\[[\s\S]*?\]\]|[^\r\n]*)"#
        case .python,.shell,.ruby: comment = #"#[^\r\n]*"#
        case .sql: comment = #"--[^\r\n]*|/\*[\s\S]*?\*/"#
        case .json: comment = #"(?!)"#
        case .common: comment = #"(?://|#)[^\r\n]*"#
        default: comment = #"//[^\r\n]*|/\*[\s\S]*?\*/"#
        }
        var strings = #""(?:\\.|[^"\\\n])*""#
        if self != .lisp && self != .json {
            strings += #"|'(?:\\.|[^'\\\n])*'"#
        }
        var numbers = #"\b\d+(?:\.\d+)?\b"#
        if self == .lisp {
            // Consume character literals before their semicolon or quote can
            // start a comment/string. No capture groups: color indices are fixed.
            strings = #"(?<![\w*?:-])\?(?:\\[CMSAHs]-)*(?:\\(?:u[\da-fA-F]{4}|U[\da-fA-F]{8}|x[\da-fA-F]+|[0-7]{1,3}|[^\r\n])|[^\s\\])|"# + strings
            numbers = #"(?<![\w*?:-])(?:#[xX][+-]?[\da-fA-F]+|#[oO][+-]?[0-7]+|#[bB][+-]?[01]+|[+-]?\d+(?:\.\d+)?(?:[eE][+-]?\d+)?)(?![\w*?:-])"#
        }
        if self == .vim {
            strings = #""(?:\\.|[^"\\\r\n])*"|'(?:''|[^'\r\n])*'"#
            numbers = #"\b(?:0[xX][\da-fA-F]+|0[bB][01]+|0[oO][0-7]+|\d+(?:\.\d+)?(?:[eE][+-]?\d+)?)\b"#
        }
        if self == .go { strings = #"\x60[^\x60]*\x60|"# + strings }
        if self == .lua { strings = #"\[\[[\s\S]*?\]\]|"# + strings }
        if self == .java || self == .kotlin { strings = #"\x22{3}[\s\S]*?\x22{3}|"# + strings }
        let words = keywords.split(separator:" ").sorted { $0.count > $1.count }
            .map { NSRegularExpression.escapedPattern(for:String($0)) }.joined(separator:"|")
        let symbol = self == .lisp ? #"[\w*?:+!/<>=-]"# : (self == .vim ? #"[\w:#]"# : #"\w"#)
        let pattern = "("+comment+")|("+strings+")|(?<!"+symbol+")("+words+")(?!"+symbol+")|"+numbers
        var options: NSRegularExpression.Options = [.anchorsMatchLines]
        if self == .sql { options.insert(.caseInsensitive) }
        return try! NSRegularExpression(pattern:pattern, options:options)
    }

    private static let lexerLock = NSLock()
    private static var lexers: [Language:NSRegularExpression] = [:]
    func highlight(_ text: String, apply:(NSRange,NSColor)->Void) {
        if self == .markdown { MarkdownIndex.highlight(text,apply); return }
        if markup { Markup.highlight(text,apply); return }
        guard self != .plain && self != .automatic else { return }
        let lexer = Self.lexerLock.withLock {
            if let cached = Self.lexers[self] { return cached }
            let compiled = makeLexer()
            Self.lexers[self] = compiled
            return compiled
        }
        let range = NSRange(location:0,length:text.utf16.count)
        for m in lexer.matches(in:text,range:range) {
            if m.range(at:1).location != NSNotFound { apply(m.range,.systemGreen) }
            else if m.range(at:2).location != NSNotFound { apply(m.range,.systemRed) }
            else if m.range(at:3).location != NSNotFound { apply(m.range,.systemPurple) }
            else { apply(m.range,.systemOrange) }
        }
    }
}
