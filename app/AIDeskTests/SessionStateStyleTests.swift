import AIDeskCore
import Foundation
import Testing

@testable import AIDesk

/// The session states and attention reasons of `DESIGN-SYSTEM.md` ("Session
/// states", phase 04) against the code, and the contrast of what they draw.
@MainActor
struct SessionStateStyleTests {
    private static var document: DesignDocument { DesignTokensTests.document }

    @Test func everyStateHasTheDocumentedDotAndToken() throws {
        let rows = Self.document.section("## Session states").compactMap { line -> (String, String, String)? in
            guard let cells = DesignDocument.cells(line), cells.count == 4, let state = DesignDocument.code(cells[0]),
                let token = DesignDocument.code(cells[3])
            else { return nil }
            return (state, cells[2], token)
        }
        #expect(Set(rows.map(\.0)) == Set(SessionIndicator.allCases.map(\.rawValue)))
        for (name, dot, token) in rows {
            let indicator = try #require(SessionIndicator(rawValue: name))
            #expect(indicator.color.name == token, "\(name)")
            #expect(indicator.isFilled == (dot == "filled"), "\(name)")
        }
    }

    @Test func everyReasonHasTheDocumentedFeedbackKind() throws {
        let rows = Self.document.section("## Session states").compactMap { line -> (String, String)? in
            guard let cells = DesignDocument.cells(line), cells.count == 2, let reason = DesignDocument.code(cells[0]),
                let kind = DesignDocument.code(cells[1])
            else { return nil }
            return (reason, kind)
        }
        #expect(Set(rows.map(\.0)) == Set(AttentionItem.Reason.allCases.map(\.rawValue)))
        for (name, kind) in rows {
            let reason = try #require(AttentionItem.Reason(rawValue: name))
            #expect("\(reason.feedbackKind)" == kind, "\(name)")
        }
    }

    @Test(arguments: [false, true])
    func dotsAndBadgesAreReadable(dark: Bool) {
        typealias T = DesignTokens
        let island = T.islandBackground.value(dark: dark)
        for indicator in SessionIndicator.allCases where indicator.isFilled {
            let ratio = Contrast.ratio(indicator.color.value(dark: dark), island)
            #expect(ratio >= 3, "\(indicator) dot: \(String(format: "%.2f", ratio)):1")
        }
        for kind in [FeedbackKind.info, .warning, .error, .success] {
            let ratio = Contrast.ratio(T.textPrimary.value(dark: dark), kind.background.value(dark: dark))
            #expect(ratio >= 4.5, "text on \(kind): \(String(format: "%.2f", ratio)):1")
        }
    }
}
