import Foundation

/// A 64-bit FNV-1a hash of a file's bytes (06.5).
///
/// It only tells whether a file changed since it was read when its date or
/// inode changed (a `touch`, a tool that rewrites the same bytes), so such a
/// file is not reported as a conflict. It is not a security hash.
public struct ContentDigest: Hashable, Sendable, CustomStringConvertible {
    public let value: UInt64

    public init(_ data: Data) {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        data.withUnsafeBytes { raw in
            for byte in raw.bindMemory(to: UInt8.self) {
                hash ^= UInt64(byte)
                hash = hash &* 0x0000_0100_0000_01B3
            }
        }
        value = hash
    }

    /// A digest kept earlier (a draft names the bytes it was based on).
    public init(value: UInt64) {
        self.value = value
    }

    public var description: String { String(value, radix: 16) }
}
