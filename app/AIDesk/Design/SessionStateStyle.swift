import AIDeskCore
import SwiftUI

/// Which status token each session state gets (phase 04,
/// `DESIGN-SYSTEM.md`, "Session states"; `SessionStateStyleTests` compares
/// the two).
///
/// A filled dot is what the agent itself reported; a ring is what the process
/// alone says. Colour never carries the meaning alone: every place that draws
/// a dot also says the state in words, in the text or the accessible value.
extension SessionIndicator {
    var color: ThemeColor {
        switch self {
        case .working: DesignTokens.statusBrand
        case .waiting: DesignTokens.statusWarning
        case .finished: DesignTokens.statusSuccess
        case .turnFailed, .launchFailed: DesignTokens.statusError
        case .idle, .running: DesignTokens.statusNeutral
        case .ended: DesignTokens.textDisabled
        }
    }
}

extension AttentionItem.Reason {
    /// The banner and the badge colours of an attention reason.
    var feedbackKind: FeedbackKind {
        switch self {
        case .inputRequired: .warning
        case .agentError: .error
        case .taskCompleted: .success
        case .attentionSignal, .userMark: .info
        }
    }
}

/// The state dot of a tab, a popup row, a pane header and the Attention
/// section. An unread attention item adds an outer ring of the same colour.
/// The words are in the accessible value of the element that shows it.
struct StatusDot: View {
    let indicator: SessionIndicator
    var isUnread = false

    static let size = DesignTokens.statusDotSize
    /// The outer ring's diameter; the dot always takes this much room, so a
    /// tab does not move when the ring appears.
    static let frame = DesignTokens.statusDotFrame

    var body: some View {
        let color = indicator.color
        ZStack {
            if isUnread {
                Circle().strokeBorder(color, lineWidth: DesignTokens.strokeAttention)
            }
            Circle()
                .strokeBorder(color, lineWidth: indicator.isFilled ? 0 : DesignTokens.strokeRing)
                .background(Circle().fill(indicator.isFilled ? AnyShapeStyle(color) : AnyShapeStyle(.clear)))
                .frame(width: Self.size, height: Self.size)
        }
        .frame(width: Self.frame, height: Self.frame)
        .accessibilityHidden(true)
    }
}

/// The number of a project's sessions that need the user: a pill in the
/// colours of the most urgent reason, as in the mockup.
struct AttentionBadge: View {
    let count: Int
    let kind: FeedbackKind

    var body: some View {
        Text(verbatim: "\(count)")
            .font(DesignTokens.secondaryStrongFont)
            .monospacedDigit()
            .foregroundStyle(DesignTokens.textPrimary)
            .padding(.horizontal, DesignTokens.space4)
            .frame(minWidth: DesignTokens.badgeMinWidth, minHeight: DesignTokens.badgeHeight)
            .background {
                RoundedRectangle(cornerRadius: DesignTokens.controlRadius, style: .continuous)
                    .fill(kind.background)
                RoundedRectangle(cornerRadius: DesignTokens.controlRadius, style: .continuous)
                    .strokeBorder(kind.border, lineWidth: DesignTokens.strokeHairline)
            }
            .accessibilityHidden(true)
    }
}

/// Work under way in a project or a worktree (phase 15, `ProjectsIsland`):
/// a ring with a gap that turns once in 0.9 s while a session works. With
/// Reduce Motion it is the still `working` dot. It only repeats the row's
/// words ("3 running"); its accessible label is "Agents working".
struct ActivityRing: View {
    static let diameter: CGFloat = 10
    static let period = 0.9
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isTurning = false

    var body: some View {
        Group {
            if reduceMotion {
                Circle()
                    .fill(DesignTokens.statusBrand)
                    .frame(width: DesignTokens.statusDotSize, height: DesignTokens.statusDotSize)
            } else {
                Circle()
                    .trim(from: 0, to: 0.75)
                    .stroke(DesignTokens.statusBrand, lineWidth: DesignTokens.strokeAttention)
                    .rotationEffect(.degrees(isTurning ? 360 : 0))
                    .animation(
                        isTurning ? .linear(duration: Self.period).repeatForever(autoreverses: false) : nil,
                        value: isTurning
                    )
                    .padding(DesignTokens.strokeAttention / 2)
                    .onAppear { isTurning = true }
                    .onDisappear { isTurning = false }
            }
        }
        .frame(width: Self.diameter, height: Self.diameter)
        .accessibilityElement()
        .accessibilityLabel("Agents working")
        .accessibilityIdentifier("activity-ring")
    }
}
