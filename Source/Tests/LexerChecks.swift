import Cocoa

func testScriptLiterals() {
    func check(_ lang:Language,_ input:String,_ expected:[(String,NSColor)]) {
        var actual:[(String,NSColor)] = []
        lang.highlight(input) { range,color in
            actual.append(((input as NSString).substring(with:range),color))
        }
        verify(actual.count == expected.count)
        for (a,b) in zip(actual,expected) {
            verify(a.0.utf8.elementsEqual(b.0.utf8) && a.1 == b.1)
        }
    }
    check(.lisp,#"(cl-defun foo () (list ?\; ?\" #xFF #b101 #o77 :when)) ; comment"#,[
        ("cl-defun",.systemPurple),(#"?\;"#,.systemRed),(#"?\""#,.systemRed),
        ("#xFF",.systemOrange),("#b101",.systemOrange),("#o77",.systemOrange),("; comment",.systemGreen)])
    check(.lisp,#"(when-let* ((p ?\C-a)) (message ";hi" ?\u4E2D ?🙂 -1.5e+2))"#,[
        ("when-let*",.systemPurple),(#"?\C-a"#,.systemRed),("message",.systemPurple),
        ("\";hi\"",.systemRed),(#"?\u4E2D"#,.systemRed),("?🙂",.systemRed),("-1.5e+2",.systemOrange)])
    check(.vim,"vim9script\nvar s = 'don''t #panic' # hi\nconst v = 0xFF + 0b101 + 0o77\nlet g:if = 1",[
        ("vim9script",.systemPurple),("var",.systemPurple),("'don''t #panic'",.systemRed),(" # hi",.systemGreen),
        ("const",.systemPurple),("0xFF",.systemOrange),("0b101",.systemOrange),("0o77",.systemOrange),
        ("let",.systemPurple),("1",.systemOrange)])
    for file in ["_vimrc","_gvimrc",".exrc"] { verify(Language.detect(URL(fileURLWithPath:file)) == .vim) }
    print("PASS SCRIPT LITERALS Vim doubled quotes and scopes, Lisp escapes, radix numbers, keyword boundaries and colors")
}
