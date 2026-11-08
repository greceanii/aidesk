import SwiftUI

/// The small pieces of the Islands look (`DESIGN-SYSTEM.md`, "Layout"):
/// islands, the gaps between them, buttons with a hover background, list
/// rows and banners. They take every colour and size from `DesignTokens`.

extension View {
    /// An island: opaque, on `islandBackground`, with the island radius; no
    /// border and no shadow. AppKit views inside (the terminal) are clipped
    /// by their own layer (`TerminalContainerView`).
    func island() -> some View {
        background(DesignTokens.islandBackground)
            .clipShape(RoundedRectangle(cornerRadius: DesignTokens.islandRadius, style: .continuous))
    }

    /// A 1 pt line inside an island: under the tab row, under a pane header.
    func separatorBelow() -> some View {
        overlay(alignment: .bottom) {
            Rectangle().fill(DesignTokens.separator).frame(height: 1)
        }
    }

    /// A 1 pt line above: over a popup's footer.
    func separatorAbove() -> some View {
        overlay(alignment: .top) {
            Rectangle().fill(DesignTokens.separator).frame(height: 1)
        }
    }
}

/// A button of a toolbar or the tab row: no bezel, `hoverBackground` under
/// the pointer and `pressedBackground` while pressed, as the IDE's toolbar
/// buttons (`MainToolbar.Button.arc`, the radius of `tabRadius`).
struct HoverButtonStyle: ButtonStyle {
    var radius = DesignTokens.tabRadius
    /// Draws the button as switched on (a panel that is shown).
    var isOn = false

    func makeBody(configuration: Configuration) -> some View {
        HoverButtonBody(configuration: configuration, radius: radius, isOn: isOn)
    }
}

private struct HoverButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let radius: CGFloat
    let isOn: Bool
    @State private var isHovered = false
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        configuration.label
            .foregroundStyle(foreground)
            .background {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(background)
            }
            .contentShape(Rectangle())
            .onHover { isHovered = $0 }
    }

    private var foreground: ThemeColor {
        if !isEnabled { return DesignTokens.textDisabled }
        return isOn ? DesignTokens.accent : DesignTokens.textPrimary
    }

    private var background: some ShapeStyle {
        if !isEnabled { return AnyShapeStyle(.clear) }
        if configuration.isPressed { return AnyShapeStyle(DesignTokens.pressedBackground) }
        return isHovered ? AnyShapeStyle(DesignTokens.hoverBackground) : AnyShapeStyle(.clear)
    }
}

/// The hover background for a control that is not a `Button`, such as the
/// "+" menu: AppKit draws a menu, so only the hover is ours.
struct HoverBackground: ViewModifier {
    var radius = DesignTokens.tabRadius
    @State private var isHovered = false

    func body(content: Content) -> some View {
        content
            .background {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(isHovered ? AnyShapeStyle(DesignTokens.hoverBackground) : AnyShapeStyle(.clear))
            }
            .onHover { isHovered = $0 }
    }
}

/// The background of a list row: the rounded selection inset from the
/// island's edge, the hover fill otherwise (`DESIGN-SYSTEM.md`, "Geometry").
/// `isActive` is false when the window is not key: the selection then uses
/// its inactive colour, as in the IDE.
struct RowBackground: View {
    let isSelected: Bool
    let isHovered: Bool
    var isActive = true

    var body: some View {
        RoundedRectangle(cornerRadius: DesignTokens.rowSelectionRadius, style: .continuous)
            .fill(fill)
    }

    private var fill: AnyShapeStyle {
        if isSelected {
            return AnyShapeStyle(isActive ? DesignTokens.selectionActive : DesignTokens.selectionInactive)
        }
        return isHovered ? AnyShapeStyle(DesignTokens.rowHover) : AnyShapeStyle(.clear)
    }
}

/// The space between two islands, which is also the handle that resizes
/// them (`DESIGN-SYSTEM.md`, "Resizing"): the resize pointer over the whole
/// gap, no divider line. `onDrag` gets the distance since the drag began —
/// horizontal for islands side by side, vertical for islands stacked (the
/// editor above the terminal, phase 06); `onEnd` comes once at the end.
struct ResizeGap: View {
    let identifier: String
    /// `.horizontal`: islands side by side, a vertical gap between them.
    var axis: Axis = .horizontal
    let onBegin: () -> Void
    let onDrag: (CGFloat) -> Void
    @State private var isDragging = false

    var body: some View {
        Rectangle()
            .fill(DesignTokens.windowBackground)
            .frame(width: axis == .horizontal ? DesignTokens.islandGap : nil)
            .frame(height: axis == .vertical ? DesignTokens.islandGap : nil)
            .frame(maxWidth: axis == .vertical ? .infinity : nil, maxHeight: axis == .horizontal ? .infinity : nil)
            .contentShape(Rectangle())
            .pointerStyle(axis == .horizontal ? .columnResize : .rowResize)
            .gesture(
                DragGesture(minimumDistance: 1, coordinateSpace: .global)
                    .onChanged { value in
                        if !isDragging {
                            isDragging = true
                            onBegin()
                        }
                        onDrag(axis == .horizontal ? value.translation.width : value.translation.height)
                    }
                    .onEnded { _ in isDragging = false }
            )
            .accessibilityElement()
            .accessibilityLabel("Resize")
            .accessibilityIdentifier(identifier)
    }
}

/// The feedback colours of `DESIGN-SYSTEM.md` ("Feedback and statuses"):
/// a background with a 1 pt border, for banners and badges.
enum FeedbackKind {
    case info
    case warning
    case error
    case success

    var background: ThemeColor {
        switch self {
        case .info: DesignTokens.infoBackground
        case .warning: DesignTokens.warningBackground
        case .error: DesignTokens.errorBackground
        case .success: DesignTokens.successBackground
        }
    }

    /// An icon or a short word on the feedback background.
    var foreground: ThemeColor {
        switch self {
        case .info: DesignTokens.textLink
        case .warning: DesignTokens.textWarning
        case .error: DesignTokens.textError
        case .success: DesignTokens.textSuccess
        }
    }

    /// The banner's icon when it has no own one (`Banner` of the system).
    var symbol: String {
        switch self {
        case .info: "info.circle"
        case .warning: "exclamationmark.triangle.fill"
        case .error: "xmark.octagon"
        case .success: "checkmark.circle"
        }
    }

    var border: ThemeColor {
        switch self {
        case .info: DesignTokens.infoBorder
        case .warning: DesignTokens.warningBorder
        case .error: DesignTokens.errorBorder
        case .success: DesignTokens.successBorder
        }
    }
}

/// A banner with a feedback colour and a 1 pt border: the problem banner and
/// the attention banner (phase 04).
struct FeedbackBanner<Content: View>: View {
    let kind: FeedbackKind
    var padding: EdgeInsets = EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8)
    @ViewBuilder let content: Content

    var body: some View {
        content
            .padding(padding)
            .background {
                RoundedRectangle(cornerRadius: DesignTokens.controlRadius, style: .continuous)
                    .fill(kind.background)
                RoundedRectangle(cornerRadius: DesignTokens.controlRadius, style: .continuous)
                    .strokeBorder(kind.border, lineWidth: 1)
            }
    }
}

/// A short label on a feedback colour, such as "History" or "Resumed" in a
/// pane header (phase 05): the banner's colours at the size of a word.
struct FeedbackChip: View {
    let kind: FeedbackKind
    let text: String

    var body: some View {
        Text(text)
            .font(DesignTokens.secondaryFont)
            .foregroundStyle(kind.foreground)
            .lineLimit(1)
            .padding(.horizontal, 6)
            .padding(.vertical, 1)
            .background {
                RoundedRectangle(cornerRadius: DesignTokens.controlRadius, style: .continuous)
                    .fill(kind.background)
                RoundedRectangle(cornerRadius: DesignTokens.controlRadius, style: .continuous)
                    .strokeBorder(kind.border, lineWidth: 1)
            }
    }
}
