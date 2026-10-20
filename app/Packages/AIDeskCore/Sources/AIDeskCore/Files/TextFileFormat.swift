import Foundation

/// How a text file is stored (06.4): its encoding and its line endings, kept
/// so that saving writes the bytes the file had, plus the user's changes.
public struct TextFileFormat: Hashable, Sendable {
    public enum Encoding: String, Hashable, Sendable {
        case utf8
        case utf8WithBOM
        case utf16LittleEndian
        case utf16BigEndian
        /// Not UTF-8 or UTF-16: shown as ISO Latin 1, which maps every byte
        /// to one character, and never edited.
        case unknown8Bit

        public var displayName: String {
            switch self {
            case .utf8: "UTF-8"
            case .utf8WithBOM: "UTF-8 with BOM"
            case .utf16LittleEndian: "UTF-16 LE"
            case .utf16BigEndian: "UTF-16 BE"
            case .unknown8Bit: "Unknown encoding"
            }
        }
    }

    public enum LineEnding: String, Hashable, Sendable {
        case lf
        case crlf
        case cr
        /// More than one kind: saving keeps every line as it is.
        case mixed
        /// A single line without a line break.
        case none

        public var displayName: String {
            switch self {
            case .lf: "LF"
            case .crlf: "CRLF"
            case .cr: "CR"
            case .mixed: "Mixed line endings"
            case .none: "LF"
            }
        }
    }

    public var encoding: Encoding
    public var lineEnding: LineEnding

    public init(encoding: Encoding, lineEnding: LineEnding) {
        self.encoding = encoding
        self.lineEnding = lineEnding
    }

    /// Whether AIDesk may edit and save the file.
    public var isEditable: Bool { encoding != .unknown8Bit }

    /// "UTF-8 · CRLF", as the editor's status line shows it.
    public var displayName: String { "\(encoding.displayName) · \(lineEnding.displayName)" }
}

/// Text from a file's bytes and back (06.4).
///
/// The text keeps the file's line breaks as they are (`\r\n` included): the
/// text view shows each of them as one line break, so an unedited document
/// saves to the same bytes. A line break the user types is `\n` (`\r` in a
/// CR file); saving writes it as the file's own line ending (`encode`).
public enum TextFileCoding {
    public enum Decoded: Sendable, Equatable {
        case text(String, TextFileFormat)
        /// A NUL byte in the first 8 KiB: not shown as text (06.7).
        case binary
    }

    /// How far a file is looked into for a NUL byte.
    static let binaryProbeLength = 8192

    public static func decode(_ data: Data) -> Decoded {
        let bytes = [UInt8](data.prefix(4))
        if bytes.starts(with: [0xFF, 0xFE]) {
            return decodeUTF16(data.dropFirst(2), .utf16LittleEndian)
        }
        if bytes.starts(with: [0xFE, 0xFF]) {
            return decodeUTF16(data.dropFirst(2), .utf16BigEndian)
        }
        if data.prefix(binaryProbeLength).contains(0) { return .binary }
        if bytes.starts(with: [0xEF, 0xBB, 0xBF]), let text = String(data: data.dropFirst(3), encoding: .utf8) {
            return .text(text, TextFileFormat(encoding: .utf8WithBOM, lineEnding: lineEnding(of: text)))
        }
        if let text = String(data: data, encoding: .utf8) {
            return .text(text, TextFileFormat(encoding: .utf8, lineEnding: lineEnding(of: text)))
        }
        // Every byte is a Latin 1 character, so this never fails.
        let text = String(data: data, encoding: .isoLatin1) ?? ""
        return .text(text, TextFileFormat(encoding: .unknown8Bit, lineEnding: lineEnding(of: text)))
    }

    private static func decodeUTF16(_ data: Data, _ encoding: TextFileFormat.Encoding) -> Decoded {
        let stringEncoding: String.Encoding = encoding == .utf16LittleEndian ? .utf16LittleEndian : .utf16BigEndian
        guard data.count.isMultiple(of: 2), let text = String(data: data, encoding: stringEncoding) else {
            return .binary
        }
        return .text(text, TextFileFormat(encoding: encoding, lineEnding: lineEnding(of: text)))
    }

    /// The bytes of `text` in the file's format. Line breaks typed as `\n`
    /// become the file's own line ending; the breaks the file had stay.
    public static func encode(_ text: String, as format: TextFileFormat) throws(FileProblem) -> Data {
        let converted = convertTypedLineBreaks(text, to: format.lineEnding)
        switch format.encoding {
        case .utf8:
            return Data(converted.utf8)
        case .utf8WithBOM:
            return Data([0xEF, 0xBB, 0xBF]) + Data(converted.utf8)
        case .utf16LittleEndian, .utf16BigEndian:
            let little = format.encoding == .utf16LittleEndian
            let bom: [UInt8] = little ? [0xFF, 0xFE] : [0xFE, 0xFF]
            guard let body = converted.data(using: little ? .utf16LittleEndian : .utf16BigEndian) else {
                throw FileProblem.unencodable(encoding: format.encoding.displayName)
            }
            return Data(bom) + body
        case .unknown8Bit:
            guard let body = converted.data(using: .isoLatin1) else {
                throw FileProblem.unencodable(encoding: "ISO Latin 1")
            }
            return body
        }
    }

    /// The kind of line breaks in `text`.
    public static func lineEnding(of text: String) -> TextFileFormat.LineEnding {
        var kinds: Set<TextFileFormat.LineEnding> = []
        var iterator = text.unicodeScalars.makeIterator()
        var pending = iterator.next()
        while let scalar = pending {
            pending = iterator.next()
            if scalar == "\r" {
                if pending == "\n" {
                    kinds.insert(.crlf)
                    pending = iterator.next()
                } else {
                    kinds.insert(.cr)
                }
            } else if scalar == "\n" {
                kinds.insert(.lf)
            }
            if kinds.count > 1 { return .mixed }
        }
        return kinds.first ?? .none
    }

    /// `\n` not preceded by `\r` becomes the file's line ending; for LF,
    /// mixed and single-line files the text stays as it is.
    ///
    /// A CR file had no `\r\n`, so a `\n` after a `\r` was typed or pasted
    /// there; the text view shows the pair as one line break, and it is
    /// saved as one `\r`.
    static func convertTypedLineBreaks(_ text: String, to ending: TextFileFormat.LineEnding) -> String {
        let replacement: String.UnicodeScalarView
        switch ending {
        case .crlf: replacement = "\r\n".unicodeScalars
        case .cr: replacement = "\r".unicodeScalars
        case .lf, .mixed, .none: return text
        }
        var result = String.UnicodeScalarView()
        var previous: Unicode.Scalar?
        for scalar in text.unicodeScalars {
            defer { previous = scalar }
            guard scalar == "\n" else {
                result.append(scalar)
                continue
            }
            if previous != "\r" {
                result.append(contentsOf: replacement)
            } else if ending == .crlf {
                result.append(scalar)
            }
        }
        return String(result)
    }
}
