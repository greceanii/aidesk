import AIDeskCore
import Foundation
import Testing

@testable import AIDesk

/// The timeline rows of `DESIGN-SYSTEM.md` ("Timeline", phase 08) against
/// the code, and the contrast of their symbols.
@MainActor
struct TimelineStyleTests {
    private static var document: DesignDocument { DesignTokensTests.document }

    @Test func everyCategoryHasTheDocumentedSymbolAndToken() throws {
        let rows = Self.document.section("## Timeline").compactMap { line -> (String, String, String)? in
            guard let cells = DesignDocument.cells(line), cells.count == 3,
                let category = DesignDocument.code(cells[0]), let symbol = DesignDocument.code(cells[1]),
                let token = DesignDocument.code(cells[2])
            else { return nil }
            return (category, symbol, token)
        }
        #expect(Set(rows.map(\.0)) == Set(TimelineEntry.Category.allCases.map(\.rawValue)))
        for (name, symbol, token) in rows {
            let category = try #require(TimelineEntry.Category(rawValue: name))
            #expect(category.symbol == symbol, "\(name)")
            #expect(category.color.name == token, "\(name)")
        }
    }

    @Test(arguments: [false, true])
    func symbolsAreReadable(dark: Bool) {
        let island = DesignTokens.islandBackground.value(dark: dark)
        for category in TimelineEntry.Category.allCases {
            let ratio = Contrast.ratio(category.color.value(dark: dark), island)
            #expect(ratio >= 3, "\(category): \(String(format: "%.2f", ratio)):1")
        }
    }
}
