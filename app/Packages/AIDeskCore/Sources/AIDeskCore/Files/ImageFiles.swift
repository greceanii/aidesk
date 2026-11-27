import Foundation

/// How the editor shows a file it opens (phase 22, F38): as text, as
/// Markdown or SVG with Code / Split / Preview, or as a picture.
public enum FileViewKind: Equatable, Sendable {
    case text
    case markdown
    case svg
    case picture

    /// The file extensions shown as a picture, in lowercase.
    public static let pictureExtensions: Set<String> = [
        "png", "jpg", "jpeg", "gif", "webp", "heic", "heif", "tif", "tiff", "bmp", "ico",
    ]

    public static func of(_ path: String) -> FileViewKind {
        let pathExtension = (path as NSString).pathExtension.lowercased()
        if MarkdownViewMode.extensions.contains(pathExtension) { return .markdown }
        if pathExtension == "svg" { return .svg }
        if pictureExtensions.contains(pathExtension) { return .picture }
        return .text
    }

    /// Markdown and SVG have Code / Split / Preview (their mode kept per
    /// file in the same list, `MarkdownModes`).
    public var hasViewModes: Bool { self == .markdown || self == .svg }

    /// The format's name in "This file is not a valid PNG image".
    public static func formatName(of path: String) -> String {
        switch (path as NSString).pathExtension.lowercased() {
        case "jpg", "jpeg": "JPEG"
        case "tif", "tiff": "TIFF"
        case "heic", "heif": "HEIC"
        case "webp": "WebP"
        case let other: other.uppercased()
        }
    }
}

/// The zoom of the image viewer: Fit, 100 %, the steps of − and +, and a
/// pinch between `minimum` and `maximum`. 100 % draws a pixel as a point.
public enum ImageZoom {
    public static let minimum = 0.01
    public static let maximum = 32.0
    public static let steps: [Double] = [
        0.01, 0.02, 0.03, 0.05, 0.1, 0.125, 0.25, 1.0 / 3, 0.5, 2.0 / 3, 0.75, 1, 1.5, 2, 3, 4, 6, 8, 12, 16, 24, 32,
    ]

    public static func clamped(_ scale: Double, maximum: Double = maximum) -> Double {
        Swift.min(Swift.max(scale, minimum), Swift.max(maximum, minimum))
    }

    /// The next step above `scale` (+, ⌘+).
    public static func larger(than scale: Double, maximum: Double = maximum) -> Double {
        clamped(steps.first { $0 > scale * 1.001 } ?? self.maximum, maximum: maximum)
    }

    /// The next step below `scale` (−, ⌘−).
    public static func smaller(than scale: Double) -> Double {
        clamped(steps.last { $0 < scale / 1.001 } ?? minimum)
    }

    /// The whole picture inside the pane, less `padding` on each side. A
    /// picture is never enlarged past 100 % (`enlarges` false), so a small
    /// icon stays sharp; a drawing (SVG) is.
    public static func fit(
        width: Double, height: Double, paneWidth: Double, paneHeight: Double, padding: Double, enlarges: Bool,
        maximum: Double = maximum
    ) -> Double {
        guard width > 0, height > 0 else { return 1 }
        let room = Swift.min(
            Swift.max(paneWidth - 2 * padding, 1) / width, Swift.max(paneHeight - 2 * padding, 1) / height)
        return clamped(enlarges ? room : Swift.min(room, 1), maximum: maximum)
    }

    /// The longest side, in points, a zoomed picture's view may reach: past
    /// it SwiftUI and Core Animation stall or draw nothing.
    public static let pictureFrameLimit = 16_384.0

    /// The largest zoom of a picture whose longer side is `side` pixels:
    /// `maximum`, less for a large picture, never below 100 %.
    public static func pictureMaximum(side: Double) -> Double {
        Swift.max(1, Swift.min(maximum, pictureFrameLimit / Swift.max(side, 1)))
    }

    /// "62 %", "3 %", "400 %": never "0 %".
    public static func percent(_ scale: Double) -> String {
        "\(Swift.max(Int((scale * 100).rounded()), 1)) %"
    }
}

/// When a picture is too large to decode whole (F38): a reduced copy is
/// shown instead, made off the main thread; past `refusedAbovePixels` it
/// is not decoded at all.
public enum ImageLimits {
    public static let reduceAboveSide = 16_000
    public static let reduceAboveDecodedBytes: Int64 = 256 * 1024 * 1024
    /// The longer side of the reduced copy, in pixels.
    public static let reducedSide = 4_096
    public static let refusedAbovePixels: Int64 = 1_000_000_000

    /// Four bytes a pixel.
    public static func decodedBytes(width: Int, height: Int) -> Int64 {
        Int64(width) * Int64(height) * 4
    }

    public static func needsReducing(width: Int, height: Int) -> Bool {
        Swift.max(width, height) > reduceAboveSide
            || decodedBytes(width: width, height: height) > reduceAboveDecodedBytes
    }

    public static func isRefused(width: Int, height: Int) -> Bool {
        Int64(width) * Int64(height) > refusedAbovePixels
    }
}
