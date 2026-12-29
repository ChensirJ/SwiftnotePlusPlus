import Cocoa

enum Language: String, CaseIterable {
    case automatic = "自动检测", plain = "纯文本", common = "通用代码"
    case vim = "Vimscript", lisp = "Emacs Lisp", swift = "Swift", python = "Python"
    case js = "JavaScript / TypeScript", c = "C / C++", json = "JSON", shell = "Shell", sql = "SQL"

    static func detect(_ url: URL?) -> Language {
        guard let url else { return .common }
        switch url.lastPathComponent.lowercased() {
        case ".vimrc","vimrc",".gvimrc","gvimrc": return .vim
        case ".emacs","_emacs": return .lisp
        case ".bashrc",".zshrc",".profile": return .shell
        default: break
        }
        switch url.pathExtension.lowercased() {
        case "vim": return .vim
        case "el","elisp": return .lisp
        case "swift": return .swift
        case "py","pyi": return .python
        case "js","mjs","ts","tsx","jsx","cjs": return .js
        case "c","cpp","cc","h","hpp","m","mm","cxx": return .c
        case "json","jsonl": return .json
        case "sh","zsh","bash": return .shell
        case "sql": return .sql
        case "txt","log": return .plain
        default: return .common
        }
    }

    var keywords: String {
        switch self {
        case .automatic,.plain: return ""
        case .vim: return "vim9script let const var unlet set setlocal setglobal call echo echom echoerr function endfunction def enddef if elseif else endif for in endfor while endwhile try catch finally endtry throw return finish break continue execute source runtime autocmd augroup command map nmap imap vmap nnoremap inoremap vnoremap noremap silent normal syntax highlight colorscheme filetype plugin true false"
        case .lisp: return "defun defvar defcustom defconst defmacro lambda let let* setq setq-local setf if when unless cond and or not progn prog1 while dolist dotimes interactive require provide load autoload add-hook use-package quote function nil t catch throw save-excursion with-current-buffer current-buffer message global-set-key kbd"
        case .swift: return "import struct actor class enum protocol extension associatedtype typealias func init deinit subscript var let static private fileprivate open public internal final override weak unowned mutating nonmutating inout guard if else switch case default for in while repeat break continue return defer throw throws rethrows try catch do as is nil true false async await some any self Self super where get set didSet willSet"
        case .python: return "and as assert async await break class continue def del elif else except False finally for from global if import in is lambda None nonlocal not or pass raise return True try while with yield match case"
        case .js: return "import export from default function class extends implements interface enum type const let var if else for in of while do switch case return throw try catch finally break continue new typeof void delete this super true false null undefined async await yield as static readonly"
        case .c: return "auto bool break case catch char class const constexpr continue default delete do double else enum explicit extern false float for friend if inline int long namespace new nullptr operator private protected public register return short signed sizeof static struct switch template this throw true try typedef typename union unsigned using virtual void volatile while"
        case .shell: return "if then elif else fi case esac for in while until do done function select echo export local readonly declare source return exit break continue"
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
        case .python,.shell: comment = #"#[^\r\n]*"#
        case .sql: comment = #"--[^\r\n]*|/\*[\s\S]*?\*/"#
        case .json: comment = #"(?!)"#
        case .common: comment = #"(?://|#)[^\r\n]*"#
        default: comment = #"//[^\r\n]*|/\*[\s\S]*?\*/"#
        }
        var strings = #""(?:\\.|[^"\\\n])*""#
        if self != .lisp && self != .json {
            strings += #"|'(?:\\.|[^'\\\n])*'"#
        }
        let words = keywords.split(separator:" ").sorted { $0.count > $1.count }
            .map { NSRegularExpression.escapedPattern(for:String($0)) }.joined(separator:"|")
        let symbol = self == .lisp ? #"[\w*?-]"# : #"\w"#
        let pattern = "("+comment+")|("+strings+")|(?<!"+symbol+")("+words+")(?!"+symbol+#")|\b\d+(?:\.\d+)?\b"#
        var options: NSRegularExpression.Options = [.anchorsMatchLines]
        if self == .sql { options.insert(.caseInsensitive) }
        return try! NSRegularExpression(pattern:pattern, options:options)
    }

    private static var lexers: [Language:NSRegularExpression] = [:]
    func highlight(_ text: String, apply:(NSRange,NSColor)->Void) {
        guard self != .plain && self != .automatic else { return }
        let lexer = Self.lexers[self] ?? makeLexer()
        Self.lexers[self] = lexer
        let range = NSRange(location:0,length:text.utf16.count)
        for m in lexer.matches(in:text,range:range) {
            if m.range(at:1).location != NSNotFound { apply(m.range,.systemGreen) }
            else if m.range(at:2).location != NSNotFound { apply(m.range,.systemRed) }
            else if m.range(at:3).location != NSNotFound { apply(m.range,.systemPurple) }
            else { apply(m.range,.systemOrange) }
        }
    }
}
