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
    /// The file declares entities AIDesk does not expand (`SVGEntities`): not drawn.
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
        // XMLDocument never sees a DOCTYPE: nothing it could expand.
        guard let text = SVGEntities.inlined(text) else { return .failure(.declaresEntities) }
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

/// The DOCTYPE of an SVG, taken out before the file is parsed. Exporters
/// such as Adobe Illustrator declare a few plain entities for their
/// namespaces (`<!ENTITY ns_extend "http://ns.adobe.com/…">`): those are
/// put in place here, as text. Anything that could grow or reach outside
/// the file — an entity that refers to another (the "billion laughs"), a
/// parameter entity, a `SYSTEM` / `PUBLIC` one, markup in a value — refuses
/// the file, as a DOCTYPE this does not understand does.
enum SVGEntities {
    /// How much larger than the file the text may grow by the entities.
    static let growthLimit = 64 * 1024

    /// The text without its DOCTYPE and with its plain entities put in
    /// place; nil when the file is refused.
    static func inlined(_ text: String) -> String? {
        var scanner = Scanner(Array(text.utf8))
        scanner.skipProlog()
        let doctypeStart = scanner.index
        guard scanner.consume("<!DOCTYPE") else { return refusesHidden(text) ? nil : text }
        guard let entities = scanner.doctype() else { return nil }
        let head = String(decoding: scanner.bytes[..<doctypeStart], as: UTF8.self)
        var body = String(decoding: scanner.bytes[scanner.index...], as: UTF8.self)
        for (name, value) in entities {
            let escaped = value.replacingOccurrences(of: "\"", with: "&quot;")
                .replacingOccurrences(of: "'", with: "&apos;")
            body = body.replacingOccurrences(of: "&\(name);", with: escaped)
            guard body.utf8.count <= text.utf8.count + growthLimit else { return nil }
        }
        let inlined = head + body
        return refusesHidden(inlined) ? nil : inlined
    }

    /// A safety net under the scanner: what is left still has a DOCTYPE
    /// (one the scanner did not find where it looked) and an entity
    /// declaration. Each alone is harmless — inside a comment, or without a
    /// DOCTYPE to belong to.
    private static func refusesHidden(_ text: String) -> Bool {
        text.range(of: "<!DOCTYPE", options: .caseInsensitive) != nil
            && text.range(of: "<!ENTITY", options: .caseInsensitive) != nil
    }

    /// Walks the UTF-8 bytes: every delimiter is ASCII, never part of a
    /// longer character.
    private struct Scanner {
        let bytes: [UInt8]
        var index = 0

        init(_ bytes: [UInt8]) { self.bytes = bytes }

        var atEnd: Bool { index >= bytes.count }

        func starts(with literal: String) -> Bool {
            let utf8 = Array(literal.utf8)
            return index + utf8.count <= bytes.count && Array(bytes[index..<index + utf8.count]) == utf8
        }

        mutating func consume(_ literal: String) -> Bool {
            guard starts(with: literal) else { return false }
            index += literal.utf8.count
            return true
        }

        mutating func skipSpace() {
            while !atEnd, [0x20, 0x09, 0x0A, 0x0D].contains(bytes[index]) { index += 1 }
        }

        /// Past `terminator`; false when the text ends first.
        mutating func skip(past terminator: String) -> Bool {
            while !atEnd {
                if consume(terminator) { return true }
                index += 1
            }
            return false
        }

        /// The byte-order mark, the XML declaration, comments and space.
        mutating func skipProlog() {
            _ = consume("\u{FEFF}")
            while true {
                skipSpace()
                if starts(with: "<?") || starts(with: "<!--") {
                    guard skip(past: starts(with: "<?") ? "?>" : "-->") else { return }
                } else {
                    return
                }
            }
        }

        /// A quoted value, without its quotes.
        mutating func quoted() -> String? {
            guard !atEnd, bytes[index] == 0x22 || bytes[index] == 0x27 else { return nil }
            let quote = bytes[index]
            let start = index + 1
            index = start
            while !atEnd, bytes[index] != quote { index += 1 }
            guard !atEnd else { return nil }
            defer { index += 1 }
            return String(decoding: bytes[start..<index], as: UTF8.self)
        }

        /// A name: up to space, a quote or the end of the declaration.
        mutating func name() -> String {
            let start = index
            while !atEnd, ![0x20, 0x09, 0x0A, 0x0D, 0x22, 0x27, 0x3E, 0x5B].contains(bytes[index]) { index += 1 }
            return String(decoding: bytes[start..<index], as: UTF8.self)
        }

        /// The rest of `<!DOCTYPE …>`: its plain entities, or nil.
        mutating func doctype() -> [(String, String)]? {
            var entities: [(String, String)] = []
            while !atEnd {
                skipSpace()
                guard !atEnd else { return nil }
                switch bytes[index] {
                case 0x3E:  // ">"
                    index += 1
                    return entities
                case 0x22, 0x27:  // a public or system identifier
                    guard quoted() != nil else { return nil }
                case 0x5B:  // "[": the internal subset
                    index += 1
                    guard let declared = subset() else { return nil }
                    entities += declared
                default:
                    guard !name().isEmpty else { return nil }
                }
            }
            return nil
        }

        /// The internal subset up to its `]`.
        private mutating func subset() -> [(String, String)]? {
            var entities: [(String, String)] = []
            while true {
                skipSpace()
                if consume("]") { return entities }
                if starts(with: "<!--") {
                    guard skip(past: "-->") else { return nil }
                } else if starts(with: "<?") {
                    guard skip(past: "?>") else { return nil }
                } else if consume("<!ENTITY") {
                    guard let entity = entity() else { return nil }
                    entities.append(entity)
                } else if consume("<!") {
                    // ELEMENT, ATTLIST, NOTATION: dropped with the DOCTYPE.
                    guard markupDeclarationEnd() else { return nil }
                } else {
                    // A parameter entity reference (`%name;`) or something unknown.
                    return nil
                }
            }
        }

        /// `name "value">`, a plain one only.
        private mutating func entity() -> (String, String)? {
            skipSpace()
            let name = name()
            let plain = !name.isEmpty && !name.contains { "%&;<>".contains($0) }
            skipSpace()
            guard plain, let value = quoted(), !value.contains(where: { "&%<".contains($0) }) else { return nil }
            skipSpace()
            guard consume(">") else { return nil }
            return (name, value)
        }

        /// Past the `>` of a declaration, its quoted parts read whole.
        private mutating func markupDeclarationEnd() -> Bool {
            while !atEnd {
                switch bytes[index] {
                case 0x3E:
                    index += 1
                    return true
                case 0x22, 0x27:
                    guard quoted() != nil else { return false }
                case 0x25:  // "%": a parameter entity
                    return false
                default:
                    index += 1
                }
            }
            return false
        }
    }
}
