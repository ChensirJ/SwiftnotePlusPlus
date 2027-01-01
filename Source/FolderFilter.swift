import Foundation

struct FolderFilter {
    private struct Rule {
        let parts:[String]
        func matches(_ path:ArraySlice<String>) -> Bool {
            guard let name = path.last else { return false }
            if parts.count == 1 { return fnmatch(parts[0],name,0) == 0 }
            // Retry only the most recent recursive wildcard. No recursion or regex expansion.
            var i = 0, j = path.startIndex, wildcard:Int?, resume = j
            while j < path.endIndex {
                if i < parts.count && parts[i] == "**" {
                    wildcard = i; resume = j; i += 1
                } else if i < parts.count && fnmatch(parts[i],path[j],0) == 0 {
                    i += 1; j += 1
                } else if let star = wildcard, resume < path.endIndex {
                    resume += 1; j = resume; i = star+1
                } else { return false }
            }
            while i < parts.count && parts[i] == "**" { i += 1 }
            return i == parts.count
        }
    }
    private var include:[Rule] = [], exclude:[Rule] = [], folders:[Rule] = []
    var hasFolderRules:Bool { !folders.isEmpty }
    init(_ source:String) throws {
        let invalid = SearchProblem(ui("文件过滤无效，请使用 *.swift;!*Tests.swift;!build/ 等格式","Invalid file filter. Try *.swift;!*Tests.swift;!build/"))
        guard source.utf8.count <= 8192, !source.utf8.contains(0) else { throw invalid }
        let tokens = source.split { $0 == ";" || $0 == "," || $0.isWhitespace }
        guard tokens.count <= 128 else { throw invalid }
        for token in tokens {
            var value = token
            let negative = value.first == "!"
            if negative { value = value.dropFirst() }
            let directory = value.last == "/"
            if directory { value = value.dropLast() }
            let parts = value.split(separator:"/",omittingEmptySubsequences:false).map(String.init)
            guard !parts.isEmpty, parts.count <= 64, !directory || negative,
                  parts.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." && $0.utf8.count <= 512 }) else { throw invalid }
            let rule = Rule(parts:parts)
            if directory { folders.append(rule) }
            else if negative { exclude.append(rule) }
            else { include.append(rule) }
        }
    }
    func prune(_ path:ArraySlice<String>) -> Bool { folders.contains { $0.matches(path) } }
    func accepts(_ path:ArraySlice<String>) -> Bool {
        (include.isEmpty || include.contains { $0.matches(path) }) && !exclude.contains { $0.matches(path) }
    }
}
