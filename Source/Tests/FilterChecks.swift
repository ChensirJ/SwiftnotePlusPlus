import Foundation

func testFolderFilters() throws {
    let fm = FileManager.default
    let dir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? fm.removeItem(at:dir) }
    let paths = ["Sources/App.swift","Sources/UI/中文.swift","Sources/UI/AppTests.swift",
                 "Sources/UI/Deep/Other.swift","Sources/UI/Generated/G.swift","Generated/Root.swift","Extra.txt"]
    for path in paths + ["Sources/UI/Generated/binary.swift"] {
        let url = dir.appendingPathComponent(path)
        try fm.createDirectory(at:url.deletingLastPathComponent(),withIntermediateDirectories:true)
        try (path.contains("binary") ? Data([0,1,2]) : Data("needle".utf8)).write(to:url)
    }
    func scan(_ filter:String) throws -> SearchOutput {
        let task = try SearchTask(SearchSpec(query:"needle"))
        try task.folder(dir,filters:filter)
        return task.result
    }
    let result = try scan("Sources/**/*.swift;!**/Generated/;!*Tests.swift")
    verify(Set(result.hits.map{$0.title}) == Set([paths[0],paths[1],paths[3]]))
    verify(result.skipped == 0 && result.files == 3)
    let shallow = try scan("Sources/*.swift")
    verify(shallow.hits.map{$0.title} == [paths[0]])
    let excluded = try scan("!Generated/;!*.txt")
    verify(excluded.total == 4 && excluded.skipped == 0)
    let nested = try scan("**/UI/**/Other.swift,Extra.txt")
    verify(Set(nested.hits.map{$0.title}) == Set([paths[3],paths[6]]))
    let all = try scan("")
    verify(all.total == paths.count && all.skipped == 1)
    for bad in ["!", "../*.swift","/root/*","src//file","folder/",String(repeating:"*;",count:129)] {
        do { _ = try FolderFilter(bad); verify(false) } catch is SearchProblem {}
    }
    print("PASS FILTERS nested glob, zero-depth, exclusions, subtree pruning, Unicode, malformed rules and empty filter")
}
