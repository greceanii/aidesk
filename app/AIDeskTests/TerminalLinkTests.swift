import Foundation
import Testing

@testable import AIDesk

/// F1: what a link clicked in a terminal opens. Addresses go to their apps,
/// files are found from the run's folder, a `:line:column` suffix is dropped,
/// and nothing else is opened.
struct TerminalLinkTests {
    @Test func addressesFilesAndRefusals() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "aidesk-links-\(UUID())").path
        defer { try? FileManager.default.removeItem(atPath: root) }
        try FileManager.default.createDirectory(atPath: root + "/verification/F32", withIntermediateDirectories: true)
        let report = root + "/verification/F32/report.md"
        FileManager.default.createFile(atPath: report, contents: Data("# report".utf8))

        #expect(
            TerminalLink.target("https://example.com/a?b=1", directory: root)
                == .web(URL(string: "https://example.com/a?b=1")!))
        #expect(TerminalLink.target("mailto:someone@example.com", directory: root) != nil)
        // Claude Code's OSC 8 link of a file, with a percent-encoded space.
        let spaced = root + "/with space.txt"
        FileManager.default.createFile(atPath: spaced, contents: Data())
        let fileURL = URL(filePath: spaced).absoluteString
        #expect(TerminalLink.target(fileURL, directory: "/") == .file(spaced))
        // A path in the text, relative to the run's folder, with and without a line.
        #expect(TerminalLink.target("verification/F32/report.md", directory: root) == .file(report))
        #expect(TerminalLink.target("verification/F32/report.md:12:4", directory: root) == .file(report))
        #expect(TerminalLink.target("./verification/../verification/F32/report.md", directory: root) == .file(report))
        #expect(TerminalLink.target(report, directory: "/") == .file(report))
        #expect(TerminalLink.target("verification", directory: root) == .file(root + "/verification"))

        // Never opened: another scheme, a missing file.
        #expect(TerminalLink.target("ssh://host", directory: root) == nil)
        #expect(TerminalLink.target("javascript://alert(1)", directory: root) == nil)
        #expect(TerminalLink.target("missing.md", directory: root) == nil)
        #expect(TerminalLink.target("report.md:12", directory: root) == nil)
    }
}
