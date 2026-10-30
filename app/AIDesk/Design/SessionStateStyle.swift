import AIDeskCore
import AppKit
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
///
/// The turn is a Core Animation animation (`SpinningRing`), drawn by the
/// window server: a SwiftUI `repeatForever` drew the view on every frame of
/// the display, about 120 wakeups a second and 10% of a core while an agent
/// worked (phase 11.8, F4).
struct ActivityRing: View {
    static let diameter: CGFloat = 10
    static let period = 0.9
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if reduceMotion {
                Circle()
                    .fill(DesignTokens.statusBrand)
                    .frame(width: DesignTokens.statusDotSize, height: DesignTokens.statusDotSize)
            } else {
                SpinningRing()
            }
        }
        .frame(width: Self.diameter, height: Self.diameter)
        .accessibilityElement()
        .accessibilityLabel("Agents working")
        .accessibilityIdentifier("activity-ring")
    }
}

/// The turning ring of `ActivityRing`: three quarters of a circle in a
/// shape layer, turned clockwise by a repeating layer animation.
private struct SpinningRing: NSViewRepresentable {
    func makeNSView(context: Context) -> SpinningRingView { SpinningRingView() }
    func updateNSView(_ view: SpinningRingView, context: Context) {}
}

final class SpinningRingView: NSView {
    static let animationKey = "turn"
    let ring = CAShapeLayer()

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        ring.fillColor = nil
        ring.lineWidth = DesignTokens.strokeAttention
        ring.strokeEnd = 0.75
        layer?.addSublayer(ring)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        ring.frame = bounds
        let inset = DesignTokens.strokeAttention / 2
        ring.path = CGPath(ellipseIn: bounds.insetBy(dx: inset, dy: inset), transform: nil)
        CATransaction.commit()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateColour()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        updateColour()
        guard window != nil, ring.animation(forKey: Self.animationKey) == nil else { return }
        let turn = CABasicAnimation(keyPath: "transform.rotation.z")
        turn.fromValue = 0
        // Clockwise: the layer's y axis points up.
        turn.toValue = -2 * Double.pi
        turn.duration = ActivityRing.period
        turn.repeatCount = .infinity
        turn.isRemovedOnCompletion = false
        ring.add(turn, forKey: Self.animationKey)
    }

    private func updateColour() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            ring.strokeColor = DesignTokens.statusBrand.nsColor.cgColor
        }
    }
}
