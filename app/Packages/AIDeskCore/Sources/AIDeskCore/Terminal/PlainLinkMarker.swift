/// Web addresses in a terminal's plain text drawn as the agents draw their
/// own links (the user after the second beta day, F15): blue, as an OSC 8
/// hyperlink. Claude Code writes its links as `ESC]8;;URL` with `ESC[34m`;
/// the user's own prompt it echoes as plain text, so an address in it looked
/// like the words around it.
///
/// The marker reads a program's output on its way to the terminal and wraps
/// each `http://` or `https://` address of the plain text the same way, then
/// sets the colour the text had before. It follows the escape sequences
/// across batches, so an address inside one, or inside a program's own
/// hyperlink, is left alone. An address is marked only when the whole of it
/// is in one batch: nothing is held back, so the output is never delayed; a
/// rare address cut by a batch end stays plain (and still opens on a click).
/// The recording keeps the program's bytes; the history marks them again.
public struct PlainLinkMarker: Sendable {
    private enum State: Sendable {
        case ground
        case escape
        case escapeIntermediate
        case csi
        case osc
        case oscEscape
        case string
        case stringEscape
    }

    private var state = State.ground
    /// The parameters of the CSI or OSC being read, up to `maximumSequence`.
    private var sequence: [UInt8] = []
    /// The SGR of the foreground colour in effect ("31", "38;5;12"); nil for
    /// the default.
    private var foreground: [UInt8]?
    /// Inside a program's own OSC 8 hyperlink.
    private var inLink = false
    /// The last byte of the plain text: an address starts after a non-word.
    private var previous: UInt8 = 0x20

    public init() {}

    /// The output with its addresses marked; nil when nothing was marked, so
    /// the caller feeds the batch as it came.
    public mutating func mark(_ bytes: ArraySlice<UInt8>) -> [UInt8]? {
        var output: [UInt8]?
        var copied = bytes.startIndex
        var index = bytes.startIndex
        while index < bytes.endIndex {
            if state == .ground {
                // Most output is plain text: skipped up to an escape or an "h".
                let start = index
                while index < bytes.endIndex, bytes[index] != 0x1B, bytes[index] != 0x68 { index += 1 }
                if index > start { previous = bytes[index - 1] }
                guard index < bytes.endIndex else { break }
            }
            let byte = bytes[index]
            if state == .ground, !inLink, byte == 0x68, !Self.isWordByte(previous),
                let end = Self.addressEnd(in: bytes, from: index)
            {
                if output == nil { output = [] }
                output!.append(contentsOf: bytes[copied..<index])
                output!.append(contentsOf: Self.marked(bytes[index..<end], restoring: foreground))
                previous = bytes[end - 1]
                index = end
                copied = end
                continue
            }
            read(byte)
            index += 1
        }
        guard var output else { return nil }
        output.append(contentsOf: bytes[copied...])
        return output
    }

    static let maximumSequence = 256

    private mutating func read(_ byte: UInt8) {
        switch state {
        case .ground:
            if byte == 0x1B {
                state = .escape
            } else {
                previous = byte
            }
        case .escape:
            switch byte {
            case 0x5B:  // [
                state = .csi
                sequence.removeAll(keepingCapacity: true)
            case 0x5D:  // ]
                state = .osc
                sequence.removeAll(keepingCapacity: true)
            case 0x50, 0x58, 0x5E, 0x5F:  // P X ^ _: DCS, SOS, PM, APC
                state = .string
            case 0x20...0x2F:
                state = .escapeIntermediate
            default:
                state = .ground
                previous = 0x20
            }
        case .escapeIntermediate:
            if byte >= 0x30 {
                state = .ground
                previous = 0x20
            }
        case .csi:
            if (0x40...0x7E).contains(byte) {
                if byte == 0x6D { readGraphicRendition() }  // m
                state = .ground
                previous = 0x20
            } else if byte == 0x1B {
                state = .escape
            } else if sequence.count < Self.maximumSequence {
                sequence.append(byte)
            }
        case .osc:
            if byte == 0x07 {
                endOperatingSystemCommand()
            } else if byte == 0x1B {
                state = .oscEscape
            } else if sequence.count < Self.maximumSequence {
                sequence.append(byte)
            }
        case .oscEscape:
            // ESC \ ends it; any other ESC ends it too and starts a sequence.
            endOperatingSystemCommand()
            if byte != 0x5C {
                state = .escape
                read(byte)
            }
        case .string:
            if byte == 0x1B { state = .stringEscape }
        case .stringEscape:
            state = byte == 0x5C ? .ground : .string
            if state == .ground { previous = 0x20 }
        }
    }

    private mutating func endOperatingSystemCommand() {
        state = .ground
        previous = 0x20
        // "8;params;URI": a link starts with a URI and ends with an empty one.
        guard sequence.count >= 2, sequence[0] == 0x38, sequence[1] == 0x3B else { return }
        let rest = sequence.dropFirst(2)
        guard let separator = rest.firstIndex(of: 0x3B) else { return }
        inLink = separator + 1 < rest.endIndex
    }

    /// Follows the foreground colour through an SGR's parameters.
    private mutating func readGraphicRendition() {
        // A private CSI (`CSI > 4;2 m`) is not an SGR.
        if let first = sequence.first, (0x3C...0x3F).contains(first) { return }
        // Read in place: an SGR comes with nearly every line of an agent's
        // output, so nothing is allocated for one that sets no foreground.
        var position = 0
        while position <= sequence.count {
            let parameter = position..<parameterEnd(from: position)
            position = parameter.upperBound + 1
            let number = Self.number(sequence[parameter])
            switch number {
            case 0, 39: foreground = nil
            case 30...37, 90...97: foreground = Array(sequence[parameter])
            case 38, 48, 58:
                // `38:2::r:g:b` keeps its arguments in the parameter itself.
                if sequence[parameter].contains(0x3A) {
                    if number == 38 { foreground = Array(sequence[parameter]) }
                    break
                }
                // `38;5;n` or `38;2;r;g;b`: the arguments are parameters too.
                var count =
                    position <= sequence.count && Self.number(sequence[position..<parameterEnd(from: position)]) == 5
                    ? 2 : 4
                var end = parameter.upperBound
                while count > 0, position <= sequence.count {
                    end = parameterEnd(from: position)
                    position = end + 1
                    count -= 1
                }
                if number == 38 { foreground = Array(sequence[parameter.lowerBound..<end]) }
            default: break
            }
        }
    }

    /// The end of the SGR parameter that starts at `position`: the next `;`.
    private func parameterEnd(from position: Int) -> Int {
        var end = position
        while end < sequence.count, sequence[end] != 0x3B { end += 1 }
        return end
    }

    /// The number before any `:`; an empty parameter is 0.
    private static func number(_ parameter: ArraySlice<UInt8>) -> Int {
        var value = 0
        for byte in parameter {
            guard (0x30...0x39).contains(byte) else { break }
            value = min(value * 10 + Int(byte - 0x30), 1000)
        }
        return value
    }

    /// The end of an address that starts at `start`, when the whole address
    /// is in the batch.
    static func addressEnd(in bytes: ArraySlice<UInt8>, from start: Int) -> Int? {
        let schemeEnd: Int
        if bytes[start...].starts(with: Self.https) {
            schemeEnd = start + Self.https.count
        } else if bytes[start...].starts(with: Self.http) {
            schemeEnd = start + Self.http.count
        } else {
            return nil
        }
        var end = schemeEnd
        while end < bytes.endIndex, isAddressByte(bytes[end]) { end += 1 }
        // The batch ended inside the address: the rest may follow.
        guard end < bytes.endIndex else { return nil }
        // Punctuation after an address ends the sentence, not the address.
        while end > schemeEnd, Self.trailing.contains(bytes[end - 1]) { end -= 1 }
        if end > schemeEnd, bytes[end - 1] == 0x29,  // )
            bytes[schemeEnd..<end].count(where: { $0 == 0x28 }) < bytes[schemeEnd..<end].count(where: { $0 == 0x29 })
        {
            end -= 1
        }
        return end > schemeEnd ? end : nil
    }

    private static let https = Array("https://".utf8)
    private static let http = Array("http://".utf8)
    private static let trailing = Set(".,;:!?'\"".utf8)

    /// RFC 3986's characters, without the quotes and the angle brackets.
    private static func isAddressByte(_ byte: UInt8) -> Bool {
        switch byte {
        case 0x30...0x39, 0x41...0x5A, 0x61...0x7A: true
        default: Self.addressPunctuation.contains(byte)
        }
    }

    private static let addressPunctuation = Set("-._~:/?#[]@!$&()*+,;=%".utf8)

    private static func isWordByte(_ byte: UInt8) -> Bool {
        switch byte {
        case 0x30...0x39, 0x41...0x5A, 0x61...0x7A, 0x5F: true
        default: byte >= 0x80
        }
    }

    /// `ESC]8;;URL ESC\` `ESC[34m` URL, then the colour before and the link's end.
    private static func marked(_ address: ArraySlice<UInt8>, restoring foreground: [UInt8]?) -> [UInt8] {
        var result: [UInt8] = [0x1B, 0x5D, 0x38, 0x3B, 0x3B]
        result.append(contentsOf: address)
        result.append(contentsOf: [0x1B, 0x5C, 0x1B, 0x5B, 0x33, 0x34, 0x6D])
        result.append(contentsOf: address)
        result.append(contentsOf: [0x1B, 0x5B])
        result.append(contentsOf: foreground ?? [0x33, 0x39])
        result.append(0x6D)
        result.append(contentsOf: [0x1B, 0x5D, 0x38, 0x3B, 0x3B, 0x1B, 0x5C])
        return result
    }
}
