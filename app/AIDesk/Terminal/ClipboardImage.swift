import AIDeskCore
import AppKit
import UniformTypeIdentifiers

/// An image on the clipboard for an agent's prompt (F2, the user after the
/// first beta day). Claude Code and Codex attach an image with Ctrl+V and
/// read it from the clipboard themselves; a terminal's Cmd+V pastes text
/// only, so an image alone arrived as nothing.
enum ClipboardImage {
    /// An image and no text: a screenshot or an image copied from an app.
    /// Text wins when both are there, so a paste of text never changes.
    static func isImageOnly(_ pasteboard: NSPasteboard) -> Bool {
        guard pasteboard.string(forType: .string) == nil else { return false }
        return pasteboard.canReadObject(forClasses: [NSImage.self], options: nil)
    }

    /// Image files copied in Finder (F27): their files, when everything
    /// copied is an existing image file; nil otherwise. Finder's Copy puts
    /// the file's URL, its name as text and its icon on the clipboard, so
    /// the name was pasted, or the icon read as the image.
    static func imageFiles(_ pasteboard: NSPasteboard) -> [URL]? {
        guard
            let files = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true])
                as? [URL],
            !files.isEmpty, files.count == pasteboard.pasteboardItems?.count,
            files.allSatisfy(isImageFile)
        else { return nil }
        return files
    }

    /// The paste for those files: their paths as a drop gives them, which
    /// both CLIs attach as images.
    static func pastedText(for files: [URL]) -> String? {
        DroppedFiles.text(forPaths: files.map { $0.path(percentEncoded: false) })
    }

    private static func isImageFile(_ file: URL) -> Bool {
        guard let type = UTType(filenameExtension: file.pathExtension), type.conforms(to: .image) else {
            return false
        }
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: file.path(percentEncoded: false), isDirectory: &isDirectory)
            && !isDirectory.boolValue
    }
}
