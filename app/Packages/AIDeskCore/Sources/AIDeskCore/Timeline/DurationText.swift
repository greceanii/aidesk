import Foundation

/// A length of time in words for a header, a status bar or a timeline row:
/// "45s", "3m 12s", "1h 02m", "2d 3h" (phase 08). It is the user's view of a
/// measured or estimated length; a zero length is "0s", never a stand-in for
/// an unknown one (the caller says "unknown" instead).
public enum DurationText {
    public static func text(_ duration: Duration) -> String {
        let total = max(0, duration.components.seconds)
        let days = total / 86_400
        let hours = (total % 86_400) / 3600
        let minutes = (total % 3600) / 60
        let seconds = total % 60
        if days > 0 { return "\(days)d \(hours)h" }
        if hours > 0 { return "\(hours)h " + String(format: "%02lldm", minutes) }
        if minutes > 0 { return "\(minutes)m \(seconds)s" }
        return "\(seconds)s"
    }

    /// "3m 12s (measured)", "about 3m 12s (from the clock)", or why it is unknown.
    public static func text(_ duration: MeasuredDuration) -> String {
        switch duration {
        case .measured(let value): "\(text(value)) (measured)"
        case .estimated(let value): "about \(text(value)) (from the clock)"
        case .unknown(let reason): "unknown: \(reason)"
        }
    }
}
