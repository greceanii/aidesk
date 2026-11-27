import Foundation

/// An SVG made safe to draw (phase 22, F38; `SECURITY.md`): no script, no
/// event handler, no `foreignObject`, and nothing that refers outside the
/// file — remote or other local files, `@import`, `url(…)` of another
/// document. What was taken out is counted, so the preview says so.
public struct PreparedSVG: Sendable, Equatable {
    public let data: Data
    /// References to remote or other files that are not loaded.
    public let externalParts: Int
    /// `<script>` elements and event handlers that are not run.
    public let scripts: Int
}

public enum SVGProblem: Error, Equatable, Sendable {
    /// Not well-formed XML, or its root is not `<svg>`; the reason.
    case notSVG(String)
    /// The file declares entities (`<!ENTITY`): not expanded, not drawn.
    case declaresEntities

    public var description: String {
        switch self {
        case .notSVG(let reason): reason
        case .declaresEntities: "It declares XML entities, which AIDesk does not expand."
        }
    }
}

public enum SVGSanitizer {
    /// Image data a `data:` reference may carry: a picture, never SVG or HTML.
    static let allowedDataPrefixes = [
        "data:image/png", "data:image/jpeg", "data:image/jpg", "data:image/gif", "data:image/webp",
    ]

    public static func prepare(_ text: String) -> Result<PreparedSVG, SVGProblem> {
        if text.range(of: "<!ENTITY", options: .caseInsensitive) != nil { return .failure(.declaresEntities) }
        let document: XMLDocument
        do {
            document = try XMLDocument(xmlString: text, options: [.nodeLoadExternalEntitiesNever])
        } catch {
            return .failure(.notSVG("It is not well-formed XML."))
        }
        guard let root = document.rootElement(), root.localName?.lowercased() == "svg" else {
            return .failure(.notSVG("Its root element is not <svg>."))
        }
        document.dtd = nil
        var counts = (external: 0, scripts: 0)
        clean(root, counts: &counts)
        let data = document.xmlData(options: [])
        return .success(PreparedSVG(data: data, externalParts: counts.external, scripts: counts.scripts))
    }

    private static func clean(_ element: XMLElement, counts: inout (external: Int, scripts: Int)) {
        let name = element.localName?.lowercased() ?? ""
        if name == "script" || name == "foreignobject" {
            if name == "script" { counts.scripts += 1 }
            element.detach()
            return
        }
        for attribute in element.attributes ?? [] {
            guard let qualified = attribute.name else { continue }
            let local = (attribute.localName ?? qualified).lowercased()
            let value = attribute.stringValue ?? ""
            if local.hasPrefix("on") {
                counts.scripts += 1
                element.removeAttribute(forName: qualified)
            } else if local == "href" || local == "src" {
                guard !isInside(value) else { continue }
                // A link (`<a>`) loads nothing until followed: not counted.
                if name != "a" { counts.external += 1 }
                element.removeAttribute(forName: qualified)
            } else if value.range(of: "url(", options: .caseInsensitive) != nil
                || value.range(of: "@import", options: .caseInsensitive) != nil
            {
                attribute.stringValue = cleanStyle(value, external: &counts.external)
            }
        }
        if name == "style", let style = element.stringValue {
            let cleaned = cleanStyle(style, external: &counts.external)
            if cleaned != style { element.stringValue = cleaned }
        }
        for child in element.children ?? [] {
            if let child = child as? XMLElement { clean(child, counts: &counts) }
        }
    }

    /// A reference inside the file: a fragment (`#id`) or a picture in a `data:` URL.
    static func isInside(_ reference: String) -> Bool {
        let trimmed = reference.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return trimmed.hasPrefix("#") || allowedDataPrefixes.contains { trimmed.hasPrefix($0) }
    }

    /// CSS without `@import` and with `url(…)` of another document as `none`.
    static func cleanStyle(_ css: String, external: inout Int) -> String {
        // Made here: a regular expression is not shared between threads.
        guard let importPattern = try? NSRegularExpression(pattern: "@import[^;]*;?", options: [.caseInsensitive]),
            let urlPattern = try? NSRegularExpression(
                pattern: #"url\(\s*(['"]?)(.*?)\1\s*\)"#, options: [.caseInsensitive])
        else { return "" }
        var text = css
        let whole = NSRange(text.startIndex..., in: text)
        let imports = importPattern.numberOfMatches(in: text, range: whole)
        if imports > 0 {
            external += imports
            text = importPattern.stringByReplacingMatches(in: text, range: whole, withTemplate: "")
        }
        let matches = urlPattern.matches(in: text, range: NSRange(text.startIndex..., in: text))
        for match in matches.reversed() {
            guard let range = Range(match.range, in: text), let target = Range(match.range(at: 2), in: text),
                !isInside(String(text[target]))
            else { continue }
            external += 1
            text.replaceSubrange(range, with: "none")
        }
        return text
    }
}
