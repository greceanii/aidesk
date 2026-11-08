import AIDeskCore
import SwiftUI

/// The ▶ beside each command an agent suggests the user run with `!`, in the
/// terminal's left margin on the command's first row (phase 21, F26; the
/// user's choice A of 2026-11-06). Hover shows the command exactly as a
/// click types it; the click runs it only while the agent waits for input,
/// and greyed it says why not.
struct SuggestedCommandButtons: View {
    let model: AppModel
    let item: SessionItem
    let scanner: SuggestedCommandScanner
    let role: TerminalPaneRole

    @State private var hovered: SuggestedCommandScanner.Placed.ID?

    var body: some View {
        let blocker = model.suggestedCommandBlocker(item)
        ZStack(alignment: .topLeading) {
            ForEach(scanner.placed) { placed in
                PlayButton(enabled: blocker == nil && !scanner.isRunning) {
                    model.runSuggestedCommand(placed.command, in: item)
                }
                .onHover { inside in
                    if inside {
                        hovered = placed.id
                    } else if hovered == placed.id {
                        hovered = nil
                    }
                }
                .accessibilityLabel("Run \(placed.command.text)")
                .accessibilityHint(blocker ?? "Types it in \(item.provider.displayName)'s prompt and presses Return")
                .accessibilityIdentifier(role == .primary ? "run-suggested-command" : "run-suggested-command.secondary")
                .offset(x: 1, y: top(of: placed) + (scanner.rowHeight - Self.size) / 2)
            }
            if let placed = scanner.placed.first(where: { $0.id == hovered }) {
                card(for: placed, blocker: blocker)
                    .offset(
                        x: Self.size + 6,
                        y: top(of: placed) + scanner.rowHeight * CGFloat(placed.command.rows.count) + 4
                    )
                    .allowsHitTesting(false)
            } else if let outcome = scanner.outcome,
                let placed = scanner.placed.first(where: { $0.command.text == outcome.command })
            {
                FeedbackChip(kind: .warning, text: outcome.message)
                    .offset(
                        x: Self.size + 6,
                        y: top(of: placed) + scanner.rowHeight * CGFloat(placed.command.rows.count) + 4
                    )
                    .onTapGesture { scanner.outcome = nil }
                    .accessibilityIdentifier("suggested-command-outcome")
            }
        }
    }

    static let size: CGFloat = 16

    private func top(of placed: SuggestedCommandScanner.Placed) -> CGFloat {
        TerminalContainerView.margin.top + CGFloat(placed.row) * scanner.rowHeight
    }

    /// The whole command as it will be typed, or why not now.
    private func card(for placed: SuggestedCommandScanner.Placed, blocker: String?) -> some View {
        VStack(alignment: .leading, spacing: DesignTokens.space4) {
            if let blocker {
                Text("Not now").fontWeight(.semibold)
                Text(blocker).foregroundStyle(DesignTokens.textSecondary)
            } else {
                Text("Run in \(item.provider.displayName)'s prompt").fontWeight(.semibold)
                Text(verbatim: placed.command.text)
                    .font(DesignTokens.factFont)
                    .textSelection(.disabled)
                Text("Typed as one line and run with Return, only when you click. The agent waits for your input.")
                    .foregroundStyle(DesignTokens.textSecondary)
            }
        }
        .font(DesignTokens.secondaryFont)
        .foregroundStyle(DesignTokens.textPrimary)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: 470, alignment: .leading)
        .padding(.horizontal, DesignTokens.space8)
        .padding(.vertical, DesignTokens.space6)
        .background { IslandPopupChrome { Color.clear } }
        .accessibilityIdentifier("suggested-command-card")
    }
}

/// The 16 pt round ▶: `accent` when a click runs the command, an outline in
/// `textDisabled` when it cannot now.
private struct PlayButton: View {
    let enabled: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: "play.fill")
                .font(DesignTokens.disclosureFont)
                .imageScale(.small)
                .foregroundStyle(
                    enabled ? AnyShapeStyle(DesignTokens.textOnAccent) : AnyShapeStyle(DesignTokens.textDisabled)
                )
                .frame(width: SuggestedCommandButtons.size, height: SuggestedCommandButtons.size)
                .background(Circle().fill(enabled ? AnyShapeStyle(DesignTokens.accent) : AnyShapeStyle(.clear)))
                .overlay(
                    Circle().strokeBorder(enabled ? AnyShapeStyle(.clear) : AnyShapeStyle(DesignTokens.textDisabled))
                )
                .overlay(
                    Circle().stroke(DesignTokens.selectionActive, lineWidth: 3).padding(-1.5).opacity(hovering ? 1 : 0)
                )
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}
