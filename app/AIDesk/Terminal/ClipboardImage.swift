import AppKit

/// An image on the clipboard for an agent's prompt (F2, the user after the
/// first beta day). Claude Code and Codex attach an image with Ctrl+V and
/// read it from the clipboard themselves; a terminal's Cmd+V pastes text
/// only, so an image alone arrived as nothing.
enum ClipboardImage {
    /// An image and no text: a screenshot or an image copied from an app.
    /// Text wins when both are there (a copied file in Finder carries its
    /// name and its icon), so a paste of text never changes.
    static func isImageOnly(_ pasteboard: NSPasteboard) -> Bool {
        guard pasteboard.string(forType: .string) == nil else { return false }
        return pasteboard.canReadObject(forClasses: [NSImage.self], options: nil)
    }
}
