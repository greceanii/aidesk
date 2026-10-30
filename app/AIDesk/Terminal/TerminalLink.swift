import Foundation

/// What a link clicked in a terminal points at (F1, the user after the first
/// beta day): Claude Code prints its links as OSC 8 hyperlinks (a `file://`
/// URL for a file, the address for a page); other programs leave a path or an
/// address in the text, found while Command is held. Since the second beta
/// day (F15) an address in the text, such as one in the user's own prompt,
/// opens on a plain click too; a path still needs Command. Only web and mail
/// addresses go to other apps; a file is never opened with its default app,
/// so a link in a program's output cannot launch anything.
enum TerminalLink: Equatable {
    case web(URL)
    /// An existing file or folder, absolute, without a `:line:column` suffix.
    case file(String)

    /// An address (`…://`, `mailto:`), not a path: what a click without
    /// Command opens when the terminal found it in plain text (F15).
    static func isAddress(_ link: String) -> Bool {
        let text = link.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.contains("://") || text.lowercased().hasPrefix("mailto:")
    }

    /// - Parameter directory: where a relative path starts: the run's folder.
    static func target(_ link: String, directory: String, fileManager: FileManager = .default) -> TerminalLink? {
        let text = link.trimmingCharacters(in: .whitespacesAndNewlines)
        // `a.php:12` parses as a URL whose scheme is `a.php`: only `…://` and
        // `mailto:` are addresses, the rest is a path.
        if isAddress(text), let url = URL(string: text),
            let scheme = url.scheme?.lowercased()
        {
            switch scheme {
            case "http", "https", "mailto": return .web(url)
            case "file": return existing(url.path(percentEncoded: false), fileManager: fileManager)
            default:
                // Any other scheme (an app's own, `ssh:`, `javascript:`) is refused.
                return nil
            }
        }
        let expanded = NSString(string: text).expandingTildeInPath
        let path =
            expanded.hasPrefix("/")
            ? expanded : URL(filePath: directory, directoryHint: .isDirectory).appending(path: expanded).path
        return existing(path, fileManager: fileManager)
    }

    /// The path, or the path without the `:12` or `:12:4` a compiler or an
    /// agent adds, when that one exists.
    private static func existing(_ path: String, fileManager: FileManager) -> TerminalLink? {
        let standard = NSString(string: path).standardizingPath
        if fileManager.fileExists(atPath: standard) { return .file(standard) }
        guard let range = standard.range(of: #"(:[0-9]+){1,2}$"#, options: .regularExpression) else { return nil }
        let trimmed = String(standard[..<range.lowerBound])
        return fileManager.fileExists(atPath: trimmed) ? .file(trimmed) : nil
    }
}
