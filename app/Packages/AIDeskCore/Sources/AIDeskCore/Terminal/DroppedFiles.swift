/// The text a terminal inserts for files dropped on it (phase 02.6, ADR-003).
///
/// SwiftTerm does not accept drops, so the app inserts the paths itself, the
/// way Terminal.app and iTerm2 do: each path shell-escaped, separated by a
/// space, with a trailing space, sent as a paste. Nothing is followed by
/// Enter, so a dropped path never runs anything by itself.
public enum DroppedFiles {
    public static func text(forPaths paths: [String]) -> String? {
        guard !paths.isEmpty else { return nil }
        return paths.map(escapedPath).joined(separator: " ") + " "
    }

    /// A path as one shell word.
    ///
    /// Characters the shell treats specially get a backslash. A path with a
    /// control character is written as `$'…'` with escapes instead: outside
    /// bracketed paste a raw newline would reach the program as Enter, and the
    /// rest of the name would run as input.
    public static func escapedPath(_ path: String) -> String {
        if path.unicodeScalars.contains(where: isControlCharacter) {
            return ansiCQuoted(path)
        }
        var result = ""
        for character in path {
            if specialCharacters.contains(character) { result.append("\\") }
            result.append(character)
        }
        return result
    }

    private static let specialCharacters = Set(" \t\\'\"`$&|;<>()[]{}*?!#~^,=")

    /// `$'...'` quoting: control characters become escapes, so the text sent
    /// to the terminal contains none of them.
    private static func ansiCQuoted(_ text: String) -> String {
        var result = "$'"
        for scalar in text.unicodeScalars {
            switch scalar {
            case "\\": result += "\\\\"
            case "'": result += "\\'"
            case "\n": result += "\\n"
            case "\t": result += "\\t"
            case "\r": result += "\\r"
            default:
                if isControlCharacter(scalar) {
                    result += "\\x" + hexByte(scalar.value)
                } else {
                    result.unicodeScalars.append(scalar)
                }
            }
        }
        return result + "'"
    }

    private static func hexByte(_ value: UInt32) -> String {
        let digits = String(value, radix: 16)
        return digits.count == 1 ? "0" + digits : digits
    }

    private static func isControlCharacter(_ scalar: Unicode.Scalar) -> Bool {
        scalar.value < 0x20 || scalar.value == 0x7F
    }
}
