import AIDeskCore
import Testing

/// Web addresses of the plain text drawn as links (the second beta day, F15).
struct PlainLinkMarkerTests {
    private func marked(_ batches: [String]) -> String {
        var marker = PlainLinkMarker()
        return batches.map { batch in
            let bytes = Array(batch.utf8)
            return String(decoding: marker.mark(bytes[...]) ?? bytes, as: UTF8.self)
        }.joined()
    }

    private func link(_ address: String, restoring colour: String = "39") -> String {
        "\u{1B}]8;;\(address)\u{1B}\\\u{1B}[34m\(address)\u{1B}[\(colour)m\u{1B}]8;;\u{1B}\\"
    }

    @Test func anAddressInThePromptBecomesABlueLink() {
        let address = "https://gitlab.example.com/app/-/merge_requests/2556"
        #expect(marked(["❯ Сделай код ревью MR \(address)\r\n"]) == "❯ Сделай код ревью MR \(link(address))\r\n")
    }

    @Test func textWithoutAnAddressIsLeftAsItCame() {
        var marker = PlainLinkMarker()
        #expect(marker.mark(Array("plain text, http:/ not, xhttps://no\r\n".utf8)[...]) == nil)
    }

    @Test func theColourBeforeTheAddressComesBack() {
        let address = "http://localhost:8080/a?b=1"
        #expect(
            marked(["\u{1B}[38;2;1;2;3;48;5;7mopen \(address) now"])
                == "\u{1B}[38;2;1;2;3;48;5;7mopen \(link(address, restoring: "38;2;1;2;3")) now")
        #expect(marked(["\u{1B}[1;31m\(address) "]) == "\u{1B}[1;31m\(link(address, restoring: "31")) ")
        #expect(
            marked(["\u{1B}[38;5;208;1m\(address) "]) == "\u{1B}[38;5;208;1m\(link(address, restoring: "38;5;208")) ")
        #expect(
            marked(["\u{1B}[38:2::9:8:7m\(address) "])
                == "\u{1B}[38:2::9:8:7m\(link(address, restoring: "38:2::9:8:7")) ")
        #expect(marked(["\u{1B}[31m\u{1B}[0m\(address) "]) == "\u{1B}[31m\u{1B}[0m\(link(address)) ")
    }

    @Test func punctuationAfterTheAddressStaysOutside() {
        #expect(marked(["see https://a.example/x. Then"]) == "see \(link("https://a.example/x")). Then")
        #expect(marked(["(https://a.example/wiki/A_(b))\n"]) == "(\(link("https://a.example/wiki/A_(b)")))\n")
        #expect(marked(["\"https://a.example\"\n"]) == "\"\(link("https://a.example"))\"\n")
    }

    /// Claude Code's own links (OSC 8 with its colour) are not marked again;
    /// an address in an escape sequence is not text.
    @Test func aProgramsOwnLinksAndSequencesAreLeftAlone() {
        let own = "\u{1B}]8;id=x;https://a.example\u{07}\u{1B}[34mhttps://a.example\u{1B}]8;;\u{07}\u{1B}[39m after"
        #expect(marked([own]) == own)
        let title = "\u{1B}]0;https://a.example\u{1B}\\ text\n"
        #expect(marked([title]) == title)
        // The link's end in the next batch.
        let split = ["\u{1B}]8;;https://a.example\u{1B}", "\\https://a.example\u{1B}]8;;\u{1B}\\ "]
        #expect(marked(split) == split.joined())
        // After the link, an address is marked again.
        #expect(marked(split + ["https://b.example "]) == split.joined() + link("https://b.example") + " ")
    }

    /// Nothing is held back: an address cut by the batch's end stays plain;
    /// a sequence cut by it is still followed.
    @Test func batchEndsNeverDelayTheOutput() {
        #expect(marked(["go to https://a.exa", "mple/x now"]) == "go to https://a.example/x now")
        #expect(
            marked(["\u{1B}[3", "2m", "https://a.example "])
                == "\u{1B}[32m\(link("https://a.example", restoring: "32")) ")
    }

    @Test func anAddressInsideAWordIsNotOne() {
        #expect(marked(["xhttps://a.example "]) == "xhttps://a.example ")
        #expect(marked(["https:// "]) == "https:// ")
    }
}
