import AIDeskCore
import Foundation
import Testing

/// Cmd+F in a file and Find in Files (phase 21, F33).
struct TextFindTests {
    @Test func theThreeOptions() throws {
        let text = "Round rounding round_up\nround"
        #expect(try TextFind.ranges(in: text, query: TextQuery("round")).count == 4)
        #expect(try TextFind.ranges(in: text, query: TextQuery("round", matchCase: true)).count == 3)
        #expect(
            try TextFind.ranges(in: text, query: TextQuery("round", wholeWords: true)).map(\.location) == [0, 24])
        #expect(try TextFind.ranges(in: text, query: TextQuery("r.und", regex: true)).count == 4)
        // Without Regex the dot is a dot.
        #expect(try TextFind.ranges(in: text, query: TextQuery("r.und")).isEmpty)
        #expect(throws: TextSearchProblem.invalidRegex) {
            try TextFind.ranges(in: text, query: TextQuery("(", regex: true))
        }
        #expect(try TextFind.ranges(in: "aaa", query: TextQuery("x*", regex: true)).isEmpty)
        #expect(
            TextFind.next(after: 10, in: [NSRange(location: 2, length: 1), NSRange(location: 12, length: 1)]) == 1)
        #expect(
            TextFind.next(after: 20, in: [NSRange(location: 2, length: 1), NSRange(location: 12, length: 1)]) == 0)
    }

    @Test func findInFilesSkipsWhatItShould() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "aidesk-find-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        func write(_ relative: String, _ text: String) throws {
            let url = root.appending(path: relative)
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(text.utf8).write(to: url)
        }
        try write("src/Totals.php", "<?php\n// keep the rounding\nreturn Money::round($sum);\n")
        try write("src/Coupon.php", "return Money::round($off);\r\nround again round\r\n")
        try write("vendor/lib/Round.php", "round")
        try write("node_modules/x/round.js", "round")
        try write("storage/logs/app.log", "round")
        try write("cache.tmp", "round")
        try write("keep.tmp", "round")
        try write("docs/notes.md", "nothing here")
        try write(".gitignore", "storage/\n*.tmp\n!keep.tmp\n")
        try Data([0x72, 0x6F, 0x75, 0x6E, 0x64, 0x00, 0x01]).write(to: root.appending(path: "image.bin"))
        try Data(repeating: 0x61, count: 2048).write(to: root.appending(path: "big.txt"))

        let result = try FileContentSearch.search(root: root.path, query: TextQuery("round"), maximumFileBytes: 1024)
        #expect(
            result.matches.map(\.id) == [
                "keep.tmp:1", "src/Coupon.php:1", "src/Coupon.php:2", "src/Totals.php:2", "src/Totals.php:3",
            ])
        #expect(result.matchCount == 6)
        #expect(result.filesWithMatches == 3)
        #expect(result.skippedBinary == 1)
        #expect(result.skippedLarge == 1)
        let coupon = try #require(result.matches.first { $0.id == "src/Coupon.php:2" })
        #expect(coupon.text == "round again round")
        #expect(coupon.ranges == [NSRange(location: 0, length: 5), NSRange(location: 12, length: 5)])

        let capped = try FileContentSearch.search(root: root.path, query: TextQuery("round"), limit: 2)
        #expect(capped.isCapped && capped.matchCount == 2)
        var asked = 0
        let stopped = try FileContentSearch.search(
            root: root.path, query: TextQuery("round"),
            isCancelled: {
                asked += 1
                return asked > 1
            })
        #expect(stopped.matches.count < result.matches.count)
    }

    /// A match past the part of a long line a result shows keeps its place:
    /// the result shows the part around it, and opening it selects it.
    @Test func aMatchPastTheShownPartOfALongLineKeepsItsPlace() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "aidesk-find-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let line = String(repeating: "x", count: 400) + "NEEDLE" + String(repeating: "y", count: 400)
        try Data((line + "\nNEEDLE first\n").utf8).write(to: root.appending(path: "long.txt"))
        let result = try FileContentSearch.search(root: root.path, query: TextQuery("NEEDLE"))
        let far = try #require(result.matches.first { $0.line == 1 })
        #expect(far.lineRanges == [NSRange(location: 400, length: 6)])
        let shown = try #require(far.ranges.first)
        #expect(far.text.hasPrefix("…"))
        #expect((far.text as NSString).length <= FileContentSearch.lineLimit + 1)
        #expect((far.text as NSString).substring(with: shown) == "NEEDLE")
        let near = try #require(result.matches.first { $0.line == 2 })
        #expect(near.text == "NEEDLE first")
        #expect(near.ranges == [NSRange(location: 0, length: 6)])
        #expect(near.lineRanges == near.ranges)
    }

    @Test func gitIgnoreRules() {
        let rules = GitIgnoreRules().adding("/build\nlogs/\n*.log\n!important.log\nsrc/**/gen\n", base: "")
            .adding("local.txt\n", base: "app")
        #expect(rules.ignores("build", isDirectory: true))
        #expect(!rules.ignores("app/build", isDirectory: true))
        #expect(rules.ignores("a/b/logs", isDirectory: true))
        #expect(!rules.ignores("a/b/logs", isDirectory: false))
        #expect(rules.ignores("x/y.log", isDirectory: false))
        #expect(!rules.ignores("x/important.log", isDirectory: false))
        #expect(rules.ignores("src/a/b/gen", isDirectory: true))
        // `**/dir/name`: the path at any depth, not only the last name.
        let deep = GitIgnoreRules().adding("**/generated/api\n**/cache\n", base: "")
        #expect(deep.ignores("generated/api", isDirectory: true))
        #expect(deep.ignores("src/generated/api", isDirectory: true))
        #expect(deep.ignores("a/b/generated/api", isDirectory: true))
        #expect(!deep.ignores("src/api", isDirectory: true))
        #expect(!deep.ignores("src/xgenerated/api", isDirectory: true))
        #expect(deep.ignores("a/b/cache", isDirectory: true))
        #expect(rules.ignores("app/local.txt", isDirectory: false))
        #expect(!rules.ignores("local.txt", isDirectory: false))
    }
}
