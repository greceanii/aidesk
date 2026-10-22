import AIDeskCore
import Foundation
import Testing

@testable import AIDesk

/// The Changes tab grouped by directory (phase 15): the folder tree of a
/// group's changes and the per-project choice.
@MainActor
struct ChangeTreeTests {
    private func change(_ path: String) -> GitChange {
        GitChange(path: path, staged: nil, unstaged: .modified)
    }

    @Test func foldersComeFirstAndSingleChainsAreJoined() {
        let tree = ChangeTree([
            change("src/Cart/Totals.php"), change("README.md"), change("src/Cart/Coupons.php"),
            change("src/Util/Round.php"), change("app/Http/Controllers/Billing.php"),
        ])
        let rows = tree.rows().map { row -> String in
            switch row {
            case .folder(let folder, let depth): "\(depth) \(folder.name)/ (\(folder.count))"
            case .change(let change, let depth): "\(depth) \(change.fileName)"
            }
        }
        #expect(
            rows == [
                "0 app/Http/Controllers/ (1)", "1 Billing.php",
                "0 src/ (3)", "1 Cart/ (2)", "2 Coupons.php", "2 Totals.php", "1 Util/ (1)", "2 Round.php",
                "0 README.md",
            ])
    }

    @Test func aFoldedFolderHidesWhatIsUnderIt() {
        let tree = ChangeTree([change("src/Cart/Totals.php"), change("src/Util/Round.php")])
        let rows = tree.rows(folded: ["src/Cart"]).map(\.id)
        #expect(rows == ["folder:src", "folder:src/Cart", "folder:src/Util", "change:src/Util/Round.php"])
        #expect(tree.rows(folded: ["src"]).map(\.id) == ["folder:src"])
    }

    @Test func theChoiceIsKeptPerProject() throws {
        let directory = try FixturePaths.makeTemporaryDirectory(named: "preferences")
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "preferences.plist")
        let first = ProjectID(UUID())
        let second = ProjectID(UUID())
        let grouping = ChangesGrouping(store: FilePreferenceStore(url: url))
        #expect(!grouping.isGrouped(first), "flat by default")
        grouping.setGrouped(first, true)
        #expect(grouping.isGrouped(first) && !grouping.isGrouped(second))
        #expect(ChangesGrouping(store: FilePreferenceStore(url: url)).isGrouped(first), "kept for the next launch")
        grouping.setGrouped(first, false)
        #expect(!ChangesGrouping(store: FilePreferenceStore(url: url)).isGrouped(first))
        #expect(!ChangesGrouping(store: nil).isGrouped(first), "no store keeps nothing")
    }
}
