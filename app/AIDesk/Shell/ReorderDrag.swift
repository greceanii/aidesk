import AIDeskCore
import SwiftUI
import UniformTypeIdentifiers

/// Dragging a project row or a tab to another place in its list (phase 16,
/// F9, F17). The drag carries a type of its own and no data, so no other
/// view takes it as text and nothing leaves the app. A drop of a type the app
/// does not declare is refused, so `Config/AIDesk-Info.plist` declares them.
/// The list has one drop target, and finds the place from the rows' positions
/// (`ReorderRows`).
///
/// Each list has its own type. SwiftUI does not report a cancelled drag, so a
/// list's `dragged` outlives one; every drag that can reach a list starts in
/// that list and replaces it, so what was left is never moved.
enum ReorderDrag {
    static let projectType = UTType(exportedAs: "dev.aidesk.AIDesk.reorder-project")
    static let tabType = UTType(exportedAs: "dev.aidesk.AIDesk.reorder-tab")

    static func itemProvider(of type: UTType) -> NSItemProvider {
        let provider = NSItemProvider()
        provider.registerDataRepresentation(forTypeIdentifier: type.identifier, visibility: .all) { done in
            done(Data(), nil)
            return nil
        }
        return provider
    }

    /// How close to a list's edge the drag scrolls it, and how far per update.
    static let edge: CGFloat = 24
    static let scrollStep: CGFloat = 10
}

/// A row's button that leaves the drag to `onDrag`: a standard button keeps
/// the pressed mouse to itself, so its row never starts a drag (found by
/// `ReorderUITests`). Still a button for VoiceOver and the UI tests; a tap
/// gesture alone would not answer Full Keyboard Access, so Space triggers it
/// when that focuses the row. It does not dim while pressed: following the
/// press would take the mouse from the drag again.
struct ReorderRowButtonStyle: PrimitiveButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .onTapGesture { configuration.trigger() }
            .focusable(interactions: .activate)
            .onKeyPress(.space) {
                configuration.trigger()
                return .handled
            }
    }
}

/// Where the rows of a list are on screen, along its axis. Read only by a
/// drag: a reference, so a scroll does not redraw the list.
@MainActor
final class ReorderRows<ID: Hashable> {
    var spans: [ID: ClosedRange<Double>] = [:]

    func set(_ id: ID, _ low: CGFloat, _ high: CGFloat) {
        spans[id] = Double(low)...Double(max(low, high))
    }
}

/// The list's drop target: `update` gets the pointer in the list's coordinates
/// and says if a drop is accepted there.
struct ReorderDropDelegate: DropDelegate {
    let isDragging: () -> Bool
    let update: (CGPoint) -> Bool
    let exited: () -> Void
    let drop: () -> Bool

    func validateDrop(info: DropInfo) -> Bool { isDragging() }

    func dropEntered(info: DropInfo) {
        _ = update(info.location)
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: update(info.location) ? .move : .forbidden)
    }

    func dropExited(info: DropInfo) {
        exited()
    }

    func performDrop(info: DropInfo) -> Bool {
        drop()
    }
}
