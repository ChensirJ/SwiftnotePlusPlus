import Foundation

// Exercise real pipes in an isolated process. The GUI test runner must keep
// all three of its own file descriptors, and the child must still be alive
// when the simulated client sees EOF.
func testTransportEOF() throws {
    let child = Process()
    child.executableURL = Bundle.main.executableURL
    child.arguments = ["--transport-test"]
    let out = Pipe(), err = Pipe(), input = Pipe()
    child.standardOutput = out
    child.standardError = err
    child.standardInput = input
    try child.run()
    let received = out.fileHandleForReading.readDataToEndOfFile()
    let diagnostic = err.fileHandleForReading.readDataToEndOfFile()
    verify(child.isRunning)
    verify(received == Data("final response\n".utf8) && diagnostic == Data("preserved\n".utf8))
    child.waitUntilExit()
    verify(child.terminationStatus == 0)
    print("PASS TRANSPORT stdout/stderr EOF while child remains alive; final reply intact, stdin detached")
}
