import AppKit

/// The standard About panel with the developer and the address under the
/// version (phase 11, the user's requests after the first and the second
/// beta day). The version, the build and the copyright come from the bundle.
@MainActor
enum AboutPanel {
    static let developer = "Greceanii Nicolai"
    static let partners = "with Claude & Codex"
    static let email = "greceanii89@gmail.com"

    static func show() {
        NSApp.orderFrontStandardAboutPanel(options: [.credits: credits])
        NSApp.activate()
    }

    static var credits: NSAttributedString {
        let centered = NSMutableParagraphStyle()
        centered.alignment = .center
        let plain: [NSAttributedString.Key: Any] = [
            .font: DesignTokens.secondaryNSFont,
            .foregroundColor: DesignTokens.textPrimary.nsColor,
            .paragraphStyle: centered,
        ]
        // The partners on a line of their own (the user after the short check).
        let text = NSMutableAttributedString(string: "Developer: \(developer)\n\(partners)\n", attributes: plain)
        var link = plain
        link[.link] = URL(string: "mailto:\(email)")
        text.append(NSAttributedString(string: email, attributes: link))
        return text
    }
}
