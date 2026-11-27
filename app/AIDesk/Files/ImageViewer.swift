import AIDeskCore
import AppKit
import ImageIO
import SwiftUI

/// The zoom and the facts of one open picture or SVG (phase 22, F38). Fit
/// is where every opening starts; the choice is not kept.
@MainActor
@Observable
final class ImageViewState {
    enum Zoom: Equatable {
        case fit
        case scale(Double)
    }

    var zoom: Zoom = .fit
    /// The scale Fit gives in the pane as it is now (the canvas sets it).
    var fitScale = 1.0
    /// The largest scale: less than `ImageZoom.maximum` for a large drawing.
    var maximumScale = ImageZoom.maximum
    /// Nil until shown, and for a file that is not a valid image. Read it
    /// through `shownFacts`; it changes through `show(_:maximumScale:)`.
    private(set) var facts: ImageFacts?
    /// Changes after `facts` did. A view may be drawn again inside the
    /// change of `facts` (SwiftUI's update runs on its will-set), reading the
    /// old value and then waiting for the next change: this one.
    private var shownRevision = 0
    /// A GIF, APNG or animated WebP plays only after a click (F38).
    var isPlaying = false

    var scale: Double {
        if case .scale(let scale) = zoom { return min(scale, maximumScale) }
        return fitScale
    }

    /// `facts` for a view.
    var shownFacts: ImageFacts? {
        _ = shownRevision
        return facts
    }

    var canZoomIn: Bool { shownFacts != nil && scale < maximumScale }
    var canZoomOut: Bool { shownFacts != nil && scale > ImageZoom.minimum }

    func show(_ facts: ImageFacts?, maximumScale: Double = ImageZoom.maximum) {
        self.facts = facts
        self.maximumScale = maximumScale
        // An edit that made the drawing larger lowers the ceiling: the
        // percent and the − / + buttons follow what is drawn.
        if case .scale(let scale) = zoom, scale > maximumScale { zoom = .scale(maximumScale) }
        shownRevision += 1
    }

    func zoomIn() { zoom = .scale(ImageZoom.larger(than: scale, maximum: maximumScale)) }
    func zoomOut() { zoom = .scale(ImageZoom.smaller(than: scale)) }
    func actualSize() { zoom = .scale(ImageZoom.clamped(1, maximum: maximumScale)) }
    func fit() { zoom = .fit }
}

/// The size of a picture in pixels (an SVG's in points), its frames, and
/// whether a reduced copy is shown.
struct ImageFacts: Equatable, Sendable {
    var width: Int
    var height: Int
    /// More than one only for an animation.
    var frames = 1
    var isReduced = false

    var size: CGSize { CGSize(width: width, height: height) }
}

/// A picture read off the main thread; the source stays for an animation.
struct LoadedPicture: @unchecked Sendable {
    let image: CGImage
    let facts: ImageFacts
    /// Seconds each frame shows; empty when not animated.
    let delays: [Double]
    let source: CGImageSource?
    /// The longer side every frame is decoded at, for a reduced copy; nil
    /// decodes the frames at their own size.
    let reducedSide: Int?
}

enum PictureLoad: Sendable {
    case picture(LoadedPicture)
    /// A title and its detail, as the board's "This file is not a valid PNG image".
    case problem(String, String)
}

/// Reads pictures with ImageIO from the file itself: nothing from the network.
enum PictureReader {
    /// The UTIs whose several frames are an animation (not an icon's sizes or a TIFF's pages).
    static let animatedTypes: Set<String> = ["com.compuserve.gif", "public.png", "org.webmproject.webp"]

    nonisolated static func read(_ path: String) -> PictureLoad {
        let format = FileViewKind.formatName(of: path)
        let invalid = PictureLoad.problem(
            "This file is not a valid \(format) image", "It may be cut short or saved with the wrong name.")
        let options = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(URL(filePath: path) as CFURL, options) else { return invalid }
        let count = CGImageSourceGetCount(source)
        guard count > 0 else { return invalid }
        let type = CGImageSourceGetType(source) as String? ?? ""
        let isAnimated = count > 1 && animatedTypes.contains(type)
        let index = isAnimated ? 0 : bestIndex(of: source, count: count, type: type)
        guard let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any],
            let width = properties[kCGImagePropertyPixelWidth] as? Int,
            let height = properties[kCGImagePropertyPixelHeight] as? Int, width > 0, height > 0
        else { return invalid }
        if ImageLimits.isRefused(width: width, height: height) {
            return .problem(
                "This picture is too large to show",
                "It is \(width) × \(height) pixels. Open it in another app to see it.")
        }
        let isReduced = ImageLimits.needsReducing(width: width, height: height)
        // A thumbnail as large as the picture: the EXIF orientation applied.
        let thumbnail: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: isReduced ? ImageLimits.reducedSide : max(width, height),
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, index, thumbnail as CFDictionary) else {
            return invalid
        }
        let orientation = properties[kCGImagePropertyOrientation] as? Int ?? 1
        let turned = orientation >= 5 && orientation <= 8
        var facts = ImageFacts(width: turned ? height : width, height: turned ? width : height, isReduced: isReduced)
        var delays: [Double] = []
        if isAnimated {
            facts.frames = count
            delays = (0..<count).map { delay(of: source, at: $0) }
        }
        return .picture(
            LoadedPicture(
                image: image, facts: facts, delays: delays, source: isAnimated ? source : nil,
                reducedSide: isReduced ? ImageLimits.reducedSide : nil))
    }

    /// One frame of an animation, reduced as the first one was: Play must
    /// not decode a large animation whole.
    nonisolated static func frame(of picture: LoadedPicture, at index: Int) -> CGImage? {
        guard let source = picture.source else { return nil }
        guard let side = picture.reducedSide else { return CGImageSourceCreateImageAtIndex(source, index, nil) }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: side,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, index, options as CFDictionary)
    }

    /// An icon's largest size; else the primary image (HEIC) or the first.
    private static func bestIndex(of source: CGImageSource, count: Int, type: String) -> Int {
        guard type == "com.microsoft.ico" else { return CGImageSourceGetPrimaryImageIndex(source) }
        let widths = (0..<count).map { index in
            (CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any])?[kCGImagePropertyPixelWidth]
                as? Int ?? 0
        }
        return widths.indices.max { widths[$0] < widths[$1] } ?? 0
    }

    /// As browsers do: a delay under 11 ms is 100 ms.
    private static func delay(of source: CGImageSource, at index: Int) -> Double {
        let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any] ?? [:]
        let keys: [(CFString, CFString, CFString)] = [
            (kCGImagePropertyGIFDictionary, kCGImagePropertyGIFUnclampedDelayTime, kCGImagePropertyGIFDelayTime),
            (kCGImagePropertyPNGDictionary, kCGImagePropertyAPNGUnclampedDelayTime, kCGImagePropertyAPNGDelayTime),
            (kCGImagePropertyWebPDictionary, kCGImagePropertyWebPUnclampedDelayTime, kCGImagePropertyWebPDelayTime),
        ]
        for (dictionary, unclamped, clamped) in keys {
            guard let values = properties[dictionary] as? [CFString: Any] else { continue }
            let delay = (values[unclamped] as? Double) ?? (values[clamped] as? Double) ?? 0
            return delay < 0.011 ? 0.1 : delay
        }
        return 0.1
    }
}

/// A picture file in the editor: drawn at Fit, 100 % or a zoom, with a
/// checkerboard under its transparent parts; an animation plays on a click.
struct PictureView: View {
    let model: AppModel
    let document: TextDocument
    @State private var load: PictureLoad?
    /// The frame an animation shows now; nil shows the first.
    @State private var frame: CGImage?

    var body: some View {
        let state = document.image
        Group {
            switch load {
            case nil:
                ImageMessage(symbol: "hourglass", title: "Reading \(document.fileName)…")
            case .problem(let title, let detail):
                ImageProblemView(document: document, title: title, detail: detail)
            case .picture(let picture):
                ImageCanvas(model: model, state: state, size: picture.facts.size, enlarges: false) {
                    Image(decorative: frame ?? picture.image, scale: 1)
                        .resizable()
                        // Pixels stay sharp when enlarged; smooth when reduced.
                        .interpolation(state.scale >= 2 ? .none : .high)
                        .accessibilityLabel(document.fileName)
                }
                .overlay(alignment: .bottom) {
                    if picture.facts.frames > 1 { PlayButton(state: state) }
                }
                .task(id: state.isPlaying) {
                    guard state.isPlaying else {
                        frame = nil
                        return
                    }
                    await play(picture)
                }
            }
        }
        // Read again when the file changes on disk (its load replaces the
        // text). Another document is another view (`.id` in `EditorContent`);
        // the key keeps two files of the same generation apart all the same.
        .task(id: DocumentGeneration(document: document.key, generation: document.textGeneration)) {
            let path = document.openedPath
            let result = await Task.detached(priority: .userInitiated) { PictureReader.read(path) }.value
            guard !Task.isCancelled else { return }
            frame = nil
            state.isPlaying = false
            load = result
            if case .picture(let picture) = result {
                let side = Double(max(picture.facts.width, picture.facts.height))
                state.show(picture.facts, maximumScale: ImageZoom.pictureMaximum(side: side))
            } else {
                state.show(nil)
            }
        }
        // An animation never runs in a hidden tab.
        .onDisappear { state.isPlaying = false }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("picture-view")
    }

    private func play(_ picture: LoadedPicture) async {
        var index = 0
        while !Task.isCancelled {
            let delay = picture.delays.indices.contains(index) ? picture.delays[index] : 0.1
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else { return }
            index = (index + 1) % max(picture.facts.frames, 1)
            let next = index
            let image = await Task.detached(priority: .userInitiated) { PictureReader.frame(of: picture, at: next) }
                .value
            guard !Task.isCancelled else { return }
            frame = image
        }
    }
}

/// An SVG drawn from the editor's text, without scripts and without
/// anything outside the file (`SVGSanitizer`), redrawn a moment after the
/// text changes. A chip says what was not loaded.
struct SVGPreview: View {
    let model: AppModel
    let document: TextDocument
    @State private var drawing: SVGDrawing?
    @State private var problem: String?
    /// The document `drawing` was made from.
    @State private var drawn: DocumentKey?

    var body: some View {
        let state = document.image
        Group {
            if document.isTruncated {
                ImageMessage(
                    symbol: "doc.text.magnifyingglass", title: "Too large to preview",
                    detail: "Only the start of the file is read.")
            } else if let problem {
                ImageProblemView(document: document, title: "This file is not a valid SVG image", detail: problem)
            } else if let drawing {
                ImageCanvas(model: model, state: state, size: drawing.image.size, enlarges: true) {
                    SVGImageView(image: drawing.image)
                        .accessibilityLabel(document.fileName)
                }
                .overlay(alignment: .topLeading) {
                    if let note = drawing.note {
                        FeedbackChip(kind: .warning, text: note)
                            .padding(DesignTokens.space8)
                            .accessibilityIdentifier("svg-not-loaded")
                    }
                }
            } else {
                ImageMessage(symbol: "hourglass", title: "Drawing \(document.fileName)…")
            }
        }
        .task(id: DocumentGeneration(document: document.key, generation: document.textGeneration)) {
            // Typing waits for a pause; another document shows at once.
            if drawn == document.key { try? await Task.sleep(for: .milliseconds(250)) }
            guard !Task.isCancelled else { return }
            let key = document.key
            let text = document.storage.string
            let result = await Task.detached(priority: .userInitiated) { SVGDrawing.make(text) }.value
            guard !Task.isCancelled else { return }
            drawn = key
            switch result {
            case .success(let made):
                drawing = made
                problem = nil
                let size = made.image.size
                // A drawing is made at its shown size: at most 8 192 points a side.
                state.show(
                    ImageFacts(width: Int(size.width.rounded()), height: Int(size.height.rounded())),
                    maximumScale: min(ImageZoom.maximum, 8_192 / max(size.width, size.height, 1)))
            case .failure(let reason):
                drawing = nil
                problem = reason.message
                state.show(nil)
            }
        }
        .background(DesignTokens.islandBackground)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("svg-preview")
    }
}

/// A document's text as of one generation: what a picture or a drawing is read from.
private struct DocumentGeneration: Hashable {
    let document: DocumentKey
    let generation: Int
}

/// An SVG ready to draw, and what was left out of it.
struct SVGDrawing: @unchecked Sendable {
    let image: NSImage
    /// "2 external parts not loaded · 1 script not run"; nil when nothing was left out.
    let note: String?

    struct Problem: Error {
        let message: String
    }

    nonisolated static func make(_ text: String) -> Result<SVGDrawing, Problem> {
        switch SVGSanitizer.prepare(text) {
        case .failure(let problem):
            return .failure(Problem(message: problem.description))
        case .success(let prepared):
            guard let image = NSImage(data: prepared.data), image.size.width > 0, image.size.height > 0 else {
                return .failure(Problem(message: "It has no size to draw at, or macOS cannot draw it."))
            }
            return .success(SVGDrawing(image: image, note: note(prepared)))
        }
    }

    nonisolated static func note(_ prepared: PreparedSVG) -> String? {
        var parts: [String] = []
        if prepared.externalParts > 0 {
            parts.append("\(prepared.externalParts) external part\(prepared.externalParts == 1 ? "" : "s") not loaded")
        }
        if prepared.scripts > 0 {
            parts.append("\(prepared.scripts) script\(prepared.scripts == 1 ? "" : "s") not run")
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

/// An `NSImageView` draws an SVG as vectors at any size (SwiftUI's `Image`
/// would scale a bitmap of it).
private struct SVGImageView: NSViewRepresentable {
    let image: NSImage

    func makeNSView(context: Context) -> NSImageView {
        let view = NSImageView()
        view.imageScaling = .scaleProportionallyUpOrDown
        view.imageFrameStyle = .none
        view.isEditable = false
        view.animates = false
        view.setContentCompressionResistancePriority(.fittingSizeCompression, for: .horizontal)
        view.setContentCompressionResistancePriority(.fittingSizeCompression, for: .vertical)
        view.image = image
        return view
    }

    func updateNSView(_ view: NSImageView, context: Context) {
        if view.image !== image { view.image = image }
    }
}

/// The scrolled, zoomed picture over a checkerboard. Click it for the
/// keyboard focus: ⌘+ ⌘− ⌘0 then zoom it; a pinch zooms too.
struct ImageCanvas<Content: View>: View {
    let model: AppModel
    let state: ImageViewState
    /// The size at 100 %, in points.
    let size: CGSize
    /// A drawing is enlarged by Fit; a picture is not.
    let enlarges: Bool
    @ViewBuilder var content: Content
    @FocusState private var isFocused: Bool
    @State private var pinchStart: Double?

    var body: some View {
        GeometryReader { pane in
            let fit = ImageZoom.fit(
                width: size.width, height: size.height, paneWidth: pane.size.width, paneHeight: pane.size.height,
                padding: DesignTokens.space16, enlarges: enlarges, maximum: state.maximumScale)
            let scale = state.zoom == .fit ? fit : min(state.scale, state.maximumScale)
            ScrollView([.horizontal, .vertical]) {
                content
                    .frame(width: size.width * scale, height: size.height * scale)
                    .padding(DesignTokens.space16)
                    .frame(minWidth: pane.size.width, minHeight: pane.size.height)
            }
            .onChange(of: fit, initial: true) { _, fit in state.fitScale = fit }
        }
        .background(Checkerboard())
        .clipped()
        .contentShape(Rectangle())
        .focusable()
        .focusEffectDisabled()
        .focused($isFocused)
        .onTapGesture { isFocused = true }
        .simultaneousGesture(
            MagnifyGesture()
                .onChanged { value in
                    let start = pinchStart ?? state.scale
                    pinchStart = start
                    state.zoom = .scale(ImageZoom.clamped(start * value.magnification, maximum: state.maximumScale))
                }
                .onEnded { _ in pinchStart = nil }
        )
        .onChange(of: isFocused) { _, focused in
            if focused {
                model.focusedImage = state
            } else if model.focusedImage === state {
                model.focusedImage = nil
            }
        }
        .onDisappear { if model.focusedImage === state { model.focusedImage = nil } }
    }
}

/// The checkerboard under a picture's transparent parts, in the island's colours.
private struct Checkerboard: View {
    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .style(DesignTokens.islandBackground))
            let side = DesignTokens.space8
            var squares = Path()
            for row in 0..<Int((size.height / side).rounded(.up)) {
                for column in stride(from: row % 2, to: Int((size.width / side).rounded(.up)), by: 2) {
                    squares.addRect(
                        CGRect(x: CGFloat(column) * side, y: CGFloat(row) * side, width: side, height: side))
                }
            }
            context.fill(squares, with: .style(DesignTokens.insetBackground))
        }
        .accessibilityHidden(true)
    }
}

private struct PlayButton: View {
    let state: ImageViewState

    var body: some View {
        Button {
            state.isPlaying.toggle()
        } label: {
            Image(systemName: state.isPlaying ? "pause.fill" : "play.fill")
                .font(DesignTokens.secondaryFont)
                .foregroundStyle(DesignTokens.textOnAccent)
                .frame(width: 26, height: 26)
                .background(Circle().fill(DesignTokens.accent))
        }
        .buttonStyle(.plain)
        .padding(DesignTokens.space12)
        .help(state.isPlaying ? "Stop the animation" : "Play the animation")
        .accessibilityLabel(state.isPlaying ? "Stop Animation" : "Play Animation")
        .accessibilityIdentifier("picture-play")
    }
}

/// Why a picture is not shown, with Open as Text and Show in Finder.
private struct ImageProblemView: View {
    let document: TextDocument
    let title: String
    let detail: String

    var body: some View {
        VStack(spacing: DesignTokens.space8) {
            Image(systemName: "exclamationmark.triangle")
                .font(DesignTokens.markdownH2Font)
                .foregroundStyle(DesignTokens.statusWarning)
            Text(title)
                .font(DesignTokens.bodyStrongFont)
                .foregroundStyle(DesignTokens.textPrimary)
                .accessibilityIdentifier("picture-problem")
            Text(detail)
                .font(DesignTokens.bodyFont)
                .foregroundStyle(DesignTokens.textMuted)
                .multilineTextAlignment(.center)
            HStack(spacing: DesignTokens.space8) {
                if document.viewKind == .picture {
                    Button("Open as Text") { document.showsImageAsText = true }
                        .accessibilityIdentifier("picture-open-as-text")
                }
                Button("Show in Finder") { FileActions.reveal(document.openedPath) }
            }
            .controlSize(.small)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DesignTokens.islandBackground)
    }
}

private struct ImageMessage: View {
    let symbol: String
    let title: String
    var detail: String?

    var body: some View {
        VStack(spacing: DesignTokens.space8) {
            Image(systemName: symbol).foregroundStyle(DesignTokens.textMuted)
            Text(title).foregroundStyle(DesignTokens.textMuted)
            if let detail { Text(detail).font(DesignTokens.secondaryFont).foregroundStyle(DesignTokens.textSecondary) }
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DesignTokens.islandBackground)
    }
}

/// The bar's picture controls: its size in pixels and on disk, Fit / 100 %
/// and − zoom + (the board `Batch3-Images`).
struct ImageZoomBar: View {
    let document: TextDocument

    var body: some View {
        let state = document.image
        HStack(spacing: DesignTokens.space8) {
            Text(info(state.shownFacts))
                .font(DesignTokens.secondaryFont)
                .foregroundStyle(DesignTokens.textMuted)
                .monospacedDigit()
                .lineLimit(1)
                .accessibilityIdentifier("picture-info")
            HStack(spacing: 0) {
                mini("Fit", isOn: state.zoom == .fit, id: "picture-fit") { state.fit() }
                mini("100 %", isOn: state.zoom == .scale(1), id: "picture-actual-size") { state.actualSize() }
            }
            .padding(1)
            .background(
                DesignTokens.insetBackground,
                in: RoundedRectangle(cornerRadius: DesignTokens.controlRadius, style: .continuous))
            HStack(spacing: 0) {
                Button {
                    state.zoomOut()
                } label: {
                    Image(systemName: "minus").frame(width: 18, height: 18)
                }
                .buttonStyle(HoverButtonStyle(radius: DesignTokens.controlRadius))
                .disabled(!state.canZoomOut)
                .help("Zoom out (⌘−)")
                .accessibilityLabel("Zoom Out")
                Text(state.shownFacts == nil ? "—" : ImageZoom.percent(state.scale))
                    .font(DesignTokens.secondaryFont)
                    .monospacedDigit()
                    .frame(minWidth: 44)
                    .accessibilityIdentifier("picture-zoom")
                Button {
                    state.zoomIn()
                } label: {
                    Image(systemName: "plus").frame(width: 18, height: 18)
                }
                .buttonStyle(HoverButtonStyle(radius: DesignTokens.controlRadius))
                .disabled(!state.canZoomIn)
                .help("Zoom in (⌘+)")
                .accessibilityLabel("Zoom In")
            }
        }
        .fixedSize()
    }

    /// "1600 × 900 · 214 KB", "64 × 64 · 18 frames · 9 KB", "— · 12 KB".
    private func info(_ facts: ImageFacts?) -> String {
        var parts = [facts.map { "\($0.width) × \($0.height)" } ?? "—"]
        if let facts, facts.frames > 1 { parts.append("\(facts.frames) frames") }
        parts.append(ByteCountFormatter.string(fromByteCount: document.fileSize, countStyle: .file))
        return parts.joined(separator: " · ")
    }

    private func mini(_ title: String, isOn: Bool, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(DesignTokens.secondaryFont)
                .foregroundStyle(isOn ? DesignTokens.textPrimary : DesignTokens.textMuted)
                .padding(.horizontal, DesignTokens.space6)
                .frame(height: 18)
                .background {
                    if isOn {
                        RoundedRectangle(cornerRadius: DesignTokens.controlRadius, style: .continuous)
                            .fill(DesignTokens.controlBackground)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
