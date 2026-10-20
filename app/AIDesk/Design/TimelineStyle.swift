import AIDeskCore
import SwiftUI

/// The symbol and the colour of each kind of timeline row (phase 08,
/// `DESIGN-SYSTEM.md`, "Timeline"; `TimelineStyleTests` compares the two).
/// The row's title always says what it is: the colour never carries the
/// meaning alone.
extension TimelineEntry.Category {
    /// An SF Symbol (`DESIGN-SYSTEM.md`, principle 4: no brand icons).
    var symbol: String {
        switch self {
        case .session: "plus.square"
        case .run: "play.circle"
        case .input: "return"
        case .output: "text.alignleft"
        case .task: "flag"
        case .agent: "bubble.left"
        case .attention: "bell"
        case .history: "clock.arrow.circlepath"
        case .resume: "arrow.uturn.forward.circle"
        case .reattach: "link"
        case .note: "note.text"
        case .other: "info.circle"
        }
    }

    var color: ThemeColor {
        switch self {
        case .session, .run, .output, .other: DesignTokens.textMuted
        case .input, .history, .resume, .reattach: DesignTokens.textLink
        case .task: DesignTokens.statusBrand
        case .agent: DesignTokens.statusNeutral
        case .attention: DesignTokens.statusWarning
        case .note: DesignTokens.textPrimary
        }
    }
}
