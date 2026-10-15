import Foundation

/// A terminal title (OSC 0 / 2) as a session name suggestion (04.10, RISKS Q14).
///
/// CLIs animate a progress mark in front of the title while they work: Claude
/// Code turns its star (`✳ ✶ ✻ ✽ ✢ ·`), Codex its spinner, about ten times a
/// second. The mark is not part of the name; without it the suggestion changes
/// only when the topic does, so a working agent does not redraw its tab ten
/// times a second.
public enum TerminalTitle {
    /// The longest suggestion kept; a title is a name, not output.
    public static let maximumLength = 200

    public static func suggestion(from title: String) -> String {
        var scalars = Substring(title).unicodeScalars[...]
        while let first = scalars.first,
            isProgressMark(first) || first.properties.isWhitespace || first.properties.isVariationSelector
        {
            scalars = scalars.dropFirst()
        }
        let text = String(String.UnicodeScalarView(scalars)).trimmingCharacters(in: .whitespacesAndNewlines)
        // Control characters never belong in a tab.
        let printable = text.unicodeScalars.filter { $0.properties.generalCategory != .control }
        return String(String(String.UnicodeScalarView(printable)).prefix(maximumLength))
    }

    /// The frames CLIs animate: braille spinners, Claude Code's stars, the
    /// dots and circles of other spinners. Only these: a title may start with
    /// a symbol of its own (`✅ Tests passed`, `*scratch*`).
    static func isProgressMark(_ scalar: Unicode.Scalar) -> Bool {
        (0x2800...0x28FF).contains(scalar.value) || progressMarks.contains(scalar)
    }

    private static let progressMarks: Set<Unicode.Scalar> = [
        "✳", "✶", "✻", "✽", "✢", "✺", "✹", "✷", "✸", "✴", "✵", "·", "•", "∙", "⋅", "◐", "◓", "◑", "◒", "◴", "◷", "◶",
        "◵",
    ]
}
